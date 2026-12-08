#!/usr/bin/env bash
# 同一份下載器隨前端封裝成 install-backend.sh（Mac 為 install-local-service.sh）。
# 只有前端主動執行這份副本時才下載核心；公開安裝入口只下載前端。
set -Eeuo pipefail
REPO=${TAP_CODE_REPO:-tapaixx/tap-code-releases}

die() {
  echo "tap-code: $*" >&2
  exit 1
}

channel=stable
instance=tap-code
if [[ ${1:-} == --name ]]; then
  [[ $# -ge 2 && $2 =~ ^[a-z][a-z0-9-]*$ ]] || die "Invalid instance name"
  instance=$2
  shift 2
fi
args=()
for arg in "$@"; do
  case $arg in
    --preview) channel=preview ;;
    *) args+=("$arg") ;;
  esac
done
case "$(uname -s):$(uname -m)" in
  Linux:x86_64 | Linux:amd64) platform=linux-x64; tools=(curl tar sha256sum systemctl) ;;
  Darwin:arm64)
    if [[ ${0##*/} != install-local-service.sh ]]; then
      echo "请从 https://github.com/$REPO/releases 下载 Tap-Code-macos-unsigned.zip（Mac 管理客户端）。" >&2
      exit 1
    fi
    [[ $EUID -ne 0 ]] || die "On macOS, install as your own user (without sudo)"
    platform=macos-arm64; tools=(curl tar shasum launchctl) ;;
  *) die "No release is built for this platform; build it from the source instead (docs/deployment.md)" ;;
esac
for tool in "${tools[@]}"; do
  command -v "$tool" >/dev/null || die "$tool is needed"
done

if [[ $channel == preview ]]; then
  url=https://github.com/$REPO/releases/download/preview
else
  url=https://github.com/$REPO/releases/latest/download
fi
case ${0##*/} in
  install-backend.sh | install-local-service.sh) name=tap-code-$platform.tar.gz ;;
  *) name=tap-code-frontend-linux-x64.tar.gz ;;
esac
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
echo "==> Downloading the $channel release of Tap-Code ($REPO)"
if command -v gh >/dev/null && gh auth status --hostname github.com >/dev/null 2>&1; then
  tag=()
  [[ $channel != preview ]] || tag=(preview)
  GH_PROMPT_DISABLED=1 gh release download ${tag[@]+"${tag[@]}"} --repo "$REPO" --dir "$work" \
    --pattern "$name" --pattern "$name.sha256" || die "Cannot download the release using GitHub CLI"
else
  curl -fL --retry 3 --progress-bar -o "$work/$name" "$url/$name" ||
    die "Cannot download $url/$name (for a private repository, run gh auth login on this host)"
  curl -fsSL --retry 3 -o "$work/$name.sha256" "$url/$name.sha256" || die "Cannot download the checksum"
fi
expected=$(awk 'NR == 1 { print $1 }' "$work/$name.sha256")
[[ $expected =~ ^[0-9a-fA-F]{64}$ ]] || die "Invalid release checksum"
if [[ $platform == macos-arm64 ]]; then
  actual=$(shasum -a 256 "$work/$name")
else
  actual=$(sha256sum "$work/$name")
fi
[[ ${actual%% *} == "$expected" ]] || die "The download does not match its checksum; try again"
tar -xzf "$work/$name" -C "$work" || die "The download is damaged"
if [[ $name == tap-code-frontend-linux-x64.tar.gz ]]; then
  frontend_args=(--name "$instance")
  [[ $channel != preview ]] || frontend_args+=(--preview)
  bash "$work/tap-code-frontend/install.sh" "${frontend_args[@]}" ${args[@]+"${args[@]}"}
  exit
fi
bash "$work/tap-code/tap-code" --name "$instance" install ${args[@]+"${args[@]}"}
