# Tap-Code 发布仓库

这里只放 **安装包与更新清单**。源码在私有仓库，不在这里。

## 当前状态

筹备中，还没有可下载的安装包。

## 发布后会有的东西

| 产物 | 说明 |
| --- | --- |
| `tap-code-linux-x64.tar.gz` | Linux 执行内核（含 Web 客户端、插件与主题、部署脚本） |
| `tap-code-macos-arm64.tar.gz` | macOS 执行内核，供桌面客户端一键安装本机内核 |
| `Tap-Code-macos-unsigned.zip` | macOS 客户端（Flutter） |
| `tap-code-ios-unsigned.ipa` | iOS 客户端，未签名，需要自行签名安装 |
| `manifest.json` | 更新清单：版本、组件指纹与校验值 |

每个安装包都带 `.sha256`；下载后请先核对校验值。

## 安装方式

发布后补齐。macOS 上安装完客户端后，在「本机执行内核」里点「安装内核」即可，不需要填写地址；iOS 需要一台常开的执行机（Mac 或 Linux），通过扫码配对。

## 关于

Tap-Code 让你随时回到执行机器上的原生 CLI 会话（Claude Code、Codex、Antigravity）。会话由执行内核保管，重部署不丢；对话只读 CLI 自己写下的记录，不猜测。
