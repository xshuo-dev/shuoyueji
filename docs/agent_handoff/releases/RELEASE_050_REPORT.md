# v0.5.0 回忆体验增强版 发布报告

* 版本：`0.5.0+6500`
* 基线：`0.4.1+6401`（755 项测试全绿）
* 结论：**RELEASE READY（本地门禁 + 独立 APK 完成；真机 = NOT TESTED；无生产迁移）**

## 一、目标与本版边界

m02380 对 v0.5.0 的要求：全局搜索、时间线增强（年月/类型筛选、快速定位）、去年的今天、纪念日回顾入口，并遵守空间权限、不把数据交给第三方、优先复用现有表。

本版遵守的三条硬边界：

1. **零数据库变更**：没有新增表/字段/索引，因此没有迁移文件，也不存在需要审批的生产迁移阻断项；
2. **零第三方依赖**：搜索完全在设备内完成，未引入任何新包（`pubspec.yaml` 依赖未变）；
3. **不重构既有页面**：只在时光轴 AppBar 增加一个搜索动作、在顶部增加一张「去年的今天」卡片、在纪念日详情里增加一个回顾按钮。

## 二、既有能力核对（避免重复建设）

| 需求 | 现状 | 本版动作 |
| --- | --- | --- |
| 时间线按年月筛选 | 已存在：`memory_timeline_screen.dart` 的 `_selectYear` / `_selectMonth` + 年/月 chips | 不改，复用 |
| 图文混合时间线 | 已存在：`TimelineEntry` + `MemoryImageStrip` | 不改，复用 |
| 分页与 Local-first | 已存在（时间线一次性拉取当前筛选范围，计划/随记分页在 timeline_screen） | 不改 |
| 类型筛选 | 时间线未提供类型 chip | 本版在**搜索页**提供 随记/计划 类型筛选（时间线本身不加，避免改动已有筛选条布局） |
| 快速定位某天 | 时间线无 | 本版未做（记入剩余工作，见第六节） |
| 全局搜索 | 无 | **新增** |
| 去年的今天 | 无 | **新增** |
| 纪念日回顾入口 | 无 | **新增** |

## 三、修改清单

| 文件 | 类型 | 说明 |
| --- | --- | --- |
| `lib/features/search/memory_search.dart` | 新增（323 行） | 纯逻辑：`MemorySearchType` / `MemorySearchRange` / `MemorySearchQuery` / `MemorySearchHit` / `MemoryOnThisDay` / `shanghaiDay()` / `MemorySearch.run()` / `onThisDay()` / `aroundAnniversary()` |
| `lib/features/search/memory_search_screen.dart` | 新增（341 行） | 搜索页：关键词框、类型与时间 chips、结果列表、`PageStateView` 驱动加载/错误/空态；数据来自 `PlansNotesRepository`（当前空间） |
| `lib/features/memories/on_this_day.dart` | 新增（约 200 行） | `groupOnThisDay()`、`entriesAroundDate()`、`OnThisDayCard` 卡片 |
| `lib/features/memories/memory_timeline_screen.dart` | 修改 | AppBar 增加搜索按钮；未筛选时顶部渲染 `OnThisDayCard`；纪念日详情增加「回顾这段纪念日」并弹出跨年回忆列表 |
| `lib/features/timeline/timeline_screen.dart` | 修改 | 计划/随记抬头增加「搜索回忆」动作，打开 `MemorySearchScreen` |
| `lib/app/app_strings.dart` | 修改 | 新增 `memorySearchEntry`（五语言） |
| `test/memory_search_test.dart` | 新增（338 行） | 17 项纯逻辑用例 |
| `test/on_this_day_test.dart` | 新增（约 210 行） | 12 项用例（含卡片组件） |
| `pubspec.yaml` | 修改 | `0.4.1+6401` → `0.5.0+6500` |

## 四、门禁与 APK

| 门禁 | 结果 |
| --- | --- |
| `flutter analyze` | `No issues found! (19.1s)` |
| `flutter test -j 1` | `01:41 +784: All tests passed!`（755 → 784） |
| APK | `dist/releases/0.5.0/ShuoYueJi-v0.5.0+6500-arm64-release.apk`，40,845,744 B |
| SHA-256 | `8bf8fed4475f3ec3da9632f184bd9d3e413aea8aae0fd67b7bab4bc57ddd5af7` |
| versionCode / versionName | 6500 / 0.5.0 |
| 签名 | v2 scheme；证书 `CN=PeakVision Between Us…`，SHA-256 `61277bce…15b75`（同前四版） |
| 旧包 | 未覆盖（0.4.0 / 0.4.1 / `dist/*.apk` / `release-delivery/*` 的 mtime 未变） |

## 五、隐私与权限核对

* 搜索只消费 `fetchPlans` / `fetchNotes`（已按 `couple_space_id` + RLS 约束）的数据，无法跨空间检索；
* 查询文本仅存在于内存与输入框，不写日志（`debugPrint` 只在异常路径打印计数，不含正文）；
* 未持久化搜索历史 → 不需要「清理搜索历史」的存储实现，也没有残留；
* 未解锁的每日问答答案不进入搜索（本版搜索只覆盖随记与计划）；
* 「去年的今天」与「纪念日回顾」都基于同一份已加载的时间线数据，未新增接口调用。

## 六、剩余工作与风险

1. **快速定位某天（时间线跳转到具体日期）未实现**：需要新的日期选择交互，本版为控制回归面主动延后。
2. **类型筛选只做在搜索页**，时间线本身没有类型 chip（避免改动已有年/月筛选条）。
3. **页面级组件测试缺失**：搜索页依赖 `AppScope` + Supabase 客户端，未做页面测试；纯逻辑与卡片已有测试。
4. **性能**：搜索在本地对已拉取的 100 条计划 + 100 条随记做线性扫描，未做超大数据量压测；如需支持数千条，后续应改为分页增量匹配。
5. **真机**：未连接设备，**NOT TESTED**（验收清单见 `FINAL_INTEGRATION_ACCEPTANCE.md`）。

## 七、下一步

进入 v0.6.0（数据长期保障版）：私密数据导出 + 导出安全 + 恢复验证 + 同步健康中心 + 迁移兼容。同样**不执行任何生产迁移**；导出只在设备内生成，不上传第三方。
