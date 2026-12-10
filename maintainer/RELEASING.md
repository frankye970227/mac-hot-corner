# 发布成品应用

用户机器只下载预构建 App；编译、签名、公证由发布者完成。不得让安装用户运行这里的打包工具。

## 当前预览渠道

在 macOS 上对已验证的 Apple Silicon App 使用 `package-preview.sh`。它只操作导出副本，排除未确认再分发许可的可选壁纸，保留第三方许可，并重新用发布者已有开发签名签名。不修改正在运行的 App。身份通过参数提供，不把私钥、钥匙串或本机签名配置提交到仓库。

```sh
bash maintainer/package-preview.sh --app /path/to/MacHotCorner.app \
  --output /path/outside/repo/release --tag v3.6.4-preview.1 \
  --identity '<已有签名身份>'
```

预览版必须以 GitHub prerelease 发布，标明未公证、最低系统和真实架构；不设为 latest。同一 tag 的附件发布后保持不变，修订使用新 tag。先 draft 上传全部附件并校验，再解除 draft，避免半上传状态被安装器读取。

附件：

- `MacHotCorner-macos-arm64.zip`：根目录恰为 `MacHotCorner.app`，仅常规文件和目录，无软链接、越界路径、元数据或个人资料。
- `app-release.json`：schema_version=1，tag 与 Release tag 一致，channel 为 preview 或 stable；app 保存 bundle_id、executable、version、build、minimum_macos、architectures；asset 保存 ZIP name 与 sha256；signing 保存 kind 与 notarized。
- `SHA256SUMS`：ZIP 与 manifest 的 SHA256 各一条。
- 可附 `SKILL.md` 与完整 `mac-hot-corner-installer.zip`，它们是便携安装入口，不包含应用源码或本机维护元数据。

App 固定 bundle ID `org.dexinying.MacHotCorner`，可执行文件 `MacHotCorner`，当前 arm64、macOS 13+。build 为可比较的正整数，避免无意降级。

## 正式稳定渠道

正式 App 须使用 Developer ID Application 发布签名、Hardened Runtime、安全时间戳，并完成 Apple 公证；验证 `codesign --verify --strict --all-architectures` 与 `spctl --assess --type execute`。不要把当前本地开发签名改个标志就当成正式签名。安装器也会核验签名类型与 Gatekeeper 状态。[Apple 公证说明](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)

完成后令 channel=stable、signing.kind=developer-id、notarized=true，以非草稿、非预发布 App Release 作为 latest；保持附件文件名及 schema 一致。不发布 Skill-only latest。当前预览打包脚本不生成正式版。

## 维护 Skill

本机用户级 Skill 是维护主本；此仓库中的 SKILL.md、scripts/install.sh、agents/openai.yaml 是导出。不要把 source.json、维护登记、私有源码、证书、日志、运行配置和用户资料导出。

修改安装脚本后运行 `python3 tests/installer_test.py`、Shell 语法与 Skill 结构检查。先提交最终安装脚本取得不可变 Git SHA，再把 SKILL.md 的引导地址固定到该 SHA，同时更新脚本 SHA256；不要在 SKILL.md 中执行可变 main 脚本或网络管道。App 版本无需随 Skill 固定。
