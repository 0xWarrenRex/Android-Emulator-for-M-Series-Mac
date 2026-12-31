# Orbit Play

Android 15 desktop and multi-window player for Apple silicon Macs.
适用于 Apple 芯片 Mac 的 Android 15 桌面与多窗口游戏客户端。

[下载稳定版 · Latest release](https://github.com/0xWarrenRex/OrbitPlay/releases/latest) · [发布说明 · Release notes](RELEASE.md)

## 效果图 · Screenshots

![Orbit Play 多窗口 · Four Android apps in Orbit Play](docs/images/client.png)

时钟、两款游戏和设置在同一台虚拟设备上运行。上图将实测的安卓画面载入 macOS 客户端视图。
The macOS client view above displays a captured Android session with Clock, two games and Settings.

| 平板桌面 · Tablet | 手机桌面 · Phone |
| --- | --- |
| <img src="docs/images/tablet.png" width="600" alt="Android 15 平板桌面"> | <img src="docs/images/phone.png" width="190" alt="Android 15 手机桌面"> |

## 功能 · Features

- 桌面启动应用、拖入 APK 安装、手机和平板模式。Launch apps from the Android home screen, drop APK files to install and switch between phone and tablet layouts.
- 2 至 4 个应用并排显示，支持触控、独立游戏键位和 ⌘V 纯文本粘贴。Tile two to four apps, map keys, use touch input and paste plain text with Command-V.
- 本地共享内存传输画面，使用带令牌认证的模拟器控制接口。Frames use local shared memory with an authenticated emulator control channel.

<a id="setup"></a>
## 安装 · Setup

1. 使用 macOS 14 或更新系统及 Apple 芯片。安装 [Android SDK 命令行工具](https://developer.android.com/studio#command-line-tools-only)，确保终端能运行 `sdkmanager`。Requires macOS 14 or later on Apple silicon with Android SDK command-line tools on PATH.
2. 从同一个 Release 下载 `setup.sh` 和 `OrbitPlay-arm64.zip`。阅读脚本，在下载目录运行 `bash setup.sh`，按提示处理 SDK 许可。已有 Orbit Play 运行环境可以跳过脚本。Download both assets. Review and run the setup script from its download directory if this is your first installation.
3. 解压后把 Orbit Play 放入当前用户可写的应用程序目录再启动。应用使用本地签名，未做 Apple 公证。Extract the app into a writable Applications folder. The build is ad hoc signed and has not been notarized by Apple.

Google Android Emulator and the Google Play ARM64 API 35 image are installed separately by sdkmanager and subject to Google's terms. The release does not bundle them. The runtime and user data share the Orbit15 folder under the current user's Library/Application Support. Keep this folder when upgrading. Power off Android before backing up.

系统镜像、模拟器引擎单独安装，更新客户端时保留运行环境及存档。数据分区按需自动扩容，默认上限 64 GB，可在「设备与性能」中选择档位或手动输入上限（16–1024 GB）。部分游戏会限制模拟器、自由窗口或粘贴功能。Android 应用是否能同时保持前台由系统和应用共同决定，输入焦点只有一个。

## 更新与代理 · Updates and proxies

![更新与代理设置 · GitHub update and proxy settings](docs/images/updates.png)

打开右上角下载图标或按 ⇧⌘U。默认启动时和运行期间每 6 小时检查 GitHub 最新稳定版。也可手动「保存并检查」。发现新版后显示应用内提醒，下载前由用户确认。保存进度、关闭安卓后，选择「安装并重启」。

- 仓库可填 `owner/repository` 或 GitHub 仓库链接。加速前缀应为可信 HTTPS 服务，它会放在 GitHub 完整链接之前。
- 更新代理支持 `http://127.0.0.1:7890`、HTTPS、SOCKS5 和 SOCKS5H。留空读取系统静态代理或环境变量。直连会忽略这些网络代理，仍保留已填写的加速前缀。
- 安卓代理仅支持无认证 HTTP 代理，在下次启动安卓时生效。上述设置不更改 macOS 全局代理。不支持在地址中填写账号、密码或令牌。

Open Updates and Proxies with Shift-Command-U. The app checks at launch and every six hours while running. An HTTPS prefix can accelerate GitHub downloads. The updater proxy and Android HTTP proxy are independent. Proxy credentials are unsupported. Downloads require a signed manifest, matching SHA-256 digest, valid bundle identity and a newer build number. Save progress and shut down Android before installing. The updater only replaces the macOS client.

## 构建 · Build

需要 Swift 和 macOS SDK、Go（见 bridge/go.mod）、JDK 17 或更新版本、Android SDK Platform 35 和 Build Tools 35.0.0。设置 ANDROID_HOME 后执行下列命令。

```sh
bash build.sh
```

The app is written to dist. The bridge uses the checked-in protobuf bindings. Android modules use an automatically created local development keystore. Do not distribute signing keys. Local builds that use different APK signing keys cannot overwrite existing helper apps in an existing emulator.

## 发布 · Publishing

维护者应递增 VERSION 中的版本及构建号，更新 RELEASE.md 和 docs/images 中的四张效果图，完成双语提交及源码和二进制隐私检查后推送 main。发布机需有与 release.pub 匹配的私钥、最初的 Android 模块签名库和已登录的 GitHub CLI。将本地检查脚本放在 scripts/sanitize-check.sh，再执行 `bash scripts/publish.sh`。脚本会构建、检查、签名、建立草稿并发布正式版，最后回读附件验证。不要重新生成已有项目的密钥。

Refresh the four screenshots under `docs/images` before releasing. The publishing script checks their README references and embeds commit-pinned images in the release notes.

For a new independent distribution, run `swift scripts/key.swift` on the publishing Mac and record only its public output in release.pub. Configure your own repository in Release.swift and scripts/publish.sh before building. Existing clients accept only their embedded key. Keep the private release key and Android keystore outside Git and back them up securely.
