# 首页加载慢 / 无限转圈修复报告（v0.6.3 冻结期 · 隔离工作树）

- 反馈编号：`RW-063-001`（见 `docs/agent_handoff/REAL_WORLD_FEEDBACK_063.md`）
- 严重程度：P1（核心首屏体验，用户可见的持续 loading）
- 基线：`v0.6.3+6603` / `HEAD 290ed91`
- 工作位置：隔离工作树 `F:\Between-Us\.agents\worktrees\fix\home-perf-063`，分支 `fix/home-perf-063`
- 状态：修复已在隔离工作树完成并通过测试，**未提交、未出包、未合入冻结主线**，等待确认后再发布

## 1. 用户看到的现象

封面照片正常、情侣姓名已显示，但封面下方与姓名下方各有一块长期显示圆形 loading 的白色卡片，首页日期加载很慢。

## 2. 根因（代码实证）

`screens/lib/features/home/home_screen.dart`（修复前行号）：

1. **两块卡片共用同一个门闩**：`homeDataLoading`（`:688-691`）的判据是
   `_dataLoadedSpaceId != controller.currentSpaceId`，而 `_dataLoadedSpaceId`
   只在 `_loadHomeData`（`:176-221`）**整体**完成的 `finally` 里才写入（`:217-219`）。
2. `_loadHomeData` 用 `Future.wait([_loadAnniversaries, _loadRecentContent, _loadPartnerActivity])`（`:205-209`），
   其中包含 **6–7 次读写**：anniversaries、notes、plans、签名 URL、伴侣 plans、伴侣 notes、
   entry_comments、SharedPreferences。**任意一个慢，全部继续转圈**。
3. **两块卡片其实只需要 anniversaries 一条查询**：
   - 相恋天数卡 `_TogetherDaysCard`（`:1874`）只依赖 `_relationshipStartDate`；
   - 下一个纪念日卡 `_NextDateCard`（`:810-818`）只依赖 `_nextAnniversary`。
4. **没有任何超时**：`_fetchAnniversaries`（`:223-231`）、`_loadRecentContent`（`:276-339`）、
   `_loadPartnerActivity`（`:347-431`）直接调用 `Supabase.instance.client.from(...)`，
   全仓 `.timeout` 只出现在 `app_controller.dart`、`media_cache.dart`、
   `anniversaries_screen.dart`。弱网挂起时 `finally` 永不执行。
5. **一旦挂起就无法自愈**：`_loadHomeData` 开头 `if (_loading) return;`（`:177`），
   下拉刷新、回到前台、定时器全部被这个 in-flight 标志挡掉，形成死锁式转圈。
6. **没有缓存优先**：`AppController` 有 `LocalSnapshotCache`，但首页三块数据从未写入任何缓存，
   每次冷启动/换空间都重新请求，缓存可用时也在转圈。
7. 串行放大延迟：`_loadRecentContent` 中 notes → plans → 签名 URL 串行（`:281-310`）；
   `_loadPartnerActivity` 的 plans/notes 并行但 comments 又串在后面（`:392-405`）。
8. 20 秒 `_activityTimer`（`:79-88`）调 `_loadPartnerActivity` 时没有 in-flight 保护，
   弱网下会叠加多轮。

**结论**：不是 `BoxFit`、不是图片组件、也不是 Realtime 初始化阻塞（`_ensureLightInteractions`
走 `Future.microtask`，不在首屏关键路径），而是**首屏只有一把锁 + 无超时 + 无缓存**。

## 3. 修复方案

新增两个可测试的模块（不引入新依赖）：

- `lib/features/home/home_data_source.dart`：把首页的读取抽成 `HomeDataSource`，
  `SupabaseHomeDataSource` 对每次请求加 `timeout`（默认 8 秒）并抛出 `HomeRequestTimeout`；
  签名 URL 失败返回 `null`（图片不可用不影响卡片）。
- `lib/features/home/home_snapshot_cache.dart`：`HomeSnapshot`（关系起始日、下一个纪念日、
  最近随记、最近计划）按 **user + space 双重隔离**写入 SharedPreferences
  （`home_snapshot.v1.<userId>.<spaceId>`），并**只存日期不存倒计时**，读取时按当前日期重算，
  避免缓存里出现陈旧的"第 N 天"。读写全部 try/catch 静默失败，缓存故障绝不影响界面。

`home_screen.dart` 的改动：

