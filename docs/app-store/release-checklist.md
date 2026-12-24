# 发布检查清单

仓库内可完成的上架准备已在此列出；需要 Apple Developer 账号或证书的步骤集中在最后一节。

## 1. 版本与构建设置

| 项目 | 当前值 | 位置 |
| --- | --- | --- |
| Bundle ID | `com.platojobs.SwiftInsApp` | [project.yml](../../project.yml) |
| 版本号（`MARKETING_VERSION`） | `1.1.0` | [project.yml](../../project.yml) |
| 构建号（`CURRENT_PROJECT_VERSION`） | `2` | [project.yml](../../project.yml) |
| 最低系统 | iOS 16.0 | 同上 |
| 设备 | 仅 iPhone；除全屏查看器支持横屏外，其余页面为竖屏 | 同上 |
| 出口合规 | `ITSAppUsesNonExemptEncryption = false` | 同上 |

发版约定：

- 对外版本用 `MARKETING_VERSION`（语义化，如 `1.0.0` → `1.0.1` → `1.1.0`）。
- 每次上传 App Store Connect / TestFlight 都必须递增 `CURRENT_PROJECT_VERSION`，不允许重复。
- 修改 [project.yml](../../project.yml) 后执行 `xcodegen generate`，并提交生成的 `SwiftInsApp.xcodeproj` 与 `Info.plist`。
- 提交前确认「关于」页展示的版本号与商店版本一致（读取自 `CFBundleShortVersionString`）。

## 2. 代码与测试

- [ ] `xcodebuild build` 在 Release 配置下通过（无签名可用 `CODE_SIGNING_ALLOWED=NO` 验证编译）。
- [ ] 单元测试：`-only-testing:SwiftInsAppTests` 全绿。
- [ ] UI 测试：`-only-testing:SwiftInsAppUITests` 全绿；确认搜索用例使用 `-uitest-stub-service`，不依赖真实网络。
- [ ] 真机（或 Release 模拟器）手动走查：图库加载 / 刷新 / 分页、搜索、收藏、历史、详情、查看器翻页缩放、保存相册、分享、深色模式、大字号。
- [ ] 无调试入口、测试注入参数（`-uitest-stub-service`）在正常启动路径下不生效。
- [ ] 无硬编码密钥、Token、内网地址；日志不输出用户数据。

## 3. 商店素材

- [ ] 商品页文案按 [listing.md](listing.md) 填写（名称、副标题、描述、关键词、推广文本）。
- [ ] 6.9 英寸截图 10 张按 [screenshots.md](screenshots.md) 准备并合成文案。
- [ ] 6.5 英寸素材确认（可复用 6.9 英寸）。
- [ ] App 图标无透明通道、无圆角、1024 × 1024。
- [ ] 支持网址可访问；隐私政策 URL 已托管且内容与 [privacy-policy.md](privacy-policy.md) 一致。
  - 隐私政策已发布：https://platojobs.github.io/SwiftInsApp/app-store/privacy-policy.html （GitHub Pages，main 分支 `docs/` 目录，已验证可访问）
- [ ] 版权、分类、年龄分级（4+）填写完成。

## 4. 隐私与合规

- [ ] 隐私营养标签选择「不收集数据」，与 [compliance.md](compliance.md) 一致。
- [ ] 出口合规选择「不使用非豁免加密」。
- [ ] 隐私清单 [PrivacyInfo.xcprivacy](../../SwiftInsApp/Resources/PrivacyInfo.xcprivacy) 已打入 App 包（归档后检查 `.app/PrivacyInfo.xcprivacy`）。
- [ ] 相册权限文案准确，首次保存时才触发。
- [ ] 内容版权风险已确认（见第 6 节）。

## 5. 提交流程（需要账号）

- [ ] 加入 Apple Developer Program 并完成协议、税务与收款信息。
- [ ] 在 Certificates, Identifiers & Profiles 注册 `com.platojobs.SwiftInsApp`。
- [ ] 创建 App Store 分发证书与描述文件（或启用 Xcode 自动签名）。
- [ ] 在 App Store Connect 新建 App 记录（名称、SKU、主语言 zh-Hans）。
- [ ] 使用 Xcode `Product > Archive` 归档并上传，或 `xcodebuild archive` + `xcodebuild -exportArchive`。
- [ ] 等待构建处理完成，填写加密合规与隐私问卷。
- [ ] 上传截图与文案，填写审核备注。
- [ ] 通过 TestFlight 内测，确认线上安装包行为正常。
- [ ] 提交审核，处理可能的 5.2（内容权利）或 4.2（最小功能）反馈。

## 6. 上架前必须确认的风险

1. **内容版权**：图片来自 Lorem Picsum（Unsplash 图源）。需确认在 App Store 分发场景中的授权与署名要求；若无法确认，替换为自有或明确 CC0 授权的图片源。
2. **最小功能（4.2）**：纯展示公开接口的 App 可能被判定功能单薄。当前已有收藏、历史、搜索、导出等本地能力，但审核仍可能要求更强的差异化；必要时在审核备注中说明完整功能链路。
3. **接口稳定性**：`picsum.photos` 为公开演示服务，无 SLA。若审核期间不可用，图库会显示失败态；建议准备备用图源或本地兜底数据用于审核演示。

## 7. 状态小结

- 仓库内可完成的准备（文案、截图文案、隐私政策、合规判断、版本号、隐私清单、本清单）已完成。
- 剩余步骤全部依赖 Apple Developer 账号、证书或 App Store Connect 权限，见第 5 节。
