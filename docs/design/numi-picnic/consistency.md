# 野餐日组件与页面一致性

2026-12-15 · [任务 #38](https://github.com/Moosphan/Numi/issues/38) · 接续[账单详情与编辑](record-detail.md)

[深色数据管理](polish/consistent-settings.png) · [筛选分类](polish/consistent-filter.png) · [放弃修改](polish/consistent-discard.png) · [会员示例](polish/consistent-membership.png)

## 组件选择

| 场景 | 共用实现 | 交互约定 |
| --- | --- | --- |
| 图标与分类 | `NumiSymbol`、`CategoryIconView`、`Label(category:)` | “学习”和“账本”都使用 `book`，按上下文选择不同插画。系统菜单直接接收定好尺寸的图像。保留用户自选素材。 |
| 列表和状态 | `numiIconTile`、`numiBadge`、`NumiInsetDivider` | 图标底板和状态标签使用主题色及纸张描边。预算超支、分期逾期等状态保留文字提示。 |
| 单选与切换 | `numiChoice`、`NumiTabs` | 选中项使用主题底色和加深的轮廓。横向滚动分类保持外框固定。 |
| 操作和反馈 | `NumiActionStyle`、`NumiToastOverlay` | 主次按钮适应宽度。连续提示以最新消息重新计时，隐私遮罩期间隐藏根页面提示。按系统设置减弱动效。 |
| 需要确认的操作 | `numiPrompt`、`numiSheet` | 内容决定弹窗高度。辅助大字使用大面板并允许滚动。先关闭面板，再执行确认操作，避免下一层跳转与关闭冲突。 |

系统分享、原生菜单和日期选择器保留系统交互。滚动手柄和分页指示器保留胶囊形。卡片、表单、分段控件及状态标签使用直边圆角矩形。

## 回归检查

`scripts/verify.sh` 默认执行 `picnic-style`。可单独运行以下命令。

```bash
NUMI_VERIFY_STAGES=picnic-style bash scripts/verify.sh
python3 -m pytest -q scripts/tests
swift test
```

静态检查扫描主应用及 NumiAppUI 的生产 Swift 文件，跳过资源示例和预览目录。它检查常见字面量调用，包括系统弹窗、字体、颜色、渐变、控件外框、未映射图标及直接动画。动态传值、运行时布局和系统组件外观仍需通过资源测试与模拟器复核。

## 验收记录

- Swift 测试共 503 项，488 项通过。缺少外部 AI 服务密钥，跳过 15 项。脚本测试 34 项通过。
- 风格检查覆盖 94 个 Swift 文件。改动的 31 个生产 Swift 文件通过中文硬编码检查。四语言目录检查通过，保留 625 条既有的跨目录重复键警告。
- Xcode 15.4 下 Debug 和 Release 模拟器构建通过。在 iOS 17.5 的 iPhone SE 第三代与 iPhone 15 模拟器分批通过 19 个不同的界面用例。覆盖四语言导航、主题切换、[手绘图标库](polish/consistent-icons.png)、筛选、详情与编辑、撤销、订阅、会员示例、密码面板及隐私遮罩。深色设置用例曾在连续返回时点到上一级仍在退出的按钮，改为等待数据管理页面出现并定位“我的”，单独复测通过。
- 四主题 × 明暗两种模式 × 明细、洞悉、计划、我的、分类和记账编辑，共 48 张截图。检查了截图完整性，人工抽查主要页面并复核二级页。未做全量像素对比、真机生物识别、真实购买和云同步验证。
