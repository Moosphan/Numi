<p align="center">
  <img src="docs/assets/brand/brand-logo.png" alt="糯米记账 Numi · 手握松石青铅笔的糯米" width="200">
</p>

<h1 align="center">Numi</h1>

<p align="center">
  <strong>把每一笔数字，揉成日子的甜</strong>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/iOS-17%2B-blue?logo=apple" alt="iOS 17+">
  <img src="https://img.shields.io/badge/macOS-14%2B-blue?logo=apple" alt="macOS 14+">
  <img src="https://img.shields.io/badge/SwiftUI-✓-orange?logo=swift" alt="SwiftUI">
  <img src="https://img.shields.io/badge/License-CC%20BY--NC--SA%204.0-lightgrey" alt="License: CC BY-NC-SA 4.0">
</p>

---

## ✨ 核心特性

- **🚀 极速记账** - 5秒完成一笔记录，支持连续速记
- **🎙️ 语音记账** - Siri 或快捷指令录入单笔账目，确认后保存
- **🔒 默认本地存储** - 账本默认保存在设备本地，可选开启 iCloud 同步
- **📊 智能洞察** - 30秒理解消费趋势，月度概览一目了然
- **💰 预算管理** - 月预算、分类预算、周视图，动态日均预算
- **🔄 订阅/分期** - 自动提醒固定扣费，分期记录清晰管理
- **🌍 多币种** - 24 种常用货币，自动更新汇率
- **🎨 审美克制** - 轻、快、温和、清晰的视觉语言
- **🛡️ 隐私保护** - Face ID / 密码解锁，后台自动模糊

## 📱 功能概览

### 记账核心
- 支出、收入、转账三类记录
- 快速记账面板
- 分类与二级分类管理
- 账户/钱包管理
- **快捷记账** — 支持 Siri、文字输入、支付截图识别和快捷指令转交的支付消息

### 数据洞察
- 明细列表、搜索、筛选
- 月度概览与基础趋势
- 按日期分组，每日小计
- 支出分布与收入分布面板

### 预算系统
- 月预算与分类预算
- 周视图与日均预算
- 预算顺延机制

### 订阅与分期
- 循环记账自动提醒
- 分期记录管理
- 报销标记

### 多货币管理
- 24 种常用货币（CNY/USD/EUR/GBP/JPY/KRW/HKD 等）
- 自动更新汇率（基于 Frankfurter API）
- 手动刷新汇率
- 默认货币设置与货币搜索

### 数据管理
- 本地数据库存储
- CSV/JSON 导出
- 数据导入与恢复

### 安全与隐私
- 隐私锁 — 支持 Face ID / Touch ID / 数字密码
- 解锁方式选择 — 生物识别、密码、或两者兼有
- 后台自动模糊 — 切到后台自动模糊界面，带 fade 动画
- 2 分钟延迟锁定 — 短暂离开不会触发锁定

## 🏗️ 项目结构

```
Numi/
├── App/                    # 应用主入口
│   ├── NumiApp/           # SwiftUI App 生命周期
│   └── NumiUITests/       # UI 测试
├── NumiIntents/            # App Intents 扩展（Siri 语音记账）
├── Sources/               # 核心源码
│   ├── NumiCore/          # 核心业务逻辑与领域模型
│   │   └── AI/            # AI 解析层（Claude/千问/DeepSeek）
│   ├── NumiPersistence/   # 数据持久化层（SwiftData）
│   └── NumiAppUI/         # UI 组件库与设计系统
├── Tests/                 # 测试
│   ├── NumiCoreTests/     # 单元测试 + 集成测试
│   └── NumiPersistenceTests/ # 持久化测试 + E2E 测试
├── docs/                  # 文档
│   ├── assets/           # 品牌资源
│   └── tech/             # 技术方案文档
└── scripts/               # 工具脚本
```

## 🛠️ 技术栈

- **语言**: Swift 5.10+
- **框架**: SwiftUI
- **架构**: 模块化设计，关注点分离
- **最低支持**: iOS 17.0 / macOS 14.0
- **依赖管理**: Swift Package Manager
- **持久化**: SwiftData
- **AI 解析**: Claude / 通义千问 / DeepSeek（可选）
- **Siri 集成**: App Intents + AppShortcutsProvider

