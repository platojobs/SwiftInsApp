# 上架准备（App Store）

本目录存放无需 Apple Developer 账号即可完成的上架材料。所有文案与判断均对应当前代码：`SwiftIns` 1.1.0 (2)、iOS 16.0、仅 iPhone 竖屏。

| 文档 | 内容 |
| --- | --- |
| [listing.md](listing.md) | 名称、副标题、描述、关键词、推广文本、分类与审核备注 |
| [screenshots.md](screenshots.md) | 截图规格、10 张截图顺序与文案、模拟器采集步骤 |
| [release-notes.md](release-notes.md) | 1.1.0 与 1.0.0 的更新日志 |
| [privacy-policy.md](privacy-policy.md) | 隐私政策全文（已发布到 GitHub Pages） |
| [compliance.md](compliance.md) | 隐私营养标签、权限、Required Reason API、Export Compliance 判断 |
| [release-checklist.md](release-checklist.md) | 版本约定、发布前检查项、需账号/证书的待办清单 |

## 当前状态

- 已完成：商店文案、截图文案与 1.1.0 截图、更新日志、隐私政策、隐私问卷答案、出口合规判断、版本号核对、隐私清单、发布清单。
- 隐私政策公开地址：https://platojobs.github.io/SwiftInsApp/app-store/privacy-policy.html （GitHub Pages，main 分支 `docs/` 目录，已验证可访问）
- 待账号：App Store Connect 建记录、证书与描述文件、归档上传、TestFlight、提交审核。
- 需要人工确认：图片内容版权与审核 4.2 风险（见清单第 6 节）。

## 相关代码位置

- 版本号与 Info.plist 属性：[project.yml](../../project.yml)
- 隐私清单：[PrivacyInfo.xcprivacy](../../SwiftInsApp/Resources/PrivacyInfo.xcprivacy)
- 权限文案：`NSPhotoLibraryAddUsageDescription`（同上）
