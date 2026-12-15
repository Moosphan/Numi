# 糯米野餐日 · 记账体验与发布验收

2026-12-15 · [总任务 #28](https://github.com/Moosphan/Numi/issues/28) · 基于 main 的 `9f8b43ad`，本地分支 `codex/picnic-polish`。

[我的 · 深色](polish/palette-default-dark-settings.png) · [设置搜索](polish/profile-search.png) · [洞悉](polish/palette-default-light-insights.png) · [计划](polish/palette-default-light-plans.png) · [小屏长备注和大金额](polish/large-amount-note.png) · [最大辅助字号](polish/large-text-period.png)

## 功能与操作

| 任务 | 验收重点 |
| --- | --- |
| [#29 统计与隐私](https://github.com/Moosphan/Numi/issues/29) | 个人统计和搜索按当前账本计算。外币优先用记账时保存的折算值，再查当时的汇率。无法可靠换算时隐藏受影响的金额及排名，保留笔数和天数。日均支出按有记录的本地自然日计算，收入和转账也计入天数。隐藏金额覆盖明细、搜索、模板、计划、报表和个人统计。 |
| [#30 明细与录入](https://github.com/Moosphan/Numi/issues/30) | 长按账单可复制、再记或预选批量编辑。长按加号复用最近一笔有效支出，重新填金额。分类菜单可切换顺序、置顶和隐藏 AI。模板通过原账单 ID 置顶，修改原账单会同步改变模板，删除原账单或隐藏对应账户、分类后不能复用。保存后可在 5 秒内撤销。连续补记沿用上笔日期。 |
| [#31 控件与主题](https://github.com/Moosphan/Numi/issues/31) | 统一手绘控件、按压与切页反馈。检查减弱动态效果、深浅切换和圆体回退。两种字重各覆盖 7,878 个字形。小屏大金额会让出插画空间，辅助字号下改为纵排。 |
| [#32 洞悉与预算](https://github.com/Moosphan/Numi/issues/32) | 切换收入与支出，拖动趋势读数，点日期进入明细。月历按支出分级。常规本期截至今天，Pro 可对比上期和分类占比。周预算和明细以周一开周。可用天数含今天，月末结余按截至今天的日均支出估算，达到 85% 提醒。七天扣费预览沿用 Pro 权限，异币种单列提示，合计溢出显示破折号。 |
| [#33 糯米与个人资料](https://github.com/Moosphan/Numi/issues/33) | 在「我的」点昵称修改昵称和插画头像，仅保存在本机。启用隐私遮挡后，离开应用会关闭编辑器并丢弃未保存的草稿。徽章显示已达成的里程碑，统计行显示实际连续天数，今天尚未记账时可延续到昨天。放大镜搜索六个分组及可用二级入口。会员页使用示例数据，预览不会改变权益。测试 Pro 开关仅在 Debug 出现。 |
| [#34 性能与验收](https://github.com/Moosphan/Numi/issues/34) | 首页及搜索按本次请求构建分类、账户索引，按本地日期分组。快捷记账只构造最终草稿。两次独立截图采集经过相同设备和主题矩阵比对。真机项仍开放。 |

## 本轮验证

使用 Xcode 15.4、iOS 17.5 模拟器，机型为 iPhone 15 和 iPhone SE（第三代）。

- Swift 测试 488 项，473 项通过，15 项因外部 AI 密钥未配置而跳过。主 UI 类 NumiUITests 共 92 个方法，开发过程中分批通过，修复后重跑受影响的路径。Debug、Release 模拟器构建通过。
- 5 万笔内存记录、250 个日期分组的单次 Debug 测量中，首页汇总和分组约 252 ms，搜索行生成约 142 ms，快捷记账约 135 ms。独立月汇总样本约 34 ms。这些结果受机器负载影响，未计入 SwiftData 读取、逐字搜索和实际渲染。
- 四主题 × 两种明暗 × 六个画面，含明细、洞悉、计划、我的、分类选择、记账编辑。初次对比捕获了切页过程，已改为等待转场完成。随后两轮独立采集各 48 张，超阈值 0 张。用深色设置图替换浅色图的对照实验正确检出 1 张。截图对比只判断视觉差异，不能验证业务计算。
- 四语言目录检查通过，保留 625 条跨目录重复键警告。44 个变更的生产 Swift 文件通过中文硬编码检查。全仓检查仍会标出未改动的 ImportExport.swift 中 16 个中文 CSV 表头和交易类型输入别名，保留这些别名以兼容旧数据。

## 复现

在项目根目录运行。将 UDID 设为现有测试模拟器的设备 ID。截图结果目录需使用新路径。

```bash
swift test
python3 scripts/check_localization.py --allow-duplicates
git diff --name-only --diff-filter=AM 9f8b43ad..HEAD -- App/NumiApp Sources | grep '\.swift$' | xargs python3 scripts/check_hardcoded_chinese.py

xcodebuild -project Numi.xcodeproj -scheme Numi -configuration Debug \
  -destination "platform=iOS Simulator,id=$UDID" build
xcodebuild -project Numi.xcodeproj -scheme Numi -configuration Release \
  -destination 'generic/platform=iOS Simulator' build
xcodebuild -project Numi.xcodeproj -scheme Numi -destination "platform=iOS Simulator,id=$UDID" \
  -parallel-testing-enabled NO -only-testing:NumiUITests/NumiUITests test

mkdir -p build/visual
for run in baseline current
do
  xcodebuild -project Numi.xcodeproj -scheme Numi -destination "platform=iOS Simulator,id=$UDID" \
    -parallel-testing-enabled NO -only-testing:NumiUITests/NumiUITests/testPicnicPaletteGallery \
    -resultBundlePath "build/visual/$run.xcresult" test || exit 1
  python3 scripts/check_picnic_gallery.py "build/visual/$run.xcresult" "build/visual/$run" || exit 1
done
swiftc -O scripts/compare_picnic_gallery.swift -o build/visual/compare
build/visual/compare build/visual/baseline build/visual/current
```

后续版本请用相同的机型、系统、字号、语言、时段与种子数据，保留经人工确认的 baseline，只重新生成 current。比对忽略顶部 6% 的状态栏区域。任一 RGB 通道偏差大于 18 计作变化像素，变化占比超过 0.5%、图片缺失或尺寸不同都需要复查。跨日、计划日期与时段插画也可能造成差异。

## 真机与外部服务待验

[关联 #7](https://github.com/Moosphan/Numi/issues/7) · [#19](https://github.com/Moosphan/Numi/issues/19) · [#27](https://github.com/Moosphan/Numi/issues/27)

- [ ] 真机检查 Face ID 成功、取消与密码回退。打开嵌套弹窗和原生分享面板后切后台，检查应用切换器快照。超过两分钟后验证锁屏可见、解锁后页面可用。
- [ ] 在两台已登录同一 iCloud 测试账号的设备上检查离线修改、恢复连接、冲突及迁移，确认无丢失或重复。
- [ ] 关闭 Debug 测试权益，在配置有效的 StoreKit 沙盒中验证购买、取消、恢复、过期和撤销。核对协议与隐私链接。
- [ ] 真机检查触感和减弱动态效果，分别在允许和拒绝通知时核验订阅、分期提醒以及修改日期后的重排。
- [ ] 在已配置测试密钥的环境复跑 AI 外部集成。模拟器已覆盖缺密钥引导和取消配置。
