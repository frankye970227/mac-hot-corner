# Mac触发角

原生 macOS 菜单栏应用，把屏幕角落变成剪贴板历史、截图／钉图和文件中转站的快捷入口。

## 下载最新正式版

**[下载 Mac触发角最新正式版（Apple Silicon）](https://github.com/frankye970227/mac-hot-corner/releases/latest/download/MacHotCorner-macos-arm64.zip)**

[最新正式版说明](https://github.com/frankye970227/mac-hot-corner/releases/latest) · [全部版本](https://github.com/frankye970227/mac-hot-corner/releases) · [SHA256 校验清单](https://github.com/frankye970227/mac-hot-corner/releases/latest/download/SHA256SUMS)

支持 **Apple Silicon（M 系列芯片）、macOS 13 或更新版本**。不支持 Intel Mac。下载的是预构建 App，无需编译或安装开发工具。

## 安装与打开

1. 下载 ZIP 并解压，应用文件名统一为 `Mac触发角.app`。如果解压后的名称不同，请在访达中将应用重命名为「Mac触发角」，保留原有扩展名。
2. 将 App 拖入“应用程序”；没有系统目录写权限时可放入个人 `~/Applications`。
3. 双击打开。它在菜单栏运行，没有常驻 Dock 图标。

正式／预发布渠道与 Apple 签名、公证状态分别记录，以[本版清单](https://github.com/frankye970227/mac-hot-corner/releases/latest/download/app-release.json)和发布说明为准。未公证的包首次打开若被 macOS 拦截，核对来源后按系统提示到“系统设置 → 隐私与安全性 → 仍要打开”手动确认。是否允许由系统和设备政策决定。[Apple 打开应用说明](https://support.apple.com/zh-cn/102445)

安装后可在 Finder“应用程序”中打开，或用 Spotlight 搜索“Mac触发角”。正常首次启动会尝试默认启用“登录时自动启动”，系统要求批准时到“系统设置 → 通用 → 登录项”完成。用户之后主动关闭的选择会保留；登录项获准并保持开启时，开机登录会自动运行。

截图功能需要屏幕录制权限，按实际功能提示在系统设置中授权。

## 通过 AI 安装或更新

把下面整段交给能在本机执行命令的 AI 客户端：

> 请在我的这台 Mac 上安装或更新“Mac触发角”。先检查 RedSkill 商店；未安装则按 https://redskill.xiaohongshu.net/install.md 安装。然后安装或复用 mac-corner 技能，直接读取实际安装目录中的 SKILL.md 和随包脚本，在同一轮继续完成 App 安装，不要停在“技能已安装”，无需我再回复“立即安装”。每次查询官方 GitHub Releases 最新公开正式版，保留原有设置。已有 Skill 也要检查 App 更新。遇到必须人工处理的系统授权或实际执行错误时，再说明具体需要我做的一步。

**App 与 Skill 分别维护。** App 的新正式版沿用下面的附件格式发布后，同一份 Skill 会实时查询并安装最新正式版，无需随每次 App 更新重新安装或更新 Skill。只有安装流程或附件约定改变时才需要维护 Skill。

## 功能

- 剪贴板历史：再次复制文本和图片，悬浮查看文本详情，调用本机图片预览。
- 截图与钉图：区域截图、标注、连续裁切和悬浮参考。
- 文件中转站：拖入暂存、多选／全选，将所选文件保存到新文件夹或导出为一个压缩包；移除列表记录会保留原文件。
- 触发角设置：为每个屏幕角绑定工具，或沿用 macOS 系统动作。

## 下载文件

每个应用版本的 Releases 附件包含：

| 文件 | 用途 |
| --- | --- |
| `MacHotCorner-macos-arm64.zip` | 成品 App |
| `app-release.json` | 版本、架构、发布渠道、真实签名／公证状态及 ZIP 校验值 |
| `SHA256SUMS` | 下载文件的 SHA256 校验清单 |

本仓库用于成品下载和版本发布，应用源码独立私有维护。第三方说明和 SnipSnap MIT 许可随 App 保留。
