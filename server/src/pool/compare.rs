//! 衝突檔案的內容對照：本機目前的內容（−）對上推送過來的版本（＋）。只給 A 自己的頁面看；兩份內容寫進這筆事務的私有
//! 資料夾交給 git 比對，比完就刪。
use super::{
    journal::{Artifacts, Journal, Phase},
    receive::Blobs,
    recover, resolve, retention,
    shadow::{self, SharePaths},
    shares,
    tree_io::{self as tree, Lookup, Root},
    PoolError,
};
use crate::AppState;
use serde::Deserialize;
use serde_json::{json, Value};
use std::{
    fs,
    io::Read,
    path::{Path, PathBuf},
};

/// 單邊超過這個大小就不比對內容。
const FILE_LIMIT: u64 = 1024 * 1024;
/// 對照的文字超過這個大小就截斷。
const DIFF_LIMIT: usize = 64 * 1024;

#[derive(Deserialize)]
pub(super) struct Query {
    pub path: String,
}

/// 離開時刪掉暫存的兩份內容。
struct Scratch(PathBuf);
impl Drop for Scratch {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.0);
    }
}

enum Content {
    Missing,
    TooLarge,
    Bytes(Vec<u8>),
}
impl Content {
    fn bytes(&self) -> Option<&[u8]> {
        match self {
            Self::Bytes(bytes) => Some(bytes),
            _ => None,
        }
    }
}

pub(super) fn diff(
    state: &AppState,
    id: &str,
    tx: &str,
    query: &Query,
) -> Result<Value, PoolError> {
    let share = shares::load_share(&state.store, id)?.ok_or_else(PoolError::not_shared)?;
    let paths = SharePaths::for_share(&shares::data_dir(&state.store)?, id);
    let artifacts = Artifacts::new(&paths, tx);
    if retention::checked_dir(&paths, &artifacts.root)?.is_none() || !artifacts.journal().is_file()
    {
        return Err(resolve::not_found());
    }
    let j = Journal::validated(&artifacts, id, tx)?;
    let item = j
        .items
        .iter()
        .find(|item| item.path == query.path)
        .ok_or_else(resolve::not_found)?;
    if j.phase != Phase::RecoveryRequired {
        return Err(resolve::conflict_changed());
    }
    // 來源不在這個事務的分支上時，資料夾裡的不是要對照的內容。
    if let (_, Some(error)) = recover::source_now(state, &share, &paths, &j) {
        return Err(error);
    }
    let local_name = super::local_name(state);
    let root = Root::open(Path::new(&share.path), share.identity(), &local_name)?;
    let local = local(&root, &item.path)?;
    let remote = match &item.after {
        None => Content::Missing,
        Some(blob) if blob.bytes > FILE_LIMIT => Content::TooLarge,
        Some(blob) => {
            let mut bytes = Vec::new();
            Blobs::open(&paths)?.copy(&blob.oid, &mut bytes)?;
            Content::Bytes(bytes)
        }
    };
    let reply = |kind: &str, diff: &str, truncated: bool| json!({"path":item.path,"kind":kind,"diff":diff,"truncated":truncated});
    if matches!(local, Content::TooLarge) || matches!(remote, Content::TooLarge) {
        return Ok(reply("too_large", "", false));
    }
    if local.bytes() == remote.bytes() {
        return Ok(reply("same", "", false));
    }
    let binary = |content: &Content| {
        content
            .bytes()
            .is_some_and(|bytes| bytes[..bytes.len().min(8000)].contains(&0))
    };
    if binary(&local) || binary(&remote) {
        return Ok(reply("binary", "", false));
    }
    let (text, truncated) = unified(&paths, &artifacts, &local, &remote)?;
    Ok(reply("text", &text, truncated))
}

fn local(root: &Root<'_>, path: &str) -> Result<Content, PoolError> {
    match root.lookup(path)? {
        Lookup::Missing => return Ok(Content::Missing),
        Lookup::File(_) => (),
        // 原本的位置已是資料夾，或上層變成了檔案。
        _ => return Err(root.changed(path)),
    }
    let parent = root.parent(path, None)?;
    #[cfg(unix)]
    let file = tree::open_regular(&parent, &parent.name).map_err(PoolError::internal)?;
    #[cfg(windows)]
    let file = tree::open_regular(&parent.dir, &parent.name).map_err(PoolError::internal)?;
    let mut bytes = Vec::new();
    file.take(FILE_LIMIT + 1)
        .read_to_end(&mut bytes)
        .map_err(PoolError::internal)?;
    Ok(if bytes.len() as u64 > FILE_LIMIT {
        Content::TooLarge
    } else {
        Content::Bytes(bytes)
    })
}

fn unified(
    paths: &SharePaths,
    artifacts: &Artifacts,
    local: &Content,
    remote: &Content,
) -> Result<(String, bool), PoolError> {
    let scratch = Scratch(
        artifacts
            .root
            .join(format!("compare-{}", uuid::Uuid::new_v4())),
    );
    shadow::ensure_dir_0700(&scratch.0)?;
    let mut sides = Vec::new();
    for (name, content) in [("local", local), ("remote", remote)] {
        match content.bytes() {
            Some(bytes) => {
                fs::write(scratch.0.join(name), bytes).map_err(PoolError::internal)?;
                sides.push(name);
            }
            None => sides.push("/dev/null"),
        }
    }
    let output = shadow::isolated_git_cmd(Some(&paths.shadow_git), &paths.git_home)
        .current_dir(crate::winpath::strip_verbatim_path(scratch.0.clone()))
        .args(["diff", "--no-color", "--no-ext-diff", "--no-textconv"])
        .args(["--no-index", "--"])
        .args(&sides)
        .output()
        .map_err(PoolError::internal)?;
    // --no-index 有差異時結束碼是 1。
    if !matches!(output.status.code(), Some(0 | 1)) {
        return Err(PoolError::internal(format!(
            "无法比较文件内容：{}",
            String::from_utf8_lossy(&output.stderr).trim()
        )));
    }
    let raw = output.stdout;
    let mut end = raw.len().min(DIFF_LIMIT);
    if end < raw.len() {
        // 截在行尾，不留半行。
        end = raw[..end]
            .iter()
            .rposition(|&b| b == b'\n')
            .map_or(end, |at| at + 1);
    }
    Ok((
        String::from_utf8_lossy(&raw[..end]).into_owned(),
        end < raw.len(),
    ))
}
