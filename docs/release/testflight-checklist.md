# Numi TestFlight 发布检查清单

本清单将仓库内可重复验证的事项与必须在 Apple Developer / App Store Connect 中人工完成的事项分开。只有两部分都完成，才可把构建提交给 TestFlight 测试者。

## 当前仓库基线

- [x] 主 App bundle identifier：`com.local.Numi`。
- [x] 当前版本：`1.0 (1)`；最低系统版本：iOS 17.0。
- [x] 2026-09-08：无签名 Release iPhoneOS 构建通过，产物包含 App 可执行文件、`PrivacyInfo.xcprivacy` 与 `Metadata.appintents`。
- [ ] 2026-09-08：签名 Release archive 尚不可生成；当前项目未配置 Apple Developer 开发团队，且仍使用测试标识符 `com.local.Numi`。配置生产团队、标识符与容器后重新归档。
- [x] App Icon 资源包含 iPhone、iPad 及 1024×1024 App Store marketing 槽位。
- [x] 主 App 已配置 App Group `group.com.numi.shared` 与私有 CloudKit 容器 `iCloud.com.local.Numi`。
- [x] `App/NumiApp/PrivacyInfo.xcprivacy` 已随主 App 资源构建，声明 `UserDefaults` 的 required-reason API：`CA92.1`。
- [x] 数据导出、导入、恢复和 iCloud 边界已记录在[数据管理与隐私说明](../data-management.md)。

## NM-05 会员与小组件验收