## 🚀 快速开始

### 环境要求

- Xcode 15.0+
- iOS 17.0+ 或 macOS 14.0+
- Swift 5.10+

### 安装与运行

1. **克隆仓库**
   ```bash
   git clone https://github.com/Moosphan/Numi.git
   cd Numi
   ```

2. **打开项目**
   ```bash
   open Numi.xcodeproj
   ```

3. **选择目标设备**
   - iOS: 选择 iPhone 或 iPad 模拟器
   - macOS: 选择 "My Mac"

4. **运行项目**
   - 按 `Cmd + R` 或点击运行按钮

### 使用 Swift Package Manager

```swift
// 在你的 Package.swift 中添加依赖
dependencies: [
    .package(url: "https://github.com/Moosphan/Numi.git", from: "1.0.0")
]
```

## 🧰 运行脚本

项目提供了一系列便捷脚本，位于 `scripts/` 目录：

### 验证项目 (`verify.sh`)

运行完整的项目验证，包括 Swift 测试、生成 Xcode 项目、UI 测试和文档检查：

```bash
./scripts/verify.sh
```

脚本会按阶段输出 Swift Package 测试、本地化目录检查、Xcode 工程生成与构建、关键 UI 测试、设计/文档引用检查。定位问题时可只重跑指定阶段：

```bash
NUMI_VERIFY_STAGES=swift-test,localization ./scripts/verify.sh
```

可选阶段：`swift-test`、`localization`、`xcode-project`、`xcode-build`、`ui-tests`、`references`。可通过 `SIMULATOR_NAME` 指定模拟器，并通过 `NUMI_DERIVED_DATA_PATH` 覆盖默认的 `build/verify-derived-data` 构建目录。

### 运行带种子数据的应用 (`run_seeded_app.sh`)

在模拟器中启动应用，并加载预设的种子数据：

```bash
# 默认使用 showcase 配置
./scripts/run_seeded_app.sh

# 指定配置文件
./scripts/run_seeded_app.sh demo

# 自定义模拟器
SIMULATOR_NAME="iPhone 15 Pro" ./scripts/run_seeded_app.sh
```

**环境变量：**
- `SIMULATOR_NAME` - 模拟器名称（默认：iPhone 15）
- `NUMI_DEV_STORE_ID` - 开发存储 ID
- `NUMI_SEED_RESET` - 是否重置数据（默认：1）

### 生成 Xcode 项目 (`generate_xcodeproj.rb`)

重新生成 `Numi.xcodeproj` 文件：

```bash
ruby scripts/generate_xcodeproj.rb
```

### 导出截图画廊 (`export_screenshot_gallery.sh`)

运行 UI 测试并导出截图：

```bash
# 导出到默认目录
./scripts/export_screenshot_gallery.sh

# 指定输出目录
./scripts/export_screenshot_gallery.sh ./my-screenshots
```

---

## 📖 使用指南

### 第一笔记录

1. 打开 App，无需注册
2. 点击右下角的 "+" 按钮
3. 选择分类（如餐饮、交通）
4. 输入金额
5. 可选：添加备注、选择账户
6. 点击保存，完成！

### 账本排序和归档

在「我的 → 数据管理 → 账本管理」点「排序」，用上下箭头调整首页的账本顺序。每次调整会立即保存。点非当前账本右侧的「… → 归档」，即可将它从首页收起。要归档正在使用的账本，请先切换到另一个账本。

归档会保留流水、余额和备份中的账本数据，仍占用账本名额。该账本的快捷记账和自动入账暂停，原有到期提醒继续发送。在「已归档」点「恢复」可重新启用账本，原有自动规则可能补记归档期间到期的订阅和周期收支。

### 多账本汇总

有两个及以上账本时，在「洞察 → 多账本汇总」查看所选期间的收支和结余。汇总沿用洞察页的日期与账户筛选，默认选中使用中的账本。点左侧圆圈选择账本，点名称查看明细。归档账本也能临时选入，无需恢复。选择只在本次查看时生效，不改变当前记账账本。

