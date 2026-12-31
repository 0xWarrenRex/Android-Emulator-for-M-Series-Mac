# 安卓模拟器 for M系列 Mac

Android 15 desktop and multi-window player for Apple silicon Macs.
适用于 Apple 芯片 Mac 的 Android 15 桌面与多窗口游戏客户端。

[下载稳定版 · Latest release](https://github.com/0xWarrenRex/Android-Emulator-for-M-Series-Mac/releases/latest) · [发布说明 · Release notes](RELEASE.md)

> **[使用许可](LICENSE) · 仅供个人学习使用，禁止商用、二次开发及再分发。**
> 仅允许为个人学习编译和运行未修改的版本。第三方组件遵循[各自的许可](Licenses/)。
>
> **[License](LICENSE) · Personal learning only.** Commercial use, derivative development and redistribution are prohibited. Third-party licenses remain in effect.

原名 Orbit Play。GitHub 仓库已更名。为兼容旧版自动更新，安装包文件名和应用标识保持不变，已有设备和存档沿用原目录。

## 效果图 · Screenshots

![安卓模拟器 for M系列 Mac 多窗口 · Four Android apps in 安卓模拟器 for M系列 Mac](docs/images/client.png)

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
3. 解压后把 `Orbit Play.app` 放入当前用户可写的应用程序目录再启动。应用使用本地签名，未做 Apple 公证。Extract the app into a writable Applications folder. The build is ad hoc signed and has not been notarized by Apple.

Google Android Emulator and the Google Play ARM64 API 35 image are installed separately by sdkmanager and subject to Google's terms. The release does not bundle them. The runtime and user data share the Orbit15 folder under the current user's Library/Application Support. Keep this folder when upgrading. Power off Android before backing up.

系统镜像、模拟器引擎单独安装，更新客户端时保留运行环境及存档。首次安装默认创建 64 GB 数据盘，升级保留原设备。扩容时保留设备身份和原有数据盘。部分游戏会限制模拟器、自由窗口或粘贴功能。Android 应用是否能同时保持前台由系统和应用共同决定，输入焦点只有一个。

### 数据盘与锁屏 · Storage and screen lock

![设备与性能 · Device settings](docs/images/storage.png)

1. 先备份重要游戏进度。点击右上角电源键关闭安卓，在「设备与性能」里确认当前设备，填写更大的**目标总容量**，点击「扩容」。已有独立设备仍可切换，扩容不会合并不同设备。
2. 目前支持 APFS 和 Android 15 Google Play ARM64 r9（构建 12592187），仅可增大，最大 1024 GB。首次从 Google 下载约 1.78 GB 官方维护镜像，按 [Android SDK 协议](https://developer.android.com/studio/terms)使用。预留至少 11 GB 加每 32 GB 目标容量约 1 GB 的 Mac 空间，实际游戏数据另计。
3. 维护系统启动时暂停安卓应用框架，避免 Google Play 服务回退。仅在本机副本上使用 Google APIs 调试镜像的管理员权限，将只读 APEX 挂载切换到校验过的内存副本，正常卸载数据分区。离线检查文件系统、扩容并复检，随后回到 Play 镜像，核对设备标识、应用版本、UID、数据目录和实际容量。不会询问或保存安卓 PIN。请保持供电，等待完成再启动。核验失败时继续使用原盘。
4. 首次启动后先用原 PIN 解锁并核对游戏进度。若需回退，关机后点击「切换恢复点」，再次切换可返回扩容盘。两份数据分别保留，不合并后续改动。历史恢复点保存在相应设备目录的 Recovery- 子目录，随写入逐步占用磁盘，不能代替异盘备份。

![离线扩容示例 · Offline expansion preview](docs/images/offline.png)

![扩容下载进度 · Storage image download](docs/images/transfer.png)

上图为下载界面示例。扩容使用「更新与代理」中保存的更新代理或强制直连设置，留空时跟随系统静态代理或环境变量。GitHub 加速前缀和安卓代理均不参与 Google 下载。使用代理前先按 ⇧⌘U 保存设置，再启动扩容。

下载时显示已下载量、总量、百分比、速度和预计剩余时间。可以暂停、继续或取消。网络中断后最多自动重试两次。取消或退出后，下次启动扩容会从本地缓存续传。完整镜像通过 SHA-256 校验后可重复使用。若已完成下载，扩容时将直接检查缓存。

The download preview uses sample progress values. The Google image uses the saved update proxy or direct connection setting, independently of the GitHub mirror and Android proxy. Pause or resume in place, or cancel and restart expansion later. Interrupted transfers retry twice. Completed downloads are verified against the pinned SHA-256 digest.

部分游戏可能要求重新登录或重新验证设备。请勿在未验证进度前删除恢复点。侧栏可休眠或唤醒安卓，锁屏时自动暂停游戏键位映射。

Power off Android and open Device & Performance. Enter a larger total capacity for the current device. Expansion requires APFS and Android 15 Google Play ARM64 r9 (12592187). The first run downloads a verified Google APIs maintenance image (about 1.78 GB) under the Android SDK agreement. 安卓模拟器 for M系列 Mac runs resize2fs with elevated privileges on a local clone, then reboots the clone under the original Play image and checks identity, packages, data directories and usable space before switching. Your PIN stays on Android. Keep an independent backup and verify game progress after unlocking. Some apps may require sign-in. Switch recovery points while powered off to undo or redo the last change. Device histories stay separate.

## 生物识别与隐私 · Biometrics and privacy

![生物识别与隐私设置 · Optional biometric controls](docs/images/privacy.png)

点顶部指纹图标打开设置。全部默认关闭。⇧⌘L 手动锁定客户端。启动验证、闲置锁定、休眠锁定和应用锁只遮挡 安卓模拟器 for M系列 Mac 的界面，应用检测有延迟。安卓仍在运行，ADB、音频和已授权的摄像头可继续工作，不适合保护敏感数据。

- 开启 Touch ID 桥接后，点「安卓指纹录入」，按 Android 提示自行设置屏幕锁。每次需要触摸时，通过 Mac Touch ID 发送一次虚拟指纹 1。必要时再次点击侧栏指纹按钮。所有已获 Mac 授权的手指对应同一个虚拟编号。安卓收不到真实指纹，虚拟传感器仍可被其他模拟器工具操作，仅供测试。
- 「录入人脸」先要求 Mac 系统验证，再通过内置相机采集正面和转头样本。使用 Vision 和本地 SFace 模型，特征保存在本机钥匙串，可随时删除。人脸仅解锁 安卓模拟器 for M系列 Mac 界面，不发送安卓指纹。二维图像可能被照片或视频欺骗，误识率未校准。
- 「查找摄像头」需用户授权。选择设备后重启安卓，Android 内还需给具体应用授权。相机顺序可能变化。不要使用这些功能代替支付、安全登录或实名认证。

Open the fingerprint icon to opt in. Shift-Command-L conceals the client. App detection may briefly expose content and does not isolate Android or restrict ADB. Touch ID confirms a single simulated sensor contact per request. The built-in camera can unlock the client using local SFace matching with a head-turn challenge. The template is stored in the local Keychain. This experimental 2D feature may accept a replay. Hardware tests with an enrolled user and physical webcam are pending. These controls are unsuitable for payments or high-assurance verification.

## 更新与代理 · Updates and proxies

![更新与代理设置 · GitHub update and proxy settings](docs/images/updates.png)

打开右上角下载图标或按 ⇧⌘U。默认启动时和运行期间每 6 小时检查 GitHub 最新稳定版。也可手动「保存并检查」。发现新版后显示应用内提醒，下载前由用户确认。保存进度、关闭安卓后，选择「安装并重启」。

- 仓库可填 `owner/repository` 或 GitHub 仓库链接。加速前缀应为可信 HTTPS 服务，它会放在 GitHub 完整链接之前。
- 更新代理支持 `http://127.0.0.1:7890`、HTTPS、SOCKS5 和 SOCKS5H。留空读取系统静态代理或环境变量。直连会忽略这些网络代理，仍保留已填写的加速前缀。
- 安卓代理仅支持无认证 HTTP 代理，在下次启动安卓时生效。上述设置不更改 macOS 全局代理。不支持在地址中填写账号、密码或令牌。

Open Updates and Proxies with Shift-Command-U. The app checks at launch and every six hours while running. An HTTPS prefix can accelerate GitHub downloads. The updater proxy and Android HTTP proxy are independent. Proxy credentials are unsupported. Downloads require a signed manifest, matching SHA-256 digest, valid bundle identity and a newer build number. Save progress and shut down Android before installing. The updater only replaces the macOS client.

## 构建 · Build

需要 Swift 和 macOS SDK、Go（见 bridge/go.mod）、JDK 17 或更新版本、Android SDK Platform 35 和 Build Tools 35.0.0。本地模型来自 [OpenCV Zoo SFace](https://github.com/opencv/opencv_zoo/tree/main/models/face_recognition_sface)，经校验并转换到 Core ML，许可见 [Apache 2.0](Licenses/SFace.txt)。需要完整 Xcode 和 Python 3.13 环境。设置 ANDROID_HOME 后执行下列命令。

```sh
python3 -m pip install coremltools==9.0 onnx==1.24.0 numpy==2.3.5
bash scripts/test-bio.sh
bash scripts/test-storage.sh
bash build.sh
```

The app is written to dist. The bridge uses the checked-in protobuf bindings. Android modules use an automatically created local development keystore. Do not distribute signing keys. Local builds that use different APK signing keys cannot overwrite existing helper apps in an existing emulator.

## 维护者发布流程 · Maintainer publishing

维护者应递增 VERSION 中的版本及构建号，更新 RELEASE.md 和 docs/images 中的八张效果图，完成双语提交及源码和二进制隐私检查后推送 main。发布机需有与 release.pub 匹配的私钥、最初的 Android 模块签名库和已登录的 GitHub CLI。将本地检查脚本放在 scripts/sanitize-check.sh，再执行 `bash scripts/publish.sh`。脚本会构建、检查、签名、建立草稿并发布正式版，最后回读附件验证。不要重新生成已有项目的密钥。

Refresh the seven screenshots under `docs/images` before releasing. The publishing script checks their README references and embeds commit-pinned images in the release notes.
