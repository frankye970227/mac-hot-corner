# Mac 触发角

原生 macOS 菜单栏应用，把屏幕角落变成剪贴板历史、截图／钉图和文件中转站的快捷入口。

## 下载成品应用

**[⬇ 下载 Mac 触发角 3.6.7（Apple Silicon）](https://github.com/frankye970227/mac-hot-corner/releases/download/v3.6.7-preview.1/MacHotCorner-macos-arm64.zip)**

[全部版本](https://github.com/frankye970227/mac-hot-corner/releases) · [本版说明](https://github.com/frankye970227/mac-hot-corner/releases/tag/v3.6.7-preview.1) · [SHA256 校验清单](https://github.com/frankye970227/mac-hot-corner/releases/download/v3.6.7-preview.1/SHA256SUMS)

仅支持 **Apple Silicon（M 系列芯片）、macOS 13 或更新版本**，**不支持 Intel Mac**。下载的是预构建 App，无需编译或安装开发工具。

## 安装与打开

1. 下载上方 ZIP 并解压，得到 `MacHotCorner.app`。
2. 将 App 拖入“应用程序”；没有系统目录写权限时可放入个人 `~/Applications`。
3. 双击打开。它在菜单栏运行，没有常驻 Dock 图标。

当前 3.6.7（120）为开发签名、尚未 Apple 公证的预览版。首次打开**若被 macOS 拦截**，核对来源后按系统提示到“系统设置 → 隐私与安全性 → 仍要打开”手动确认。是否允许由系统和设备政策决定。[Apple 打开应用说明](https://support.apple.com/zh-cn/102445)

安装后可在 Finder“应用程序”中打开，或用 Spotlight 搜索“Mac 触发角”／“MacHotCorner”。正常首次启动会尝试默认启用“登录时自动启动”，系统要求批准时到“系统设置 → 通用 → 登录项”完成。用户之后主动关闭的选择会保留；登录项获准并保持开启时，开机登录会自动运行。手动退出后也可随时搜索重开。

截图功能需要屏幕录制权限，按实际功能提示在系统设置中授权。

## 功能

- 剪贴板历史：找回并再次复制先前内容。
- 截图与钉图：区域截图、标注、连续裁切和悬浮参考。
- 文件中转站：拖入暂存，整行多选／全选，将所选文件复制到指定文件夹；移除列表项会保留原文件。
- 触发角设置：为每个屏幕角绑定工具，或沿用 macOS 系统动作。

## 本版修复

移除应用内「本地便笺」，保留「交给 macOS」及系统原生快速备忘录。旧绑定沿用对应角现有的系统动作；以前的正文保留在 `~/Library/Application Support/MacHotCorner/quick-note.txt`，可用「文本编辑」打开。

## 下载文件

每个应用版本的 Releases 附件包含：

| 文件 | 用途 |
| --- | --- |
| `MacHotCorner-macos-arm64.zip` | 成品 App |
| `app-release.json` | 版本、架构、签名状态及 ZIP 校验值 |
| `SHA256SUMS` | 下载文件的 SHA256 校验清单 |

本仓库用于成品下载和版本发布，应用源码独立私有维护。第三方说明和 SnipSnap MIT 许可随 App 保留。