1. **三个分区各自独立**：`_HomeSectionStatus { idle, loading, ready, failed }` +
   `_loadAnniversariesSection` / `_loadRecentSection` / `_loadPartnerActivitySection`，
   每个分区自己 catch、自己 `setState`、自己 `perfMark`，彼此不等待。
2. **缓存优先**：`_hydrateFromCache(controller)` 在 `didChangeDependencies` 里先按缓存渲染，
   网络返回后再覆盖，并 `unawaited(_persistSnapshot(spaceId))` 回写。
3. **超时 + 明确失败态**：分区超时/失败 → 该分区显示 `JournalStateView.error(compact: true)`
   带重试按钮（`_retryAnniversaries`），**不再无限转圈**。
4. **骨架屏只在真有在途请求时动画**：`recentLoading` / `daysLoading` 都要求
   `controller.supabaseReady && hasActiveCoupleSpace`，避免无客户端时永久 shimmer
   （这一点在回归中被 `avatar_initial_test` 的 `pumpAndSettle` 抓到，已修）。
5. **防重复**：每个分区有 `*InFlight` 标志；20 秒定时器改为
   `unawaited(_loadPartnerActivitySection(...))`。
6. **性能埋点**（`perfMark`，仅计数与非敏感字符串）：
   `home.first_frame`、`home.cache.hit <ms>`、`home.cache.miss`、
   `home.anniversaries.done <ms>` / `.timeout` / `.failed`、
   `home.recent.done <ms>` / `.failed`、`home.activity.done <ms>` / `.failed`。
7. **测试注入缝**：`HomeScreen(dataSource:, snapshotCache:, enableLightInteractions:)`，
   默认行为不变（生产走真实实现）。

## 4. 性能前后对比

| 指标 | 修复前 | 修复后 |
| --- | --- | --- |
| 相恋天数卡可见所需请求数 | 7 类请求全部完成（anniversaries + notes + plans + 签名 + 伴侣 plans + 伴侣 notes + comments） | **1 条**（anniversaries） |
| 下一个纪念日卡可见所需请求数 | 同上（同一门闩） | **1 条**（同一响应） |
| 慢网络下最坏等待 | 无上限（无 timeout，且 in-flight 锁死后续刷新） | 最长 8 秒后进入可重试错误态 |
| 挂起后能否自愈 | 不能（`if (_loading) return;`） | 能（分区独立、可重试、下拉刷新有效） |
| 冷启动（有缓存）首屏卡片 | 转圈直至网络返回 | **缓存命中即渲染**（测试日志 `home.cache.hit 7ms` / `30ms` / `196ms` 为首次读盘的三种时序样本，非网络耗时） |
| 重复 rebuild / 回到首页 | 重新触发加载 | 分区已 ready 则不再请求（回归用例断言请求计数不变） |

请求总量本身没有减少（该拉的数据仍要拉），减少的是**首屏关键路径的等待**：
天数与纪念日不再被 notes/plans/评论/伴侣动态拖住。

## 5. 测试结果（全部实测）

- `flutter analyze` → **No issues found!**（11.2s）
- `flutter test -j 1` → **834 passed, 1 skipped**（基线 828 + 新增 6，无回归；跳过的是需要
  `EXPORT_SAMPLE_DIR` 的导出样例用例）
- 新增 `test/home_perf_state_test.dart`（6 个用例，全部通过）：
  1. 缓存快照在**任何请求完成之前**就渲染天数卡与纪念日卡；
  2. anniversaries 慢时**只有**天数区在 loading，随记/计划已先渲染；
  3. anniversaries 超时 → 出现重试态而非转圈，点重试后请求数 1→2 且卡片出现；
  4. 已加载后 rebuild **不再**重复请求；
  5. 切换到另一个空间时不显示上一个空间的缓存并重新请求；
  6. `HomeSnapshotCache` 按 user+space 隔离，`clearUser` 后读不到。
- 修复过程中被回归测试抓到并修掉的真实缺陷：无客户端时 `recentLoading` 恒真导致
  `pumpAndSettle` 永不收敛（对应真机上"永久骨架屏"的风险）。

## 6. 边界与未做

- 未修改 Asia/Shanghai 日期边界逻辑（仍由服务端 `qa_today()` 与既有客户端日界处理负责）。
- 未修改情侣空间权限规则、未触碰 RLS、未写死任何日期。
- 未新增依赖，未改主题/布局，未重建 APK，未提交 Git，未触碰生产库与真实用户数据。
- `HomeSnapshotCache` 是 app 沙箱内的明文 preferences（与既有 `LocalSnapshotCache` 同级），
  只存标题、日期标签与关系起始日，不存正文全文、不存 token、不存签名 URL 之外的凭据。
