# 隐私与合规判断

本文记录提交 App Store 时需要填写的隐私问卷答案、导出合规判断及其依据，便于复核。

## 1. 隐私营养标签（App Privacy）

| 问卷项 | 答案 | 依据 |
| --- | --- | --- |
| 是否收集数据 | 否（Data Not Collected） | 无账号、无服务端、无统计与广告 SDK；收藏 / 历史 / 搜索仅写本地 |
| 是否用于跟踪 | 否 | 未使用 ATT，无跨 App 或跨网站数据关联 |
| 跟踪域名 | 无 | — |
| 第三方广告 / 分析 | 无 | 依赖仅 Kingfisher、Moya、SnapKit |

> `picsum.photos` 请求属于获取内容所必需的网络通信，App 自身不记录请求内容与设备标识，因此不计入「收集」。若后续接入统计、崩溃上报或账号体系，必须重新填写本问卷。

## 2. 权限与用途说明

| 权限 | Info.plist Key | 文案 | 触发时机 |
| --- | --- | --- | --- |
| 仅添加照片 | `NSPhotoLibraryAddUsageDescription` | 保存图片到你的系统相册。 | 用户主动点击「保存到相册」 |
| 面容 ID | `NSFaceIDUsageDescription` | 使用面容 ID 解锁 SwiftIns，保护你的收藏与浏览记录。 | 用户在关于页开启隐私锁或解锁 App 时 |
| 通知 | 无（运行时申请） | 每天 9:00 提醒查看今日精选 | 用户在关于页开启「每日精选提醒」时 |

未申请相机、麦克风、定位、通讯录等权限。通知仅用于本机每日精选提醒，由用户在关于页主动开启，提醒内容由系统本地调度，不经过服务器。隐私锁使用系统 LocalAuthentication，可回退到设备密码，验证过程与数据均不出本机。

## 3. Required Reason API 与隐私清单

App 使用 `UserDefaults` 保存搜索历史，属于 Required Reason API，需在隐私清单中声明理由：

- API 类别：`NSPrivacyAccessedAPICategoryUserDefaults`
- 理由代码：`CA92.1`（仅访问本 App 自身写入的数据）
- 清单文件：[PrivacyInfo.xcprivacy](../../SwiftInsApp/Resources/PrivacyInfo.xcprivacy)
- 其他类别（文件时间戳、开机时间、磁盘空间、活跃键盘）未使用。

第三方 SDK 的隐私清单由各自 SPM 包提供，无需在 App 清单中重复声明。

## 4. Export Compliance（出口合规）判断

结论：**不使用非豁免加密，App Store Connect 中选择「否」**。

依据：

- 仅通过系统 `URLSession` 使用标准 HTTPS/TLS 访问公开图片接口，属于操作系统提供的标准通信能力；
- 未实现自定义或专有加密算法，未包含加密库，未提供 VPN、加密存储或端到端加密功能；
- 已在 [project.yml](../../project.yml) 的 Info.plist 属性中写入 `ITSAppUsesNonExemptEncryption = false`，上传时不再逐次询问。

若后续引入自研加密、加密文件存储或安全通信协议，需要重新评估并准备出口合规文档。

## 5. 内容与知识产权

- 图片与元数据来自 [Lorem Picsum](https://picsum.photos)，图片来源为 Unsplash。
- App 不声明图片版权；商店描述与技术文档中均标注来源。
- 提交前需确认该来源允许在 App Store 分发的 App 中展示；如无法确认，应替换为自有素材或明确 CC0 / 商用授权的图源，避免触发 App Review 5.2（知识产权）问题。

## 6. 账号与数据删除

本 App 无账号体系，不存在服务端账号数据。用户删除本地数据的方式：

- 收藏 / 浏览历史：长按单条移除，或清空列表；
- 搜索历史：搜索页清空；
- 全部数据：卸载 App。

因此 App Store Connect 中的「账号删除」链接要求不适用。

## 7. 待补材料

| 材料 | 状态 | 是否需账号 |
| --- | --- | --- |
| 隐私政策公开 URL | 已发布并验证：https://platojobs.github.io/SwiftInsApp/app-store/privacy-policy.html （GitHub Pages，main 分支 `docs/` 目录） | 否 |
| 支持网址 | 使用 GitHub Issues，可直接填写 | 否 |
| App 隐私问卷 | 答案已确认，待后台填写 | 是（App Store Connect） |
| 出口合规 | 已判断并写入构建配置 | 否 |
| 年龄分级问卷 | 4+，无敏感内容 | 是（后台填写） |
