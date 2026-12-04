# 安装 Sill 简体中文版

需要先有[独立构建工作流](../.github/workflows/localization-build.yml)成功生成的产物。打开 fork 的 GitHub Actions，选择对应分支和提交的运行记录，再从 Artifacts 下载。GitHub 通常会在产物外再包一层 ZIP。

## macOS

1. 下载 `Sill-zh-Hans-macOS`，解压并打开 `Sill-zh-Hans-macOS.dmg`。
2. 将 `Sill.app` 拖到“应用程序”。测试前先退出正在运行的 Sill。如果需要保留原版，请勿覆盖原有应用。
3. 打开 Sill，按提示在系统设置中授权屏幕录制、辅助功能和本地网络权限。
4. 在“系统设置”›“通用”›“语言与地区”中将简体中文设为首选语言，或为 Sill 单独选择简体中文。退出并重新打开 Sill 后检查菜单和设置。

CI 使用临时签名，产物未经 Apple 公证。若 macOS 阻止从可信来源下载的构建，优先在本机用自己的 Apple Development 身份构建。临时签名随二进制变更，更新后可能需要重新授权。

在具备合适 Xcode 版本的 Mac 上，可以在仓库根目录运行：

```sh
python3 Scripts/check-localizations.py
SILL_SIGN_IDENTITY='Apple Development: 你的身份' Scripts/make-app.sh
Tests/checks/run-all.sh
```

脚本输出位于 `.build/Sill.app`。请使用钥匙串中实际存在的签名身份。

## iPhone 和 iPad

要侧载，请下载 Actions 产物 `Sill-zh-Hans-IPA`，解压外层 ZIP 后，将 `Sill-zh-Hans-unsigned.ipa` 导入 AltStore 或 Sideloadly 等支持重新签名的工具。使用自己的 Apple 账户签名后安装到 iPhone 或 iPad。如果设备提示开启开发者模式，请在“设置”›“隐私与安全性”中按系统提示开启。

`Sill-zh-Hans-iOS-unsigned` 包含无签名的设备版 `Sill.xcarchive`。要安装到设备，先使用自己的 Apple 开发团队、可用的 App 标识符、签名证书和匹配的描述文件进行签名。上游 App 标识符归属相应开发团队，自己的团队可能需要分配新的标识符。

最直接的真机测试方式是在 Xcode 27.1 打开 `iOSClient/Sill.xcodeproj`，选择 Sill target，在 Signing & Capabilities 设置自己的 Team 和 Bundle Identifier，然后选择设备运行。要签发归档，可在配置好签名后从自己的工程重新 Archive，再使用 Xcode Organizer 进行对应的分发流程。无签名归档无法直接安装，也不能直接上传 App Store Connect。

在 iOS 或 iPadOS 的“设置”中选择简体中文作为首选语言，或在“设置”›“App”›“Sill”中选择应用语言（若系统显示此选项），然后重开应用。

## GitHub Actions

独立工作流在 `localization/zh-Hans` 分支更新时运行。工作流沿用上游的 `xcode-27` runner 标签，并显式检查 Xcode 27 和 27.1 的可用性。若 fork 出现一直排队或找不到 runner，请在仓库中确认该标签的 macOS runner 可用。设备归档和模拟器构建关闭签名，Mac 构建采用临时签名。设备归档如使用了 Xcode beta 构建，仅用于开发验证，分发时请使用 Apple 当前接受的正式版工具链。
