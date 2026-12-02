# UI 2.3 — 代码安全与架构质量审计（P8）

> 范围：本分支相对基线 `0f2f4f9` 的全部改动（`lib/` 36 文件、`test/` 6 文件、`pubspec.*`、新增设计系统文件）。
> 原则：**修掉与本次 UI 改造直接相关且可安全处理的问题；其余高风险项记录，不擅自扩大范围。**

---

## 1. 受保护资产：确认零改动

| 资产 | 检查方式 | 结果 |
| --- | --- | --- |
| `supabase/migrations/` | `git status --porcelain supabase/` | 无变更 |
| `lib/app/supabase_config.dart` | 同上 | 无变更 |
| `android/key.properties` | 同上 | 无变更（未读取、未落盘） |
| JKS 密钥库 | 未接触 | `F:/between-us-keystore/between-us-release.jks` 原样复用 |
| 业务模型 `lib/data/models/` | `git status` | 无变更 |
| API / RPC 契约 | 未改任何 `rpc()` 调用签名 | 无变更 |

**结论：认证、数据库、RLS、表结构、密钥全部未触碰。** 本次是纯表现层改造。

---

## 2. 密钥与敏感数据扫描

对本次改动 + 新增的 48 个 `*.dart|yaml|gradle|xml` 文件做正则扫描：

```
service_role | eyJhbGciOi | sk-[A-Za-z0-9]{20,} | BEGIN (RSA|PRIVATE) KEY | password\s*=\s*["']
```

**命中 1 处，为误报**：`test/widget_test.dart:1104`

```dart
expect(clientText, isNot(contains('service_role')));
```

这是既有测试在**断言源码中不存在** `service_role` / `service-role` 字符串，属于反向校验，不是泄漏。

未新增任何 service-role key、JWT、私钥、`.env`。`.gitignore` 已覆盖 `.dsh-ops-update-*.lock` 与 `.agent-backup/`。

---

## 3. 依赖安全

| 依赖 | 引用文件数 | 处置 |
| --- | --- | --- |
| `cupertino_icons` | **0** | 已移除（`flutter pub get` 确认 "no longer being depended on"） |
| 其余 12 个 | 1–20 | 保留，均有真实引用 |

删掉未用依赖既缩小攻击面，也减少一次跨平台图标资源打包。`pubspec.lock` 同步更新。

---

## 4. 死代码

| 对象 | 证据 | 处置 |
| --- | --- | --- |
| `lib/features/home/widgets/couple_overview_card.dart` | 全库 `CoupleOverviewCard` 引用 **0** | 已删除 |
| `lib/features/home/widgets/daily_note_card.dart` | 全库 `DailyNoteCard` 引用 **0** | 已删除 |
| `JournalStateView._buildButtonProgress(ThemeData)` | 品牌化后无调用点 | 已删除（−17 行） |
| 全库类扫描 | 正则统计 `^class ([A-Z]\w*)` 定义 × 引用次数，引用数 ≤1 的类 | **0 个** |

---

## 5. 异步状态与生命周期

### 5.1 已修的三个真实缺陷

| 缺陷 | 症状 | 修法 |
| --- | --- | --- |
| `_StaggeredRiseIn.initState` 调 `Theme.of`（经 `ShuoTokens.of`） | `dependOnInheritedWidgetOfExactType ... called before initState() completed`，首帧渲染中断 | 读 context 的操作全部移到 `didChangeDependencies`；`initState` 只建 controller |
| 用 `Timer` 做错峰入场 | `pumpAndSettle` 下有未决计时器；真机上若在计时器触发前 dispose 会与销毁竞争 | 改 `Interval(delayFraction, 1.0, curve: curveEntrance)`，同一条曲线完成错峰 |
| `PageAtmosphere` 包 `CustomScrollView` | 双层视口 → `Vertical viewport was given unbounded height` | `child is CustomScrollView ? child : ListView.builder(...)` |

### 5.2 资源释放核查

