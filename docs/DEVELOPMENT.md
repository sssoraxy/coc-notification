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

打包副本保留主应用和小组件的 `COC小助手` 显示名称。`VillageTracker` 仅用于 IPA 文件名和 app bundle 目录名。
SideStore 发布包统一命名为 `VillageTracker-<version>.ipa`，发布校验文件中的文件名应与 IPA 完全一致。

公开发布前，还应检查 IPA 的文件与二进制内容。签名证书、描述文件、设备标识、真实数据和本机路径都不应随发布包公开。建议在使用通用路径的临时构建目录中生成公开版本，并移除二进制的调试符号。

## 使用自己的开发者签名导出

登录 Xcode 开发者账号并准备好相应权限后，可运行：

```bash
bash VillageTracker/Scripts/build_signed.sh YOUR_TEAM_ID com.example.villagetracker group.com.example.villagetracker
```

企业分发使用 Enterprise 描述文件时，把最后一个参数设为 `enterprise`。例如运行：

```bash
bash VillageTracker/Scripts/build_signed.sh YOUR_TEAM_ID com.example.villagetracker group.com.example.villagetracker enterprise
```

应用组必须已在该团队注册，并同时授权给主应用与 `com.example.villagetracker.widget` 扩展。构建脚本会检查导出的 IPA 是否为两个 bundle 分别签入匹配的应用身份和应用组，并在授权不完整时以失败结束。签名导出放在 `dist/signed/`，签名诊断放在 `build/signed-ipa-signing.json`。不要将自己的 Team 信息、证书、描述文件或设备清单提交到仓库。

## 核心测试

```bash
swift test --package-path VillageTracker --scratch-path build/CoreTests --jobs 2
```

测试覆盖数据解析、三种药水按小时模拟与逐瓶撤销、工位、通知计划、免打扰时段、首页刷新时机与取消处理、小组件导入链接、列表和时间线，以及更新检测和对战查询的容错。它们使用虚构账号与注入的网络响应，不需要导入真实村庄，也不启动 iOS 模拟器。

首页、部落对战页和设置触发的在线刷新共用 `RefreshOperation`。它拥有独立任务，页面重绘或切换不会取消已经开始的刷新；同时到来的请求等待同一轮结果。Swift 取消错误及 URLSession 的取消错误不显示为操作失败，也不触发对战查询的备用线路、清空缓存或记录图标下载失败。真实的网络与存储错误仍按原有流程处理。

「自选账号」编辑器通过 `VillageAccountOptions` 提供村庄名称和标签，`accountID` 保存标签或“跟随应用当前账号”“全部村庄”对应的标识。读取旧卡片时兼容原有的 `account` 实体。验证时在卡片中指定村庄 A，再在应用中导入村庄 B，检查自选卡片是否继续显示 A 的村名和进度。

1.6.0 移除了设置中的独立「预览桌面卡片」页面。回归测试需确认「当前桌面账号」「主题与卡片风格」「进度样式」和「小组件共享检查」仍可用。「主题与卡片风格」中的示例卡片和 WidgetKit 的组件库预览仍使用共享视图。

覆盖安装时，WidgetKit 可能先请求占位画面，此时只提供尺寸。应用从系统读取已安装的卡片配置，只有同尺寸的自选卡片指向同一账号时，才记录可供占位使用的标签。快照与时间线始终使用各张卡片的配置。重新签名后，双方共同授权的容器中优先选用已有数据库的目录。

应用同步时会补齐共享目录中的最新村庄副本，本机另存上一次数据并过滤已删除的账号。共享主文件暂时缺失时，小组件只读使用共享副本。副本缺少目标村庄或共享暂不可用时，可点按卡片打开应用同步本机数据。恢复期间的时间线最长为 5 分钟。回归测试要保留原来的桌面卡片，分别验证覆盖安装、共享文件延迟出现、打开应用后恢复和主动删除村庄。

应用和快捷指令统一通过 `AppModel.commitImport` 提交村庄。共享写入成功后立即请求刷新两种卡片，并在约 2 秒后核对「自选账号」时间线。`WidgetTimelineRead` 根据卡片尺寸、账号选择和所展示村庄的导出时间生成摘要，避免把导入前开始、导入后才返回的旧时间线算作成功。占位图、备份、旧构建以及其他账号的读取不能确认本次更新。记录按组件类型保存，多张自选卡片无法通过单条记录全部确认。未确认时仅对自选类型补发一次刷新，不等待联网。验证时保留两张原卡片，依次重新导入不同等级、同一升级但缩短时间、切换另一账号、导入已无升级的数据，分别检查两张卡片。

主应用和快捷指令在保存数据时补齐估算项目的总时长，两个小组件读取旧记录时也会在内存中补齐。基础表 `Core/UpgradeDurations.json` 由 `UpgradeDurations.collect` 从 ClashKing 的 `static_data.json` 提取，按数据 ID 和目标等级记录秒数。本地缓存 `durations.json` 覆盖基础表，已安装的游戏资料热更新优先级最高。总时长只参与进度计算。

