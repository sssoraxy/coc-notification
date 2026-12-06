# 构建说明

## 环境

- macOS 与 Xcode；构建 iOS 18 的动态时间文本需要支持相应 SDK 的 Xcode 版本。
- Python 3，用于生成 Xcode 工程和打包 IPA。
- iPhone / iPad 运行环境为 iOS / iPadOS 17 及以上。

项目使用 SwiftUI 和 WidgetKit，没有第三方 Swift 包依赖。根目录 README 面向安装和使用应用的用户。

## 使用 Xcode 安装

1. 下载或克隆仓库，打开 `VillageTracker.xcodeproj`。
2. 在 `VillageTracker/Config/Shared.xcconfig` 中设置自己的 `APP_BUNDLE_IDENTIFIER` 和 `APP_GROUP_IDENTIFIER`。
3. 为主应用和 `VillageTrackerWidget` 选择同一个开发者 Team；两者需要共享同一个 App Group，并有各自匹配的签名和描述文件。
4. 选择 `VillageTracker` scheme 和真机设备，构建并运行。

如果只安装主应用，可使用本地存储和升级提醒；桌面小组件需要保留扩展并具备有效的共享权限。

## 构建待重签的 IPA

```bash
bash VillageTracker/Scripts/build_unsigned.sh
```

脚本会生成工程并构建真机 arm64 Release 包，输出到 `dist/`。打包时使用无证书的临时签名保留 App Group 声明，安装前仍需用自己的账号或证书重新签名。

构建完成后，用下列命令生成 SideStore 自签版：

```bash
python3 VillageTracker/Scripts/package_ipa.py --sidestore
```

它只在打包副本中将主应用和扩展的系统显示名称设为 `VillageTracker`，以兼容 App ID 名称注册。源码配置和应用内部中文文案保持原样。

公开发布前，还应检查 IPA 的文件与二进制内容。签名证书、描述文件、设备标识、真实数据和本机路径都不应随发布包公开。建议在使用通用路径的临时构建目录中生成公开版本，并移除二进制的调试符号。

## 使用自己的开发者签名导出

登录 Xcode 开发者账号并准备好相应权限后，可运行：

```bash
bash VillageTracker/Scripts/build_signed.sh YOUR_TEAM_ID com.example.villagetracker group.com.example.villagetracker
```

签名导出放在 `dist/signed/`。不要将自己的 Team 信息、证书、描述文件或设备清单提交到仓库。

## 核心测试

```bash
swift test --package-path VillageTracker --scratch-path build/CoreTests --jobs 2
```

测试覆盖数据解析、加成计算、工位、通知计划、免打扰时段、首页刷新时机、小组件导入链接、列表和时间线。它们使用虚构账号，不需要导入真实村庄，也不启动 iOS 模拟器。

## 目录

| 目录 | 内容 |
| --- | --- |
| `VillageTracker/Core` | 数据模型、导出解析、加成、通知与小组件计划 |
| `VillageTracker/App` | 原生界面、系统通知、网络资料与快捷指令 |
| `VillageTracker/Shared` | 共享存储和显示组件 |
| `VillageTracker/Widget` | 小组件时间线和配置 |
| `VillageTracker/Tests`、`VillageTracker/UITests` | 核心测试与界面测试 |
| `VillageTracker/Scripts` | 工程生成、构建、打包和预览工具 |
| `docs/images` | 使用虚构数据生成的布局预览 |
| [GitHub Releases](https://github.com/sssoraxy/coc-notification/releases) | 已检查的待重签安装包和 SHA-256 校验文件 |

本机 `build/`、`dist/`、私钥、描述文件及诊断记录已加入忽略规则。安装包和校验文件通过 GitHub Releases 发布，IPA 文件不提交到源码目录。
