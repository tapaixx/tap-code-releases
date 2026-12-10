#!/usr/bin/env bash
# Linux 公開入口與 Mac 本機安裝副本共用下載驗證。
set -Eeuo pipefail
# 未由參數驗證處理的工具錯誤，一律是執行失敗。
trap 'exit 1' ERR
REPO=${TAP_CODE_REPO:-tapaixx/tap-code-releases}
die() { printf 'tap-code: %s\n' "$*" >&2; exit 1; }
invalid() { printf 'tap-code: %s\n' "$*" >&2; exit 2; }
usage() {
  cat <<'HELP'
用法：install.sh [--name NAME] [--preview] [--system] [--listen ADDR]
                  [--origin URL]… [--no-start] [--help]
默认安装 tap-code 正式版，以普通用户启动执行内核。默认监听 127.0.0.1:3001。
系统级安装需要 root 并明确指定 --system；Mac 使用客户端提供的本机安装副本。
--listen 接受 IP:PORT（IPv6 需加方括号）或 docker:NETWORK[:PORT]。--origin 可重复，不允许通配来源。
兼容选项：--adopt-existing、--with-core 无需再提供；--core-listen 是 --listen 的别名。
--app-listen 只接受 off；移除已有的第二个入口需要在终端确认。
HELP
}
channel=stable instance=tap-code scope=0 start=1 listen='' listen_flag='' app_off=0 help=0 no_app=0
name_set=0 origins=()
while (($#)); do
  case $1 in
    --help|-h) help=1;;
    --preview) channel=preview;;
    --system) scope=1;;
    --no-start) start=0;;
    --no-app) no_app=1;;
    --adopt-existing|--with-core) :;;
    --allow-all-origins|--workspace-url) invalid "$1 已停用；请用 --origin 明确指定反向代理来源。";;
    --name|--listen|--core-listen|--app-listen|--origin)
      [[ $# -ge 2 && -n $2 && $2 != -* ]] || invalid "$1 需要参数。"
      case $1 in
        --name) (( !name_set )) || invalid '--name 只能指定一次。'; name_set=1; instance=$2;;
        --listen|--core-listen)
          [[ -z $listen_flag ]] || invalid '只能指定一个监听地址；旧版 --listen 曾指向服务管理器。'
          listen_flag=$1; listen=$2;;
        --origin) origins+=("$2");;
        --app-listen) [[ $2 == off ]] || invalid '不支持新增第二个入口，请改用 --listen。'; app_off=1;;
      esac
      shift;;
    *) invalid "不支持的参数：$1";;
  esac
  shift
