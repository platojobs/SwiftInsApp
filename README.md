# SwiftInsApp

一个纯 Swift 的 iOS App 骨架：UIKit 纯代码界面、MVVM + Repository 分层、Combine 绑定、SPM 管理三方依赖，内置可运行的真实图片流示例。

[English](README.en.md)

## 功能

- **图库**：通过 Moya 请求 [picsum.photos](https://picsum.photos) 公开接口，双列网格展示；支持下拉刷新、滚动分页（每页 20 张）、Kingfisher 图片加载与缓存；加载更多失败时保留已有内容并提供底部重试，刷新失败时保留当前列表并提示；长按图片可快捷收藏、直接加入收藏夹、保存到相册、分享原图或复制来源链接；右上角可进入选择模式，全选或逐张勾选后批量保存到相册（进度可随时取消，失败项可一键重试）、批量分享或一次性加入收藏夹；右上角还能按横图 / 竖图 / 方图筛选比例，筛选结果不足一屏时自动继续翻页补齐，没有符合条件的图片时可直接清除筛选。
- **今日精选**：图库左上角进入今日精选，按当天日期确定性地挑出 6 张图片（同一天进入看到同一批），顶部展示当天日期，右上角「换一批」可换成另一批推荐且不会连续重复同一页，点按任意一张即可进入详情继续收藏、保存或分享。
- **网格显示**：图库、搜索、作者作品、收藏、历史与收藏夹详情统一支持两列 / 三列切换，选择写入本地偏好，重启后保持。
- **搜索**：进入搜索页后在后台拉取 Picsum 全量图片目录（约 1000 张），按作者名或 Picsum ID 检索；空闲态展示最近搜索与热门作者，最近搜索可长按删除单条或一键清空，点按作者进入其作品页，也可进入完整的作者目录：按作品数浏览全部作者、搜索作者名并进入作品网格；输入防抖 250ms，结果复用图库网格，并可按横图 / 竖图 / 方图筛选比例，也可按作者名、尺寸大小或图片编号排序，筛选条在待搜索态自动收起；可直接收藏，长按还可加入收藏夹、保存到相册、分享原图或复制来源链接；右上角还能进入选择模式，把筛选后的结果全选或逐张勾选后批量保存到相册（进度可取消、失败可重试）、批量分享或一次性加入收藏夹；作者作品页提供同样的网格与快捷操作，同样可以进入选择模式，把该作者的全部或部分作品批量保存到相册（进度可取消、失败可重试）、批量分享或一次性加入收藏夹。
- **收藏**：列表卡片右上角与详情页均可收藏 / 取消收藏，收藏页集中查看，点心形按钮或长按即可取消收藏，单张取消后也可在提示条上撤销；收藏页支持按作者名或 Picsum ID 搜索，并可切换「最近收藏 / 按作者名」排序；还能按收藏夹筛选，只查看某个收藏夹里的收藏（菜单里带各自数量，筛选生效时标题下方会提示当前范围），筛选后为空也会给出切回全部收藏的入口；选择模式下可全选批量删除或批量保存到相册（串行下载、底部进度条实时显示「正在保存 3/12」并支持随时取消，保存失败的图片可一键重试），也可把选中的多张图片一次性加入收藏夹，还可批量分享（全部下载完成后一次唤起系统分享面板），批量删除后可在提示条上撤销；数据写入本地 JSON 文件，重启后保留，无需登录与后端。
- **收藏夹**：在收藏页新建收藏夹，长按图片加入；图库、搜索与作者作品的网格长按同样可以加入收藏夹，也可在图片详情页点按右上角收藏夹按钮直接加入或就地新建，进入收藏夹后还能打开选择器，从收藏中多选图片直接补进当前收藏夹。收藏夹支持按名称搜索、重命名、删除与移除图片（左滑删除收藏夹、单张移出图片后都可撤销），长按收藏夹还能从夹内图片里挑一张做封面（默认自动取第一张，自定义封面被移出后自动退回第一张），进入详情后可按作者名或 Picsum ID 搜索、切换「最近加入 / 按作者名」排序，在「最近加入」下还能打开「调整顺序」，长按拖动图片按自己的喜好重新排列（顺序保存在本机），并可在选择模式下全选批量保存到相册（进度可随时取消，失败项可一键重试）、批量分享、批量移出收藏夹或一键移动到其他收藏夹（移出与移动后都可撤销）；内容同样持久化在本地，删除收藏夹不会取消收藏。
- **浏览历史**：自动记录打开过的图片详情与全屏查看器中翻页查看的图片，按最近查看排序并按自然日分组展示（今天 / 昨天 / 具体日期）；历史页可再次进入详情、按作者名或 Picsum ID 搜索、长按移除单条（移除后可在提示条上撤销），选择模式下可全选批量保存到相册（进度可随时取消，失败项可一键重试）、批量分享或批量删除，也可一键清空，批量删除与清空后都可在提示条上撤销，记录同样持久化在本地。
- **图片详情**：展示大图、作者、原始尺寸与 Picsum ID，可在 Safari 中打开原图，也可一键复制图片的来源链接，或直接加入收藏夹；在详情页左右滑动可切换同一列表中的图片，点按大图进入全屏查看，支持左右翻页（顶部展示页码，底部缩略图条列出同组图片、点按即可跳到任意一张并自动把当前张滚到中间）、横屏浏览（查看器内旋转到横屏即满屏看图，关闭后自动回到竖屏）、幻灯片自动播放（间隔可选 3 / 5 / 10 秒并记住选择，手动翻页、暂停、关闭或进入后台即停止）、双指 / 双击缩放与下滑关闭，单击画面可隐藏 / 恢复控件，底部操作栏可直接收藏、保存到相册或分享，长按画面也能就地收藏 / 取消收藏并给出触感与提示，右上角也可就地把当前图片加入收藏夹；在查看器内翻页后关闭，详情页会同步展示最后浏览的图片；详情页整体可上下滚动，底部还会列出该作者的其他作品，点按即可当场切换到那一张。
- **导出**：详情页与全屏查看器均可把原图保存到系统相册（首次使用请求「仅添加照片」权限，失败时引导去设置），也可通过系统分享面板分享；保存过程有加载态与结果反馈。
- **设为壁纸**：详情页可进入壁纸生成页，按「屏幕 / 方形 / 经典 / 原始」比例把原图居中裁切（不拉伸、长边最大 2400 像素），先看预览再一键保存到相册或分享。
- **状态处理**：加载中、空数据、请求失败（含重试）三种状态视图，空态还会给出下一步引导（收藏与历史为空时可直接跳到图库，收藏夹为空时跳到收藏页，图库为空时可原地重新加载）；图片加载失败时，卡片、详情与全屏查看器均会展示重试按钮；详情信息加载失败时同样可直接重试，且继续展示列表中的图片信息。
- **无障碍**：主要文字通过 `UIFontMetrics` 适配 Dynamic Type，并限制最大字号以避免撑破紧凑布局；全屏查看器的页码同时提供 VoiceOver 语义；UI 测试包含辅助功能大字号下的核心链路冒烟验证。
- **离线浏览**：在关于页一键把全部收藏的缩略图与预览图缓存到本机，过程中显示进度并可随时取消；也可以打开「自动缓存新收藏」，之后每次收藏都会立刻把该图缓存到本机（开关状态重启后保留，关闭时立即中止进行中的自动缓存）。缓存完成后即使断网，收藏页、图片详情与全屏查看器仍能正常看图，缓存计入关于页的图片缓存占用，可随时一键清理。
- **备份与恢复**：在关于页把收藏、收藏夹与浏览历史导出为一个 JSON 文件，可存到「文件」或直接发给他人；换机或重装后从这里选择文件恢复，恢复时可选择「合并到现有数据」或「覆盖现有数据」，完成后展示恢复到的收藏、收藏夹与历史数量；备份文件带格式版本号，空文件、损坏文件或版本过高的文件都会给出明确提示。
- **关于**：展示版本号、架构说明、依赖清单、图片缓存占用与清理、离线浏览缓存，以及仓库与隐私政策入口。
- **外观**：默认跟随系统深色模式，也可在关于页手动切换「跟随系统 / 浅色 / 深色」，选择立即生效并在重启后保留；统一主题色，并内置 App 图标。

## 技术栈

| 项目 | 说明 |
| --- | --- |
| 语言 | Swift 5 |
| UI | UIKit，纯代码，无 Storyboard |
| 架构 | MVVM + Repository |
| 数据绑定 | Combine |
| 并发 | async/await + Task |
| 依赖管理 | Swift Package Manager |
| 最低系统 | iOS 16.0 |

三方依赖（SPM）：

- [Kingfisher](https://github.com/onevcat/Kingfisher) 8.17.0 — 图片加载与内存 / 磁盘缓存
- [Moya](https://github.com/Moya/Moya) 15.0.3 — 网络请求抽象与插件（含请求日志）
- [SnapKit](https://github.com/SnapKit/SnapKit) 5.7.1 — 纯代码 Auto Layout

## 目录结构

```
SwiftInsApp/
├── App/                    # AppDelegate、SceneDelegate、MainTabBarController
├── Core/
│   ├── Base/               # BaseViewController
│   ├── Networking/         # PhotoAPI、NetworkClient、MoyaNetworkClient、NetworkError
│   ├── Storage/            # FavoritesStore（收藏的本地持久化）
│   ├── Theme/              # AppTheme、UIColor+Hex
│   └── UI/                 # CardView、StateOverlayView、PhotoGridLayout、PhotoGridDensity
├── Features/
│   ├── Photos/
│   │   ├── Model/          # Photo
│   │   ├── Service/        # PhotoService（列表 / 详情）、PhotoExportService（下载与相册保存）
│   │   ├── ViewModel/      # PhotoListViewModel、PhotoDetailViewModel
│   │   └── View/           # 列表、Cell、详情、全屏查看器
│   ├── DailyPicks/         # 今日精选（按当天日期确定性推荐、换一批）
│   ├── Favorites/          # 收藏页（搜索、排序、批量保存与收藏夹入口）
│   ├── Collections/        # 收藏夹列表与详情
│   ├── Search/             # 搜索页（ViewModel 负责目录索引与过滤）
│   ├── Authors/            # 作者目录（全部作者、按作品数排序、搜索作者）
│   ├── History/            # 浏览历史页（按日期分组、批量保存与删除）
│   └── About/              # AboutViewController
└── Resources/              # Assets.xcassets、Info.plist

SwiftInsAppUITests/         # XCUITest，覆盖搜索页真实链路
```

## 环境要求

- Xcode 16 及以上
- iOS 16.0 及以上
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)（仅在修改 `project.yml` 后重新生成工程时需要）

## 构建与运行

```bash
# 1. 生成工程（仓库中已提交 SwiftInsApp.xcodeproj，可直接跳过）
xcodegen generate

# 2. 打开工程
open SwiftInsApp.xcodeproj
```

命令行构建：

```bash
xcodebuild -project SwiftInsApp.xcodeproj \
  -scheme SwiftInsApp \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' \
  build
```

SPM 依赖会在首次构建时自动解析；`SwiftInsApp.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved` 已提交以固定版本。

运行单元测试（覆盖图库分页失败重试、刷新失败保留内容等 ViewModel 逻辑）：

```bash
xcodebuild test -project SwiftInsApp.xcodeproj \
  -scheme SwiftInsApp \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' \
  -only-testing:SwiftInsAppTests
```

运行 UI 测试（真实启动 App，覆盖搜索、收藏搜索与批量保存、收藏夹整理与批量管理、图库比例筛选、图库长按快捷操作、今日精选、浏览历史分组与批量管理、网格密度、保存到相册、壁纸生成、详情滑动、全屏查看、翻页、幻灯片、查看器横屏与查看器操作等链路；搜索相关用例通过 `-uitest-stub-service` 注入本地固定目录，不依赖真实网络，结果稳定可复现）：

```bash
xcodebuild test -project SwiftInsApp.xcodeproj \
  -scheme SwiftInsApp \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' \
  -only-testing:SwiftInsAppUITests
```

## 工程约定

- 新增文件放入 `SwiftInsApp/` 对应目录后，如工程未自动包含，执行 `xcodegen generate` 重新生成。
- 网络请求统一走 `NetworkClient` → `PhotoService`，ViewModel 只依赖 Service 协议，便于替换实现与测试。
- 界面颜色、圆角、间距统一收敛在 `AppTheme`。
- `Info.plist` 由 `project.yml` 生成，不手工编辑。

## 上架准备

无需 Apple Developer 账号即可完成的上架材料放在 [docs/app-store](docs/app-store/README.md)：商店文案、截图文案、隐私政策、隐私与导出合规判断、版本约定与发布检查清单；需要账号或证书的步骤单独列在清单中。

隐私政策已发布到 GitHub Pages，可直接访问：https://platojobs.github.io/SwiftInsApp/app-store/privacy-policy.html

## 数据来源

图片与元数据来自 [picsum.photos](https://picsum.photos) 公开 API，仅用于演示；应用不包含本地假数据。

## 许可证

[GPL-3.0](LICENSE)