- 真机验证（vivo/Redmi）仍需在授权后执行；本轮只有隔离工作树的自动化证据。

## 7. v0.6.4 发布硬化（用户批准后追加）

用户批准 RW-063-001 进入发布流程后，为满足发布门禁又补了四类硬化，每一条都有测试或代码证据：

### 7.1 迟到结果与代际隔离

`.timeout()` 只停止"等待"，底层请求仍在跑。若重试、切空间或登出后旧结果才回来，它必须被丢弃。

- 三个分区各有代际号（`_anniversariesRequestId` / `_recentRequestId` / `_activityRequestId`），
  请求开始时自增并在每个 `setState` 前比对；`finally` 只释放自己那一代（`requestId == 最新`）。
- `_invalidateSectionRequests()` 在身份/空间变化和 `_resetSections()` 时自增三代号并清空
  in-flight 标记。

**抓到并修掉的真实缺陷（测试驱动）**：切换空间时旧请求仍在飞行，`_anniversariesInFlight`
仍为 true，新空间的请求被 in-flight 守卫直接跳过 —— 结果是新空间的天数卡**永久转圈**。
`test/home_perf_v064_test.dart` 第一条用例（"a response from the previous space never
repaints the new one"）复现了它；修复后新空间正常加载，旧空间的迟到结果被丢弃。

### 7.2 缓存生命周期

- 登出：`AppController._clearAuthenticatedState()` 新增
  `unawaited(HomeSnapshotCache.shared.clearUser(cachedUserId))`，与既有
  `WriteOutbox` / `ComposerDraftStore` 清理同批执行。
- 解绑/重新绑定、换账号：`_hydrateFromCache()` 检测到 `userId|spaceId` 变化时，
  先对**上一对**执行 `clearSpace(previousUser, previousSpace)`，再读取新快照。
- 缓存仍是**明文 preferences**（与 `LocalSnapshotCache` 同级），只含标题、日期标签与关系起始日。

### 7.3 Asia/Shanghai 日期规则

新增 `lib/features/home/home_day_math.dart`：

- `shanghaiCalendarDay(instant)`：取 UTC+8 的日历日；
- `daysTogetherInShanghai(start, now)`：首日为第 1 天；
- `daysUntilInShanghai(target, now)`：纪念日倒计时。

`_HomeHero` 的天数、缓存倒计时重算、`_parseAnniversaries` 的 `daysUntil` 全部改用这套函数，
因此**设备时区不再影响"第几天"**，北京 23:59 → 00:00 恰好 +1 天。

### 7.4 定时刷新节流

20 秒定时器原本每轮都会打 3 个查询。现在除了既有的 `_activityInFlight` 守卫与
`lifecycleState != resumed` 跳过之外，`_loadPartnerActivitySection` 增加
`_lastActivityLoadAt` 45 秒节流：真机上最多 45 秒一次真实刷新，弱网下不再叠加请求。

### 7.5 v0.6.4 门禁实测

- `flutter analyze` → **No issues found!**
- `flutter test -j 1` → **841 passed, 1 skipped**（v0.6.3 基线 828 + 本修复 6 + v0.6.4 新增 7）
- 新增 `test/home_perf_v064_test.dart`（7 个用例）：北京跨日天数/倒计时、跨时区取值、
  旧空间迟到结果不覆盖新空间、超时后重试恢复且不转圈、解绑清缓存、登出清缓存。

### 7.6 自动化未覆盖的部分（如实记录）

下拉刷新（`_onRefresh`）会先调 `AppController.refreshAllData()` 与通知未读数，
这两个方法需要真实的 Supabase 客户端；在没有客户端的 widget 测试里它会一直等待，
因此**没有为"下拉刷新"写自动化用例**，只做了代码路径确认（`RefreshIndicator` →
`_refreshHomeSections(force: true)`）。同理，8 秒超时之外的"恢复网络自动重试"、
飞行模式切换、切后台再回前台在真机上的表现仍需真机验证。

## 8. 后续

1. 真机复测：弱网、飞行模式、切后台再回前台、切换空间；
2. 反馈单 `RW-063-001` 状态保持 `FIXED-AWAITING-DEVICE-VERIFICATION`，真机确认后转 `FIXED`。
