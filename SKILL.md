---
name: mac-hot-corner-installer
description: 通过能操作用户本机的 AI 客户端下载、安装或更新 Mac 触发角成品应用，检查首次打开、登录自启和再次启动入口。
metadata:
  compatibility: 需要能在用户本机执行 Shell 并联网的 AI 客户端；当前成品支持 Apple Silicon Mac、macOS 13 或更新版本。
  version: "1.0.0"
  source: "https://github.com/frankye970227/mac-hot-corner-installer"
  app-release-channel: "latest-stable; explicit-preview-opt-in"
---

# Mac 触发角安装助手

帮助用户把 **Mac 触发角成品 App** 安装到自己的 Mac，继续完成首次打开和使用检查。App 提供剪贴板历史、截图／钉图、文件中转站及触发角设置。安装后独立运行，不需要 AI 客户端常驻。

公开来源：[frankye970227/mac-hot-corner-installer](https://github.com/frankye970227/mac-hot-corner-installer)。应用源码单独私有维护，不向普通安装者索要私仓访问权限，不退回源码编译。Skill 版本与 App 版本独立；每次普通安装／更新查询最新稳定 App，不能把本 Skill 的版本或过去的安装 tag 当默认 App 版本。

## 先确定执行环境和渠道

确认命令运行在**用户的 Mac**：`uname -s`、`uname -m`、`sw_vers -productVersion`。当前安装器支持 macOS 13+、arm64。只有网页聊天或远端执行环境时，给出本机安装入口和实际限制，不把远端下载或复制当作用户电脑已安装。不为安装 App 要求用户准备编译器、Homebrew、Python、Node、Git、GitHub 账号或签名证书。

默认渠道只接受最新非草稿、非预发布的 App Release，失败不静默回退。**当前公开成品为开发签名、尚未公证的预览版**。没有稳定版时说明这一点并给出 [Releases](https://github.com/frankye970227/mac-hot-corner-installer/releases)，让用户明确选择是否安装预览版；已明确要求预览版时无需重复确认。仅在此选择后加 `--allow-preview --version <实际预览 tag>`，当前预览 tag 为 `v3.6.4-preview.1`。将来有正式版后普通请求继续动态选择最新稳定 App，不默认固定当前预览。

## 取得并运行安装器

有完整 Skill 文件夹时使用本目录 `scripts/install.sh`；只有这一个 SKILL.md 时，从下列不可变提交下载同一安装器到临时目录。两条路径都应先读取脚本并核对 SHA256：

- 安装器 SHA256：`d9f6d802c9a578b0c9f835048691e81956a8c835a0afe1241002e8f700689634`
- 安装器固定地址：`https://raw.githubusercontent.com/frankye970227/mac-hot-corner-installer/821e28e67b2a46f4e7a3a6285e1c1b1f5974cff9/scripts/install.sh`

单文件引导示例（先下载并校验，再执行；保留所需渠道参数）：

```sh
work="$(mktemp -d "${TMPDIR:-/tmp}/mac-hot-corner-installer.XXXXXX")"
curl --fail --location --silent --show-error --proto '=https' --proto-redir '=https' \
  'https://raw.githubusercontent.com/frankye970227/mac-hot-corner-installer/821e28e67b2a46f4e7a3a6285e1c1b1f5974cff9/scripts/install.sh' \
  --output "$work/install.sh"
printf '%s  %s\n' 'd9f6d802c9a578b0c9f835048691e81956a8c835a0afe1241002e8f700689634' "$work/install.sh" | shasum -a 256 -c -
```

任何下载或校验失败都停止，不继续执行。读取核验通过的脚本后，正式版使用 `bash "$work/install.sh"`；用户明确选用当前预览版时使用 `bash "$work/install.sh" --version v3.6.4-preview.1 --allow-preview`。完整文件夹同样使用这些参数。不要执行网络管道，不把地址换成可变 main 脚本。

安装器固定当次 Release tag，校验同版 manifest、SHA256、ZIP 路径、App bundle ID `org.dexinying.MacHotCorner`、版本／build、处理器架构和代码签名，再暂存和替换。正式版还要求 Developer ID 与 Gatekeeper 通过。保留 App 包以外的用户配置和文件，不上传个人资料。

默认安装 `/Applications/Mac 触发角.app`；该目录不可写时使用 `~/Applications/Mac 触发角.app`，已有标准位置副本会复用。始终报告安装器实际选择的路径。遇到正在运行的 App，先让它通过菜单正常退出，再重试，不强制终止。身份、签名、权限或路径有问题时查明原因，不以删除旧 App、sudo 或重置配置强行继续。`--check` 用于安装前检查，`--no-open` 用于仅安装。

## 首次打开与检查

从安装器报告的实际路径用 `open "<实际路径>"` 正常打开，检查该路径的 App 进程与菜单栏图标。安装器复制成功不代表系统已经允许启动。

预览版可能被 macOS 拦截。核对来源后，按系统实际提示由用户到“系统设置 → 隐私与安全性 → 仍要打开”确认（若设备政策允许）。不清除 quarantine、不关闭 Gatekeeper、不安装信任证书，不用直接运行内部可执行文件代替系统首次打开。若提示恶意软件、证书吊销或损坏，停止并反馈，不当作普通确认。[Apple 安全打开应用说明](https://support.apple.com/en-us/102445)

首次正常启动会尝试默认启用“登录时自动启动”。检查菜单勾选或设置状态；系统待审批时引导用户到“系统设置 → 通用 → 登录项”完成。用户已有关闭选择时保留，不在升级时反复开启，不承诺实际注销／重启已测过。

截图需要屏幕录制权限；仅按用户实际需要引导系统授权，不重置系统隐私权限、不修改用户原有系统触发角配置。打开触发角设置，检查菜单栏、剪贴板历史或文件中转站等所需功能；剪贴板或截图测试用临时内容，不发送消息或删除用户文件。不要自动运行开发演示、自测或诊断参数来替代首次使用检查。

## 以后重新打开

关机后再登录：登录项已获准且保持开启时自动运行。手动点击“退出 Mac 触发角”只结束当前运行；可随时在 Finder 的“应用程序”双击 **Mac 触发角**，或按 `⌘ 空格` 搜索“Mac 触发角”打开。用户目录安装时指出实际 `~/Applications` 位置。它是菜单栏 App，没有常驻 Dock 图标；关闭窗口与退出应用要区分。

交付实际 App 版本、安装位置、签名／下载校验结果、是否已经启动，以及仍需用户完成的系统确认或权限。只有完成的环节才写“已完成”。普通升级继续查询最新稳定版，预览版仅按用户明确选择安装；不删除设置、不改变用户已选择的登录启动状态。