- 退款在到账时抵减支出。转账、已关联到转账的钱包收付款、报销和借还本金不计入收支。独立记录不会因同价、同一时间而自动抵消。
- 默认使用当前账本币种，可切换为其他账本币种或本期交易的原币。原币相同时沿用原金额，存在目标币种的记账折算额时保留该值，否则使用交易发生时已有的最近汇率。部分交易无法折算时，完整合计显示为「—」，可点进相关账本核对。
- 「当前账户余额合计」沿用账户的计入资产设置。每个共享账户只计算一次，按当前汇率折算，与所选账本和日期无关。

### 快捷记账

在「我的 → 功能扩展 → 快捷与自动记账」中查看设置步骤。首次设置前先在糯米中准备好账本、分类和账户。

**一句话记账**适合现金、补记和自己账户之间的转账。

1. 对 Siri 说「用 Numi 记账」，按提示说出一笔交易。也可以在系统「快捷指令」中把「询问输入」或「听写文本」的输出传给 Numi「快速记账」的「账单内容」。
2. 试试「午餐 28」「工资 8000」或「现金转到银行卡 100」。转账的两个账户名要和自己的账户匹配。
3. 核对账本、账户和金额，确认后保存。开启糯米隐私锁时请在应用内记账。

常用短句在本机解析，无需密钥。配置了 AI 服务时，无法本地解析的短句会在你同意后发送给服务商。「试着记一笔」只在本机预览，不会写入账本。

**商户与口语**也可在「一句话记账 → 试着记一笔」本机预览。输入「昨天用现金在瑞幸花了十八块五」「地铁 5.50 元用现金」或「午餐 28 元，微信」。同名账户、多个同类钱包或币种不一致时，请核对后再输入。一次只说一笔，中文口语金额支持一百元以内的整元和一位角数，其他金额建议用阿拉伯数字。

在「一句话记账」里开启「记住商户分类」，说「北门咖啡记为餐饮 18」并确认保存。下次只需说「北门咖啡 18」。各账本独立启用。商户库已有的支出分类和别名随时可用，学习只会新增本地识别、确认入账的商户规则。试填、取消、云端解析结果均不会学习。关闭学习不会删除已有规则。可在「商户与规则」修改分类、添加简称或删除规则，变更也适用于后续钱包账单导入。

**用模板记账**适合早餐、公交等高频账目。

1. 在记账页打开「记账模板」，点最近账单旁的图钉。在「快捷与自动记账 → 模板」点已置顶的条目，可改名和切换「固定金额」。关闭后每次运行会询问金额。
2. 在系统「快捷指令」中添加糯米的「用模板记账」，按账本名选择置顶模板。可从指令详情添加到主屏幕，或在支持机型的「设置 → 操作按钮」中绑定。系统可能缓存名称，请勿把金额和敏感信息写在模板名中。
3. 每次运行都需要确认。按模板原账本、分类、账户和备注记下一笔新账，转账会同时处理两个账户。原账单可单独删除。取消置顶、隐藏账户、币种变化或隐私锁开启都会阻止失效的快捷指令写账。
4. 一分钟内相同账本、收支类型、账户、分类、备注和金额的已有记录会拦截重复触发，作为模板来源的原账单除外。确有第二笔时请在糯米中单独记账。

**轻敲识屏**适合停留在微信、支付宝付款详情页时快速记一笔支出。

1. 在「快捷指令」中新建指令。先添加系统「截屏」，再添加 Numi「识屏记账」。将截屏结果直接传给后者，无需存入相册。
2. 在 iPhone「设置 → 辅助功能 → 触控 → 轻点背面 → 轻点两下」中选择该指令。支持操作按钮的机型也可用它运行指令。
3. 在显示单笔实付金额的详情页触发。糯米在本机识别，按当前账本设置处理。原有的「从图片识别记账草稿」仍会打开应用核对，需要使用以下模式时请替换快捷指令的第二步。