- [ ] 将已审阅的用户协议和隐私政策分别部署到独立的 HTTPS 地址，填写主应用 Info.plist 的 \`NumiTermsURL\` 和 \`NumiPrivacyURL\`。在未登录的设备上检查两个链接的正文及跳转。
- [ ] 关联 App Store Connect 月付、年付和买断商品。关闭测试会员覆盖，确保不使用本地 StoreKit 配置，在沙盒验证价格、购买取消、待批准、续期、恢复、退款、到期后访问历史数据。
- [ ] 为 \`com.local.Numi.Quick\` 配置签名，确保扩展和主应用共用同一 App Group。确认锁屏和桌面三种尺寸的点击行为。检查关闭金额、切换账本及跨日刷新。
- [ ] 首次从旧版升级前留存独立备份。验证旧计划在多账本下出现归属确认，确认后手动和自动入账都不跨账本。用真实微信和支付宝 CSV 复核重叠订单及退转款。
- [ ] 在两台设备间用 JSON 和加密备份迁移快记模板、商户规则与储蓄目标。核对旧版文件保留本机设置、空集合清空、取消和撤回、已删流水不再出现，确认小组件金额开关与隐私锁不随备份迁移。

## NM-07 小组件、账单导入与自动备份

- [ ] 在真机添加三种桌面组件，检查深浅色、跨日、变更账本、隐藏金额和隐私锁。新增、退款和删除后对照今日净支出、可用预算、七日趋势及下次扣款。确认图库只显示示例。
- [ ] 用脱敏的微信、支付宝原始 XLSX 和同一时间范围的 CSV 交叉导入。核对长订单号、退转款、重复行、商户规则及导入前恢复点。
- [ ] 实测自动加密备份在前台到期后创建，锁定、迁移及 Pro 失效期间暂停。确认关闭后保留本机文件、清除钥匙串凭据，导出的副本可在另一设备用原密码恢复。

## NM-08 桌面到流水核对

- [ ] 真机从小、中、大组件分别点按今日支出、本月支出、七日图表、主要分类、预算与扣款，核对筛选日期和金额，确认快记、模板可用。切换账本、开启隐私锁和隐藏金额后复测。
- [ ] 使用实际外币账单、退款和报销验证搜索汇总。检查跨月、切换语言、缺历史汇率、重新编辑、清除条件和大字号。

## 每次候选构建前

- [ ] 提升 `MARKETING_VERSION` 和 `CURRENT_PROJECT_VERSION`，并记录发布说明。
- [ ] 将 `com.local.Numi`、`group.com.numi.shared` 和 `iCloud.com.local.Numi` 替换/确认为已在 Apple Developer 账户注册的生产标识符与容器。
- [ ] 在 Xcode 的 Signing & Capabilities 中确认开发团队、Distribution 证书、App Group 和 CloudKit 容器均为目标发布环境。
- [ ] 执行 `swift test`；未设置外部 AI API Key 时，记录对应集成测试跳过是预期行为。
- [ ] 执行 `./scripts/verify.sh`，并保存失败项或通过日志。
- [ ] 用 Release 配置 Archive；确认 archive 中包含 `PrivacyInfo.xcprivacy`，且无签名、资源或 Info.plist 错误。
- [ ] 在真机上执行首次启动、支出/收入/转账、编辑删除、隐私锁、订阅提醒、分期还款、JSON/CSV 导入导出、加密备份恢复和语言切换回归。

## P1 真机验收矩阵

以下项目不能用 Simulator 或 SwiftPM 测试替代。完成后在对应 GitHub issue 中记录设备、系统版本、网络状态、验证结果与任何失败日志；尚未实测的项目保持开放并注明缺少的证据。

### 备份提醒（P1-11，单台真机）

- [ ] 使用 Pro 测试权益，在尚未创建加密备份的设备上启用提醒并允许通知；确认首次通知在下一整分钟送达。
- [ ] 拒绝通知权限后再次尝试启用；确认开关不保持启用状态，并显示可理解的权限提示。
- [ ] 创建一次加密备份后确认不会立即重复提醒，下一次提醒按选定的 7/14/30 天周期重排。
- [ ] 关闭提醒后确认待处理通知已取消；修改周期时确认只保留新的计划。

### Siri 与快捷指令（P1-05，单台真机）

- [ ] 清空测试设备上的 AI 配置，用“午餐 28”“工资 8000”“现金转到银行卡 100”分别核对支出、收入和转账。取消时无写入，确认时只新增一笔，主应用余额与明细一致。
- [ ] 配置测试密钥后，用本机未识别的单笔描述核对服务商名称。拒绝发送时没有外部请求，允许后取消保存时没有新增记录。
- [ ] 锁屏时检查设备认证，开启应用隐私锁后不能通过快捷指令写入。隐藏金额后检查确认对话、成功提示和试填预览。
- [ ] 切换当前账本后再运行快捷指令；确认记录写入新账本而非按名称排序的首个账本。
- [ ] 覆盖无密钥时无法识别的输入、权限拒绝、无可用分类和账户币种不匹配；每种失败均不写入数据且给出可操作提示。
- [ ] 在 `zh-Hans`、`zh-Hant`、`en`、`ja` 下检查快捷指令参数、结果对话和错误提示。

### 多币种（P1-03，单台真机）

- [ ] 在 Pro 测试权益下建立外币账户并录入外币收支；确认账户选择、账户余额、首页/洞悉汇总和预算不会混入不同币种的原始金额。
- [ ] 在离线状态下使用手动汇率，确认汇率来源和缺失汇率披露明确；恢复网络后不覆盖已固化的历史折算金额。
- [ ] 导出并重新导入 JSON、CSV 与加密备份，确认币种、账户、固定折算金额及汇率历史的保留或明确提示符合数据管理说明。

### iCloud 同步（P1-04，两台真机、同一 Apple ID）

- [ ] 在设备 A 启用同步并重新打开 App 后，再在设备 B 启用；确认两端均打开同一 CloudKit 存储且没有快捷指令写入本地孤立副本。
- [ ] 分别验证新增、编辑和删除交易、账户与分类的双向传播；记录传播延迟与任何冲突结果。
- [ ] 让一台设备离线后创建和编辑数据，再恢复网络；确认数据恢复、删除传播和冲突提示符合预期。
- [ ] 验证未登录 iCloud、账号不可用、容量不足或网络失败时不显示伪造的“同步成功”。

## App Store Connect 与 TestFlight

- [ ] 创建/核对 App Store Connect App 记录，填写名称、副标题、类别、年龄分级、支持 URL 与联系邮箱。
- [ ] 提供公开可访问的隐私政策 URL；iOS App 在 App Store Connect 中必须提供此 URL。
- [ ] 根据最终运行时行为填写 App Privacy 标签：本地账本、可选 CloudKit 同步，以及用户配置后可能发送到 Claude、通义千问或 DeepSeek 的 AI 请求均需由发布负责人结合服务商条款复核。
- [ ] 如适用，填写数据导出合规、加密出口合规、内容权利及第三方服务声明。
- [ ] 上传 archive，等待 Apple 处理完成后在 TestFlight 中填写 beta 描述、测试重点、反馈邮箱和测试说明。
- [ ] 配置内部测试组；外部测试前补齐 Beta App Review 所需的测试账户、演示步骤和联系信息。
- [ ] 上传真实设备截图，覆盖浅色/深色、大字体、中文简体、中文繁体、英语和日语的关键路径。
- [ ] 通过 TestFlight 安装后再次验证升级安装、离线启动、备份恢复与通知授权。

## 发布决定前必须复核的风险

- [ ] iCloud 已列入 Pro。发布前验证跨设备冲突、删除传播和离线恢复。
- [ ] 检查签名 Release 归档的 App Intents 元数据。在真机上说「用 Numi 记账」，再按提示描述交易并核对账本。
- [ ] AI 功能依赖用户自备 API Key 和第三方服务；发布前复核产品内说明、隐私标签与服务商数据保留条款是否一致。
- [ ] 加密备份密码不可找回；确认支持渠道和产品说明不会暗示可以重置或恢复密码。

## 参考资料

- [Apple：App Privacy details](https://developer.apple.com/app-store/app-privacy-details/)
- [Apple：Adding a privacy manifest](https://developer.apple.com/documentation/bundleresources/adding-a-privacy-manifest-to-your-app-or-third-party-sdk)
- [Apple：TestFlight 与提交](https://developer.apple.com/app-store/submitting/)
