# Android WiFi Control 3.0.0

## 下载

[GitHub Releases](https://github.com/rizetngan/android-wifi-control/releases/tag/v3.0.0)

- **Windows**: Android-WiFi-Control-v3.0.0-Windows.exe（单文件启动器，首次联网获取经校验的官方 scrcpy 组件）
- **Android**: android-wifi-control-companion-3.0.0.apk（设备助手，需用户确认安装）
- Android-WiFi-Control-v3.0.0-Windows.zip：仅供已安装 2.2.x 的自动更新流程迁移使用。正常首次安装、手动升级直接用 EXE。
- SHA256SUMS.txt：正式发布资产完整性校验。Windows EXE 未经 Authenticode 签名；Android APK 签名与 1.0.2 一致，具备覆盖更新能力。

## 本次更新

- Windows 启动器整合连接组件、设备识别、投屏、自动更新、安卓设备助手。
- 电脑键鼠支持中文输入法和常用 Ctrl+A/C/X/V/Z/Y；保留设备键盘，两种输入方式。
- 可信网络中的按需连接：已授权电脑发送签名请求，安卓端恢复 TLS 无线调试；投屏期间续租，断开后 180 秒自动释放连接保活并关闭助手自己开启的无线调试。
- 不包含跨互联网远程控制、互联网推送、定时启动应用、无障碍控制。没有新增公网 ADB 端口或关闭其他应用后台的操作。

## 已验证

在荣耀 Android 14 平板上，通过系统应用启动管理中只允许该应用后台活动后，1.0.2 功能版本真实验收：

- 息屏 60 秒后发出签名请求，新 TLS 连接在 14.57 秒内建立，屏幕保持息屏。
- 实际断开并恢复 Wi-Fi 后，签名连接请求在 8.19 秒内建立新 TLS 连接。
- 正常打开 Windows 单 EXE，自动匹配同一已登记设备，新 TLS 连接约 6.2 秒。
- 关闭实际投屏后约 180 秒，助手开启的无线调试关闭，助手的 CPU 唤醒锁释放；另一次超时清理也通过。
- Android 正式版 3.0.0 与上述已验证的功能版 Java 和资源一致，仅统一版本与签名构建流程；Windows 正式包重新完成 Windows PowerShell 5.1 协议、安全配置、重连、解析以及 WPF 启动回归。

这些时间是所测设备及环境的结果，其他厂商、网络、深度休眠或系统后台限制可能不同。未测过夜电池容量变化。旧版图示保留于 docs/media 供查阅历史，不代表 3.0.0 的新界面。

## 构建与发布

1. Android：见 android/README.md，使用 Android SDK 及独立的维护者签名配置。签名私钥和口令不进入 Git。
2. Windows：在仓库根目录运行 `python launcher/build_payload.py --apk </path/android-wifi-control-companion-3.0.0.apk> --sha256 <sha256>`，然后在 Windows 的 .NET Framework 环境运行 launcher/build.cmd。生成的 payload.zip、EXE、APK 均为构建产物。
3. 2.2.x 迁移包：`python legacy-bridge/build_bridge.py --legacy-repo <完整历史的仓库路径> --exe <Android-WiFi-Control-v3.0.0-Windows.exe> --sha256 <exe-sha256> --out <Android-WiFi-Control-v3.0.0-Windows.zip>`。生成前需要 v2.2.0 标签；它固定校验正式 EXE，且有旧版失败回退。
4. 发布包含三个资产与 SHA256SUMS.txt。自动化仅验证源码，不使用签名私钥，也不自动覆盖正式发布资产。