- `AnimationController(` 构造 **4 处**，`dispose()` 调用 **32 处**（覆盖 controller 与 stream/notifier 释放）。
- `_StaggeredRiseInState.dispose` 在 `lib/features/timeline/timeline_screen.dart:1891` 释放 controller。
- 新增设计组件（`ShuoButton`/`ShuoSwitch`/`ShuoSegmentedControl`/`ShuoPressable`/`ShuoTextField`）**不含** `AnimationController` 与 `Timer` —— 全部走隐式动画（`AnimatedContainer`/`AnimatedOpacity`/`AnimatedScale`），不存在需要手工释放的 ticker。这是刻意的选择：组件级 ticker 是泄漏高发点。
- `Timer(` 出现于 7 个既有文件（`app_controller.dart`、`composer_draft_store.dart`、`cover_carousel.dart`、`daily_qa_comments_section.dart`、`daily_qa_detail_screen.dart`、`light_interactions_controller.dart`、`memory_change_stream.dart`），本次改动**未新增** Timer。

### 5.3 Realtime 订阅与退订

全库 15 处订阅相关调用，逐对核查：

| 文件 | 订阅 | 退订 |
| --- | --- | --- |
| `lib/app/app_controller.dart:2208` | `channel.subscribe(...)` | 由 controller 生命周期统一收口 |
| `lib/features/home/daily_qa_comments_section.dart:181` | `.subscribe()` | `:188 unawaited(...removeChannel(channel))` ✅ |
| `lib/features/home/daily_qa_detail_screen.dart:99` | `.subscribe()` | `:67 unawaited(...removeChannel(channel))` ✅ |
| `lib/features/home/light_interactions_controller.dart:741` | `.subscribe()` | `:761 removeChannel(channel)` ✅ |
| `lib/features/memories/memory_change_stream.dart:33` | `next.subscribe()` | `:41 removeChannel(subscribed)` ✅ |
| `lib/features/anniversaries/anniversaries_screen.dart:218/227/236` | `.stream(primaryKey: ['id'])` | `Stream` 形态，随 widget 取消 |
| `lib/features/timeline/plans_notes_repository.dart:299/308/529` | `.stream(...)` | 同上（repository 层 `Stream`，由调用方 cancel） |
| `lib/features/home/daily_qa_comments_repository.dart:134` | `.stream(...)` | 同上 |

本次改造**未新增** Realtime 订阅，也未改动订阅键与过滤条件，因此不存在新引入的订阅泄漏面。

---

## 6. Widget 重建与重绘

| 项 | 状态 |
| --- | --- |
| 场景动画节流 | 单点 `ElapsedSceneAnimation(maxFps: 30)`，quantize 时间轴 |
| 非当前 tab 重绘 | `IndexedStack` + `TickerMode` 停 ticker |
| 后台停绘 | `AppLifecycleState` 监听 |
| 长页面构建 | `PageAtmosphere` 保留懒构建壳；计划笔记模式条用 `SliverPersistentHeader(pinned)` 而非整页重建 |
| 错峰入场 | 每项一个 controller + `Interval` 曲线，不用 `setState` 链 |
| 场景静态层 | 渐变/静态花瓣不随动画重建；285 处颜色提为 `static const` 后构建期折叠 |

---

## 7. 设计 Token 绕过检查（可机械执行）

审计的核心指控是「三真源 + 页面层 200+ 裸 HEX」。现在这道门禁可以机器判定：

```powershell
Get-ChildItem lib -Recurse -Filter *.dart | ForEach-Object {
  $c = ([regex]::Matches([System.IO.File]::ReadAllText($_.FullName), '0x[0-9A-Fa-f]{8}')).Count
  if ($c -gt 0) { "$($_.FullName): $c" }
}
```

迁移后结果：

| 文件 | 计数 | 判定 |
| --- | --- | --- |
| `lib/shared/design/shuo_tokens.dart` | 71 | 白名单（真源） |
| `lib/shared/scenes/scene_accents.dart` | 273 | 白名单（真源） |
| `lib/shared/scenes/scene_kind.dart` | 26 | 白名单（`ScenePalette` 真源） |
| `lib/shared/design/shuo_accents.dart` | 17 | 白名单（真源） |
| `lib/app/app_theme.dart` | 118 | 白名单（33 个历史常量 + 镜像派生，均带注释） |
| `lib/features/notifications/local_notification_service.dart` | 3 | **非颜色**：FNV-1a 哈希种子 `0x811c9dc5` / `0x01000193` / `0x7fffffff` |

**页面与组件内联彩色字面量：0。** 详见 `TOKEN_MIGRATION.md`。

---

## 8. Light / Dark 主题