done
(( !help )) || { usage; exit 0; }
[[ $instance =~ ^[a-z][a-z0-9-]{0,63}$ ]] || invalid '实例名称格式有误。'
[[ ! $instance =~ -(manager|retained|frontend)$ ]] || invalid '实例名称格式有误：不能以 -manager、-retained、-frontend 结尾。'
[[ $REPO =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || invalid 'TAP_CODE_REPO 格式有误。'
case "$(uname -s):$(uname -m)" in
  Linux:x86_64|Linux:amd64)
    if (( EUID == 0 )); then
      (( scope )) || invalid '系统级安装需要明确指定 --system。建议以日常使用 CLI 的普通用户安装。'
    else
      (( !scope )) || invalid '--system 需要 root 权限。'
    fi
    platform=linux-x64; tools=(curl tar sha256sum systemctl python3);;
  Darwin:arm64)
    [[ ${0##*/} == install-local-service.sh ]] || die "请从 https://github.com/$REPO/releases 下载 Tap-Code-macos-unsigned.zip，再从客户端的“本机执行内核”安装。"
    tools_mac_perl=/usr/bin/perl
    (( EUID != 0 && !scope )) || invalid 'Mac 本机安装需要登录用户，不能使用 sudo 或 --system。'
    platform=macos-arm64; tools=(curl tar shasum launchctl);;
  *) die '目前没有适用于此平台的安装包。';;
esac
for tool in "${tools[@]}"; do command -v "$tool" >/dev/null || die "请先安装 ${tool}。"; done
if [[ $platform == linux-x64 ]]; then
python3 -I - "$listen" ${origins[@]+"${origins[@]}"} <<'PY' || exit 2
import ipaddress, re, sys
from urllib.parse import urlsplit
addr, *origins = sys.argv[1:]
if addr:
    docker = re.fullmatch(r'docker:[A-Za-z0-9][A-Za-z0-9_.-]*(?::([0-9]{1,5}))?', addr)
    endpoint = re.fullmatch(r'(\[[0-9a-fA-F:.]+\]|[A-Za-z0-9][A-Za-z0-9.-]*):([0-9]{1,5})', addr)
    try:
        if docker:
            good = 1 <= int(docker[1] or 3001) <= 65535
        elif endpoint:
            host, port = endpoint.groups()
            ip = ipaddress.ip_address(host.strip('[]'))
            good = 1 <= int(port) <= 65535 and not ip.is_unspecified
        else:
            good = False
    except ValueError:
        good = False
    if not good:
        sys.exit('tap-code: 监听地址须为明确的 IP:PORT 或 docker:NETWORK[:PORT]，不能监听所有接口。')
for origin in origins:
    try:
        p = urlsplit(origin)
        good = (re.fullmatch(r'https?://(?:\[[0-9a-fA-F:.]+\]|[A-Za-z0-9][A-Za-z0-9.-]*)(?::[0-9]{1,5})?', origin)
                and p.hostname and (p.port is None or p.port > 0))
    except ValueError:
        good = False
    if not good:
        sys.exit('tap-code: --origin 需要明确的 HTTP 或 HTTPS 来源（不能包含路径或通配符）。')
PY
else
  # Mac 客戶端的本機助手原本不需要 Xcode 或 Python；這條入口先用 shell 檢查參數。
  if [[ -n $listen ]]; then
    [[ $listen =~ ^(\[[a-fA-F0-9:.]+\]|[A-Za-z0-9][A-Za-z0-9.-]*):([0-9]{1,5})$ &&
       $listen != 0.0.0.0:* && $listen != \[::\]:* ]] || invalid '监听地址须为明确的 IP:PORT 或 docker:NETWORK[:PORT]，不能监听所有接口。'
    port=${BASH_REMATCH[2]}
    "$tools_mac_perl" -MSocket=AF_INET,AF_INET6,inet_pton -e '
      my $h=$ARGV[0]; my $v=$h =~ s/^\[(.*)\]$/$1/ ? AF_INET6 : AF_INET;
      my $p=inet_pton($v,$h); exit(!defined($p) || $p !~ /[^\0]/);
    ' "${listen%:*}" || invalid '监听地址须为明确的 IP:PORT 或 docker:NETWORK[:PORT]，不能监听所有接口。'
    (( 10#$port >= 1 && 10#$port <= 65535 )) || invalid '监听地址须为明确的 IP:PORT 或 docker:NETWORK[:PORT]，不能监听所有接口。'
  fi
  for origin in ${origins[@]+"${origins[@]}"}; do
    [[ $origin =~ ^https?://(\[[a-fA-F0-9:.]+\]|[A-Za-z0-9][A-Za-z0-9.-]*)(:[0-9]{1,5})?$ ]] || invalid '来源格式有误。'
    if [[ $origin =~ :([0-9]{1,5})$ ]]; then
      (( 10#${BASH_REMATCH[1]} >= 1 && 10#${BASH_REMATCH[1]} <= 65535 )) || invalid '来源端口无效。'
    fi
  done
fi

if [[ $channel == preview ]]; then url=https://github.com/$REPO/releases/download/preview
else url=https://github.com/$REPO/releases/latest/download; fi
name=tap-code-$platform.tar.gz
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
printf '==> 正在下载 Tap-Code %s 安装包（%s）\n' "$channel" "$REPO"
# 發版倉可能只有預覽版：正式版不存在時明確說明，不自動改裝預覽版。
no_stable='尚未发布正式版。如需安装预览版，请加 --preview。'
if command -v gh >/dev/null && gh auth status --hostname github.com >/dev/null 2>&1; then
  tag=(); [[ $channel != preview ]] || tag=(preview)
  if ! GH_PROMPT_DISABLED=1 gh release download ${tag[@]+"${tag[@]}"} --repo "$REPO" --dir "$work" \
    --pattern "$name" --pattern "$name.sha256"; then
    if [[ $channel == stable ]]; then
      # pipefail 下不能用管線判斷：gh 本身失敗會蓋掉 grep 的結果。
      latest=$(GH_PROMPT_DISABLED=1 gh api "repos/$REPO/releases/latest" 2>&1 >/dev/null || true)
      [[ $latest != *'HTTP 404'* ]] || die "$no_stable"
    fi
    die 'GitHub CLI 未能下载安装包。'
  fi
else
  code=$(curl -fL --retry 3 --progress-bar -w '%{http_code}' -o "$work/$name" "$url/$name") || {
    [[ $channel != stable || $code != 404 ]] || die "$no_stable"
    die '未能下载安装包。'
  }
  curl -fsSL --retry 3 -o "$work/$name.sha256" "$url/$name.sha256" || die '未能下载校验文件。'
fi
expected=$(awk 'NR == 1 { print tolower($1) }' "$work/$name.sha256")
[[ $expected =~ ^[0-9a-f]{64}$ ]] || die '校验文件格式有误。'
if [[ $platform == macos-arm64 ]]; then actual=$(shasum -a 256 "$work/$name")
else actual=$(sha256sum "$work/$name"); fi
[[ ${actual%% *} == "$expected" ]] || die '安装包与校验文件不符，尚未更改本机。'
if [[ $platform == linux-x64 ]]; then
python3 -I - "$work/$name" <<'PY'
import sys, tarfile
try:
    with tarfile.open(sys.argv[1], 'r:gz') as archive:
        entries = {}
        for item in archive:
            name = item.name.rstrip('/')
            parts = name.split('/')
            if (parts[0] != 'tap-code' or any(p in ('', '.', '..') for p in parts)
                    or name in entries or not (item.isfile() or item.isdir())
                    or any(ord(c) < 32 for c in name)):
                raise ValueError()
            entries[name] = item
        if not all(entries['tap-code/'+name].isfile() for name in
                   ('tap-code', 'tap-code-server', 'release.json', 'app-web/index.html')):
            raise ValueError()
        if any(not entries['tap-code/'+name].mode & 0o111 for name in ('tap-code', 'tap-code-server')):
            raise ValueError()
        if not all(entries['tap-code/'+name].isdir() for name in ('plugins/default','themes/default')):
            raise ValueError()
except (OSError, tarfile.TarError, KeyError, ValueError):
    sys.exit('tap-code: 安装包结构有误，尚未更改本机。')
PY
else
  tar -tzf "$work/$name" >"$work/entries" || die '无法读取安装包。'
  LC_ALL=C awk '!/^tap-code(\/|$)/ || /(^|\/)\.{1,2}(\/|$)|\/\/|\\|[[:cntrl:]]/ || seen[$0]++ { exit 1 }' "$work/entries" || die '安装包路径有误。'
  tar -tvzf "$work/$name" | LC_ALL=C awk 'substr($0,1,1) !~ /^[-d]$/ { exit 1 }' || die '安装包包含不安全的文件类型。'
fi
tar -xzf "$work/$name" -C "$work" --no-same-owner --no-same-permissions || die '无法解开安装包。'
root=$work/tap-code
[[ -x $root/tap-code && -x $root/tap-code-server && -f $root/release.json && -f $root/app-web/index.html &&
   -d $root/plugins/default && -d $root/themes/default ]] || die '安装包缺少必需文件。'
# 頻道只在明示 --preview 時傳：新裝不帶時沿用安裝包自己的頻道（正式版），既有實例重跑也不會被提示切回正式版。
args=()
[[ $channel != preview ]] || args+=(--channel preview)
[[ -z $listen ]] || args+=(--listen "$listen")
for origin in ${origins[@]+"${origins[@]}"}; do args+=(--origin "$origin"); done
(( !app_off )) || args+=(--app-listen off)
(( start )) || args+=(--no-start)
(( !no_app )) || args+=(--no-app)
result=0
bash "$work/tap-code/tap-code" --name "$instance" install ${args[@]+"${args[@]}"} || result=$?
case $result in 0|2) exit "$result";; *) exit 1;; esac