| 识屏保存方式 | 触发后发生什么 |
| --- | --- |
| 每次确认（默认） | 对信息完整的付款请求确认，取消不会写账。 |
| 仅存草稿 | 打开「记账记录」核对和保存，草稿不计入余额。 |
| 智能保存 | 单独授权后，近期、信息明确、账户和分类匹配且查重通过的人民币支出可直接入账。 |

开启应用隐私锁后后台识屏暂停。退款与金额冲突只保留待处理提示，请回原账单登记退款或重新截屏。相似付款可以核对后另记，原图重复提交不会再次扣减余额。应用内的「记账记录」可查看待核对项，修改或撤销已入账的支出。只在本机保留最近 30 天的记录，清理记录不会删除已保存的账单。

**通知与短信**适合能收到银行消费短信或付款通知的用户。糯米无法读取短信箱和通知中心。此功能只处理快捷指令传来的部分中文模板，实际投递和锁屏行为仍待真机验证。

1. 在「快捷与自动记账 → 通知与短信」中选择来源。每个账本、每个来源默认关闭。先用「填入示例」或已脱敏的文字试填，再选「仅诊断」检查真实转交次数。两种操作都不会写账。
2. 在系统「快捷指令 → 自动化」中选择「信息」，指定银行发件人和“消费”等关键词。iOS 27 及以上也可尝试通知自动化，限定一个支付应用和付款关键词。没有相应触发条件或通知内容时，可用轻敲识屏。
3. 添加糯米「转交支付消息」，选择与触发条件一致的来源，把短信正文或通知标题与正文传给「消息正文」，可传入接收时间。不要自行拼造支付来源。糯米无法验证发送方。
4. 对照账单确认覆盖情况后，可选「仅存草稿」逐笔核对，或单独授权「智能保存」。银行卡账户名末尾可加空格和卡尾号，如“工资卡 1234”。模糊、疑似重复或无法匹配账户的付款留待核对。应用隐私锁开启时暂停转交处理。
5. 停用时将该来源设为「关闭」，并在系统中关闭对应自动化。诊断计数可单独清空。历史记录与截图共用「记账记录」。

### 查看趋势

1. 底部 Tab 切换到"洞悉"
2. 查看本月收支概览
3. 支出分布与收入分布一目了然
4. 左右切换月份查看历史

### 设置预算

1. 进入"计划"
2. 设置月度/周度预算
3. 实时查看剩余额度与日均建议

### 多货币管理

1. 进入"我的" → "多货币管理"
2. 选择默认货币
3. 开启自动更新汇率（每天首次打开时更新）
4. 搜索查看各货币汇率

### 数据导出、导入与恢复

1. 进入"我的" → "数据管理"，可导出完整 JSON 快照或仅交易记录的 CSV。
2. JSON 导入会替换当前完整快照；开始前 App 会创建“导入前恢复点”。
3. CSV 导入可映射字段、预览有效记录和错误行，确认后追加交易记录。
4. 进入"我的" → "本地备份"可创建密码加密的完整备份；恢复会替换当前数据，请先保留一份新的备份。

格式字段、恢复范围和多账本注意事项见[数据管理与隐私说明](docs/data-management.md)。

## 🎨 设计原则

Numi 的设计遵循以下原则：

- **轻** - 大面积留白，轻卡片，少边框
- **快** - 高频路径极短，低频能力渐进展开
- **温和** - 柔和色块，Emoji 图标，降低冰冷感
- **清晰** - 金额粗体，分类中粗，备注弱化

## 🔒 隐私与安全

- **默认本地存储** - 账本默认存储在设备 App 沙盒的 SwiftData 数据库中
- **可选 iCloud 同步** - 用户开启后使用当前 Apple ID 的私有 CloudKit 容器；独立加密备份仍是推荐的恢复方式
- **隐私锁** - 支持 Face ID / Touch ID / 数字密码解锁
- **后台模糊** - 进入后台自动模糊界面，2 分钟后才触发锁定
- **数据导出** - 支持 JSON、CSV 与密码加密的完整备份；格式与恢复行为见[数据管理与隐私说明](docs/data-management.md)
- **AI 服务按需调用** - 仅在用户配置并使用对应 AI 服务时发起请求