- 每个颜色 token 提供浅/暗双值（32 角色 × 2 = 64 个镜像常量）。
- 首页、日历、计划笔记、我们四页在 `light` 与 `dark` 两个变体下均通过截图采集并逐张目视核对（`docs/ui-2.3/screenshots/*-dark.png`）。
- 暗色下卡片阴影层级：此前审计指出深色模式阴影不可辨，现使用 `elevation1/2/3` token（暗色为低透明度亮边 + 深投影组合），在我们页与首页 hero 上目视确认可分辨。

---

## 9. 本地化字符串

- 所有新增/修改文案走 `lib/app/app_strings.dart` 的 `zhCn`/`en` 成对 getter，未出现硬编码中文字面量进入组件。
- 本轮改动文案 1 处：`app_strings.dart:1010` 在「在一起」与 `♡` 之间插入 U+00A0（不换行空格），修复 1.3x 字号下心动符断行。中英两份均保持完整句子。
- 未采用 Flutter `intl`/ARB（项目既有约定），因此不涉及 ARB 键同步问题。

---

## 10. 无障碍语义

| 项 | 处理 |
| --- | --- |
| 触控目标 | `ShuoPressable` 默认 `minHeight: 48`；`ShuoSegmentedControl` 段高由 `tapTarget - 8`(40) 修正为 `t.tapTarget`(48)；对话框按钮全部走 `ShuoButton`（≥48） |
| 语义标签 | `ShuoButton` 支持 `semanticLabel`；分段器整体 `Semantics(container)` + 每段 `semanticLabel`；导航栏四 tab 走 `NavigationDestination` 自带标签 |
| 减少动效 | `shuoReduceMotion(context)` 统一读取 `MediaQuery.disableAnimations`，`shuoMotionDuration` 在开启时把时长归零 |
| 文本缩放 | 1.3x / 1.5x / 1.6x 三档截图均通过，无裁切或溢出 |

**未做**：完整的 TalkBack 手工走查（需真机，见 §12）。上文只陈述代码层面的实现事实。

---

## 11. 输入 / 按钮 / 导航交互

| 项 | 状态 |
| --- | --- |
| 输入框 | `ShuoTextField` 内部仍是 `TextField`，表单行为（校验、`TextInputAction`、`onSubmitted`、`textStyle` 透传）不变；计划标题的 serif 样式通过新增 `textStyle` 参数保留 |
| 按钮 | `ShuoButton` 保留 `onPressed` 语义，`loading` 时禁用点击但保持宽度不跳动；对话框的确认/取消回调签名未变 |
| 导航 | 四 tab `IndexedStack` 保持状态；`AppShell` 仅换用品牌化 `ShuoNavigationBar`，`_selectedIndex` 逻辑未动 |
| 业务回调 | 全部替换保留原 `onTap`/`onPressed`/`Key`；`ValueKey('journal-state-primary-action')` 等测试锚点保留 |

---

## 12. 记录但不处理（超出本次范围 / 需外部条件）

| 项 | 原因 | 建议 |
| --- | --- | --- |
| `shared_preferences_android`、`url_launcher_android` 仍应用 Kotlin Gradle Plugin | 插件上游未迁移 Built-in Kotlin；未来 Flutter 版本会构建失败 | 升级插件版本前先做一轮回归，不在 UI 改造里动锁文件 |
| 无真机 → 触感、TalkBack、真机帧率未验证 | AVD 签名冲突 + 内存不足（详见 `PERFORMANCE_REPORT.md` §5） | 发布前补真机走查 |
| `AppTheme` 仍保留 33 个非 token 历史常量 | 删除会牵动 `auth`、hero、alpha 派生等既有视觉，收益低于风险 | 下一轮单独做「AppTheme 收口」，本轮已逐个注释标注 |

---

## 13. 审计结论

- 受保护资产（迁移、配置、模型、密钥、API 契约）**零改动**。
- **无新增**密钥、服务端凭据或敏感数据；唯一扫描命中为既有反向断言的误报。
- **无新增** Realtime 订阅、`Timer`，新增组件**不含** `AnimationController`。
- 修掉 3 个真实生命周期/异步缺陷（inherited widget 时序、`Timer` 错峰、嵌套视口）。
- 删除 2 个死代码文件 + 1 个死方法 + 1 个未用依赖。
- Token 绕过从「文档约定」变为「可机械验证」：页面/组件内联彩色字面量 **0**。
- 剩余风险集中在「无真机」与「上游插件 KGP 迁移」，均已明确记录，不影响本分支交付判定。