主应用和两种卡片共用 `UpgradeIcons`。建筑和陷阱按数据 ID 与目标等级取图，优先读取共享缓存和内置热更新图标，再读取离线缩略图。Xcode 只把 `Core/UpgradeIcons.plist` 放入主应用，小组件从所在的主应用包直接读取。两端各自保留 `GameData` 和 `UpgradeDurations.json`。

离线图标采用最长边 40 像素的无损 WebP，相同图片在二进制 plist 里只存一次。常规构建直接使用仓库里的图标库。重新生成时，安装 libwebp 的 `cwebp` 工具，在项目根目录执行 `swift VillageTracker/Scripts/make_upgrade_icons.swift /path/to/ClashKingAssets/assets`，也可在命令末尾传入 `cwebp` 的完整路径。本版素材来自 [ClashKingAssets](https://github.com/ClashKingInc/ClashKingAssets/tree/996a639ec887560bead815f76bc3942d1c931930/assets)。

iOS 18 及以上通过 `.durationOffset(to:)` 和 `Duration.UnitsFormatStyle` 保留中文单位和两位数字。向下取整使到点后的第一秒显示全零，两层由系统驱动的计时遮罩在此期间切换到固定的零值，直至旧条目被替换。检查桌面卡片时应覆盖 `01秒 → 00秒 → 59秒` 和到期后刷新延迟这两种情况。

小组件的百分比、进度条和圆环按时间线条目的日期计算。所选账号仍有升级时，每 5 分钟预排一次进度快照，升级全部完成后恢复每 30 分钟的常规快照。升级、加成、冷却和对战结束的状态切换仍单独插入时间线。每批最多 16 条动态倒计时快照，iOS 17 保留分钟快照和每批 60 条的限制。预排快照共用同一份导出，不会重新读盘。「当前账号」在最后一条快照时请求下一批；「自选账号」取最后一条快照与 30 分钟后两者中较早的时间请求重读。App 进入前台或后台时也独立请求刷新小组件，实际显示时机由 WidgetKit 调度。

`WidgetListPlan` 按家乡、建筑大师基地、其他升级分配空间。每组先为分类各保留一个项目，再按完成时间填充；家乡使用完所需空间后才分配建筑大师基地，因此新导入的长时升级不会被更快完成的建筑大师基地项目挤掉。`WidgetHeaderPlan` 使用实际字体测得的文字宽度安排加成换行，显示和高度预算共用同一结果。预览使用与系统动态倒计时相同的负号和单位，以便检查真实占用宽度。App 和快捷指令都在共享数据保存后立即请求小组件刷新，再等待通知排程。

## 发布与更新检测

正式版本使用 `vX.Y.Z` 格式的 tag，例如 `v1.6.0`。Release 标题使用 `COC小助手 1.6.0`，附件为 `VillageTracker-1.6.0.ipa` 和 `SHA256SUMS-1.6.0.txt`。内部 build 号只用于应用构建。发布文案见 `docs/RELEASE_NOTES_1.6.0.md`，外观变动统一写「优化了 UI」。

关于页会并行检查 GitHub 最新正式 Release 和 jsDelivr 的 `testingcf`、`gcore` 两条 CDN 线路。成功检查间隔为六小时，手动检查不受此间隔限制；连接失败会保留上次结果。CDN 线路读取独立 `release-info` 分支的 `latest.json`，不读取源码分支。

游戏小更新（新等级升级时长、新单位中英文名称与图标）通过 `release-info` 分支的 `game-data.json` 与 `icons/` 目录热分发；应用在启动、回到前台（6 小时节流）或手动刷新时并行检查 CDN 与 GitHub Raw，发现新版本后在首页顶部显示更新提示条。可通过 `.github/workflows/sync-game-data.yml` 或 `VillageTracker/Scripts/sync_fandom_patch.py` 从 Fandom Wiki API 一键同步新等级数据。

`.github/workflows/release-update-feed.yml` 在正式 Release 发布或编辑后刷新版本信息，也支持手动运行。首次部署应在发布后验证 `release-info/latest.json` 与最新 Release 一致，并验证两条 CDN 地址可读取该文件。GitHub 的 CDN 分支有缓存，版本刚发布时可能延迟显示；发布流程应刷新 jsDelivr 缓存并检查结果。该机制改善大陆网络可用性，但 CDN 和 GitHub 都仍受实际网络条件影响。

备用游戏 API 密钥只发送给 RoyaleAPI 代理。未填写或代理查询失败时，对战查询使用 ClashKing 公开接口；公开记录可能有采集延迟。网络请求始终验证 HTTPS，不关闭 TLS 校验。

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