## 🧪 测试

项目包含覆盖核心规则、持久化、导入导出和本地化的测试套件。以当前环境运行结果为准：未配置外部 AI API Key 时，相关集成测试会自动跳过。

### 核心测试范围
- `ParsedTransactionTests` — AI 解析结果模型
- `LLMMapperTests` — JSON 提取与日期解析
- `LLMErrorTests` — 错误类型处理
- `ClaudeTransactionParserTests` — Claude 解析器（Mock）
- `QwenTransactionParserTests` — 千问解析器（Mock）
- `DeepSeekTransactionParserTests` — DeepSeek 解析器（Mock）
- `TransactionServiceTests` — 持久化服务

### 外部 AI 集成测试（需配置 API Key）
- 真实 API 调用验证（DeepSeek/Claude/千问）
- E2E 测试：AI 解析 → 分类匹配 → SwiftData 持久化 → 余额更新

### E2E UI 测试
- URL Scheme 触发真实记账 → 验证首页出现记录

```bash
# 运行所有测试
swift test

# 运行项目验证脚本（包含 Swift 测试、资源与工程检查）
./scripts/verify.sh

# 运行集成测试（需配置 Key）
DEEPSEEK_API_KEY=sk-xxx swift test --filter IntegrationTests

# 运行 E2E UI 测试
xcodebuild test -scheme Numi -only-testing:NumiUITests/AIBillRecordingE2ETests
```

## 📚 技术文档

- [Siri 语音记账技术方案](docs/tech/siri-voice-bill-recording.md) — 架构设计、模块详解、自动化测试方案
- [数据管理与隐私说明](docs/data-management.md) — 本地存储、JSON/CSV、加密备份、恢复点与 iCloud 边界
- [TestFlight 发布检查清单](docs/release/testflight-checklist.md) — archive、隐私披露、TestFlight 测试和发布风险

## 🤝 贡献指南

我们欢迎所有形式的贡献！

### 如何贡献

1. Fork 本仓库
2. 创建你的特性分支 (`git checkout -b feature/AmazingFeature`)
3. 提交你的更改 (`git commit -m 'Add some AmazingFeature'`)
4. 推送到分支 (`git push origin feature/AmazingFeature`)
5. 打开一个 Pull Request

### 开发规范

- 遵循 Swift API Design Guidelines
- 编写清晰的提交信息
- 添加必要的测试
- 更新相关文档

## 📄 许可证

本项目采用 [知识共享署名-非商业性使用-相同方式共享 4.0 国际许可证 (CC BY-NC-SA 4.0)](LICENSE)。

**您可以：**
- ✅ 共享 — 在任何媒介以任何形式复制、发行本作品
- ✅ 演绎 — 修改、转换或以本作品为基础进行创作

**惟须遵守下列条件：**
- 📝 署名 — 您必须给出适当的署名
- 🚫 非商业性使用 — 您不得将本作品用于商业目的
- 🔄 相同方式共享 — 如果您修改、转换或以本作品为基础进行创作，您必须基于与原先许可协议相同的许可协议分发您贡献的作品

详细信息请查看 [LICENSE](LICENSE) 文件或访问 [Creative Commons 官网](https://creativecommons.org/licenses/by-nc-sa/4.0/)。

## 🙏 致谢

- 感谢 [Cookie 记账](https://apps.apple.com/app/cookie-记账/id1549963920) 提供的灵感参考
- 感谢 [Frankfurter API](https://frankfurter.dev) 提供免费汇率数据
- 感谢所有贡献者的努力
- 感谢 SwiftUI 社区的支持

## 📞 联系我们

- 项目主页: [GitHub](https://github.com/Moosphan/Numi)
- 问题反馈: [Issues](https://github.com/Moosphan/Numi/issues)
- 功能建议: [Discussions](https://github.com/Moosphan/Numi/discussions)

---

<p align="center">
  用 ❤️ 和 Swift 构建<br>
  <sub>Numi - 记录生活，管理财务，守护隐私</sub>
</p>
