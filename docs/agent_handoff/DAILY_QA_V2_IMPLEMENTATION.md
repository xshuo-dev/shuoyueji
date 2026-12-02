# 每日恋爱问答 V2.0 实施报告

- 日期：2026-10-28（Asia/Shanghai）
- 工作区：`F:\Between-Us`（分支 `master`，HEAD `e7ca7da release(d1): deliver 0.3.7 candidate with notification acceptance evidence`）
- 隔离验证环境：容器 `qa-v2-test`（镜像 `public.ecr.aws/supabase/postgres:17.11.0.003`，库 `qa_nov032` 与 `qa_with032`）
- 生产库：**未连接、未迁移、未写入**。本报告全部结论来自本地代码与隔离库验证。
- 本次未执行：生产迁移、APK 构建、`git commit`、`git reset/checkout/clean/stash`、删除任何问答/答案/评论/历史数据。

本轮目标是解决审计报告 `docs/agent_handoff/DAILY_LOVE_QA_AUDIT.md` 里 PARTIAL 的问题，并对齐并行窗口已交付的评论功能（`docs/agent_handoff/DAILY_QA_COMMENTS_IMPLEMENTATION.md`）。P0（`20261027120000_v031_daily_qa_p0_hardening.sql`）在本轮**没有任何改动**，只在其之上新增一笔迁移。

---

## 1. 现有架构（改动前）

| 层次 | 组件 | 位置 |
| --- | --- | --- |
| 表 | `couple_question_bank`（20 题，只有 `prompt/sort_index/active`） | `supabase/migrations/20261024150000_v017_light_interactions.sql:309-337` |
| 表 | `couple_daily_questions`（主键 `(couple_space_id, question_date)`） | 同上 `:340-360` |
| 表 | `couple_daily_answers`（每人每天 1 条，≤500 字，唯一键 `(space, date, author)`） | 同上 `:363-390` |
| RPC | `pick_daily_question` / `get_daily_question` / `submit_daily_answer` / `list_daily_qa_history` / `get_today_together` | v017 + P0 v031 重写 |
| RLS | `couple_daily_answers_read_unlocked`（作者本人，或解锁后读该日期所有答案） | v017，P0 收紧为「当前伴侣」 |
| Realtime | `couple_daily_answers`、`couple_daily_questions` 在 `supabase_realtime` 发布里 | v017 |
| 客户端 | `LightInteractionsController` + `SupabaseLightInteractionsRepository` + `TodayTogetherCard` | `lib/features/home/`、`lib/data/models/light_interactions.dart` |

改动前的关键事实（审计已确认，本轮实测复核）：服务端「今天」用 UTC（北京 08:00 换题）；客户端用设备本地日期写库；选题是 `abs(hashtext(space:date)) % 题库数`；历史只有最近 20 条（服务端上限 60）；提交后客户端会「提交 → 重新拉题 → Realtime 再触发首页刷新」三段请求。

## 2. 八项问题最终状态

| # | 问题（审计结论） | 状态 | 证据 |
| --- | --- | --- | --- |
| 1 | 题库 20 题，必然重复 | **已修复** | 365 题；400 天模拟中前 365 天 365 道互不相同，同一题最短复用间隔 365 天（见 §6） |
| 2 | 换题时间按 UTC（北京 08:00） | **已修复** | `qa_today()` = `timezone('Asia/Shanghai', now())::date`；6 个问答 RPC 全部返回 `server_today`；客户端只认服务端日期 |
| 3 | 客户端与服务器日期分叉（负时区会把答案写到错误日期） | **已修复** | 首页/弹层/提交/历史统一用 `server_today`；`submit_daily_answer` 返回 `date_stale`，客户端随后静默刷新 |
| 4 | 解锁未绑定「当前两名活跃成员」 | **已修复** | `daily_answers_unlocked` 要求活跃成员恰 2 且这 2 人都已答；退出成员的历史答案不计入（测试 21 项断言） |
| 5 | 未解锁答案可能经 Realtime payload 泄漏 | **已修复** | `couple_daily_answers` 移出 publication，新增受控信号表 `couple_qa_events`；发布/ACL 断言 46 项 |
| 6 | 历史只有最近 20 / 上限 60，无分页 | **已修复** | `list_daily_qa_history_page` 游标分页（每页 1..60，可翻到底）+ 兼容旧 `list_daily_qa_history` |
| 7 | 无按日期浏览 | **已实现** | `get_daily_qa_day` + `list_daily_qa_month` + 新页面 `daily_qa_history_screen.dart`（月历 + 日格 + 详情） |
| 8 | 提交后重复 RPC、回前台无意义刷新、旧响应可能覆盖新状态 | **已修复（有量化证据）** | 提交 3 → 1 次 RPC；解锁那一刻 2 次；回前台 60 秒内 0 次；代际号丢弃过期响应（见 §9） |

补充两条上一轮遗留的 P0 遗留项也一并收口：`pick_daily_question` / `delete_closed_space` 对 `authenticated` 不可执行（P0 已修，本轮以 46 项 ACL 断言回归）；非成员与已关闭空间一律 42501（真实 JWT 测试覆盖）。

## 3. P0 复用与不重复改动

- P0 迁移 `20261027120000_v031_daily_qa_p0_hardening.sql` **一字未改**（SHA-256 仍为 `1B9E41266DDC5F4B42F16116417680CF7540FC538FCD2ABDB6EBCD830AFBA1E4`）。
- V2 复用了 P0 的这些成果：`qa_today()`、`daily_answers_unlocked` 的“恰 2 名活跃成员”语义、`get_daily_question`/`submit_daily_answer`/`get_today_together`/`list_daily_qa_history` 的 `active_partner_profile_ids` 限制、内部化后的 `pick_daily_question`。
- V2 只在其上做增量：题库扩充与分类、选题算法升级、`server_today`/`date_stale`/`can_answer`、游标分页、单日与月份视图、受控 Realtime 信号、ACL 显式授权。

## 4. 题库统计（365 条）

| 分类 | 原有 | 新增 | 合计 |
| --- | --- | --- | --- |
| 甜蜜日常 | 2 | 68 | 70 |
| 深入了解 | 4 | 61 | 65 |
| 恋爱回忆 | 3 | 52 | 55 |
| 共同未来 | 3 | 52 | 55 |
| 趣味脑洞 | 3 | 47 | 50 |
| 情感表达 | 4 | 41 | 45 |
| 生活习惯 | 1 | 24 | 25 |
| **合计** | **20** | **345** | **365** |

- 原有 20 道**完全保留**：`id`、`prompt`、`sort_index` 不变，只补 `category`/`difficulty`（测试逐条比对，0 行不匹配）。
- 新题 `sort_index` 21..365，按分类分段连续，难度分布 1..3 均衡（例如深入了解 18/23/20）。
- 全部为中文、8..30 字、单问句、以「？」结尾、无 ASCII 引号/反斜杠/换行；迁移末尾有闸门：题库总数或 active 数不足 365、或存在 `category is null` 时直接 `raise exception`，半成品无法上线。
- 题库内容写在迁移 `20261029000000_v033_daily_qa_v2.sql` 里（345 行 insert + 7 行 update），迁移自包含、可重复执行（`on conflict (prompt) do nothing`）。

## 5. 新选题算法

`qa_candidate_question(space, date, min_gap_days)`（内部函数，`anon/authenticated` 不可执行）：

1. 候选 = `active` 的题，且 `min_gap_days <= 0` 或「从未用过」或「上次使用早于 `date - min_gap_days`」；
2. 排序：**`last_used_on asc nulls first`（先用尽没用过的）→ 是否与前一天同分类 → `hashtextextended('daily_qa:space:date:id')`**；
3. `limit 1`。

`pick_daily_question(space, date)`（同样不可执行给客户端）：

1. 已有该天记录 → **原样返回历史题**（历史永不因题库扩充而改变，此分支不要求登录）；
2. 参数/窗口校验：需要登录、需要活跃成员、日期必须在 `qa_today()-1 .. qa_today()`；
3. `pg_advisory_xact_lock(hashtextextended('daily_qa:space:date'))` 串行化同一 (空间, 日期) 的并发；
4. 锁后再查一次（并发下第二个请求直接复用第一笔结果）；
5. 三级候选：90 天间隔 → 364 天 → 0 天（题库耗尽时降级为「最久未使用的轮转」，而不是报错或随机）；
6. `insert ... on conflict do nothing`，只有真正插入时才 emit `question_issued`。

## 6. 防重复验证（实测）

隔离库 `qa_with032` 的 S3 空间用真实函数逐日模拟 **400 天**（2026-03-01 → 2027-04-04，无中断）：

| 指标 | 旧算法（20 题，`hashtext % 20`） | 新算法（365 题，三级候选） |
| --- | --- | --- |
| 365 天内不同题目数 | **20** | **365** |
| 同一题最短复用间隔 | **1 天**（相邻两天同题 29 次） | **365 天** |
| 365 天窗口内复用行数 | 345 | 0 |
| 相邻两天同分类 | — | **0 对（0.0%）** |
| 同日并发/重算一致性 | 依赖单一哈希偏移 | advisory lock + 唯一主键，两会话并发只落 1 行且返回同一题 |

- 90 天不重复：新算法实测最短复用间隔 365 天 ≥ 91 天，满足要求。
- 365 天可行性：题库 365 且前 365 天零重复，说明「一年不重复」成立；第 366 天起才按最久未使用开始复用。
- 历史保护：已有 `couple_daily_questions` 行不会被重算或改写（测试 02/03 覆盖）。

## 7. 往期分页

- 新 RPC `list_daily_qa_history_page(space, before_date, limit)` 返回 `{server_today, items, has_more, next_cursor, page_size}`；`limit` 服务端 clamp 到 1..60，但**页数不限**，可以一直翻到最早一天（解决「最多 60 条」）。
- 游标是稳定日期（`next_cursor` = 本页最后一天），不是 offset，所以期间有新数据也不会重复或漏行。
- 每页整页一次聚合算出 `comment_count`/`has_comments`（用 `jsonb_object_agg` + `jsonb_array_elements ... with ordinality`），不再 N+1。
- 旧 `list_daily_qa_history(space, limit)` 保留为包装（返回数组），旧客户端不受影响。
- 客户端 `loadHistoryPage({before, limit})` 按 `dateKey` 去重合并；`before == null` 视为「重置到首页」。
- 测试：45 天历史 + 隔天作答，翻 3 页以上，总数与预期一致，日期严格降序、无重复；`limit 0` → ≥1、`limit 999` → ≤60。

## 8. 日期浏览

- `get_daily_qa_day(space, date)`：单日详情，含 `has_question`、`is_today`、`can_answer`、双方答案（仅解锁时）、`comment_count`/`has_comments`；只对 `>= server_today - 1` 的日期补题，更早的空日返回 `has_question:false`，**不会伪造历史题目**。
- `list_daily_qa_month(space, month_start)`：一次一个月，每天一行 `{question_date, answered_count, unlocked, my_answered, comment_count, has_comments}`；未来月自动 clamp 到当月。
- 新页面 `lib/features/home/daily_qa_history_screen.dart`：月历网格（7 列）+ 图例（互相解锁 / 我已回答）+ 点日期进 `DailyQaDetailScreen` + 下拉刷新；与现有**日历/时间线没有重复建设**，只在问答内做「按日期看」，入口放在问答历史弹层的「按日期看」按钮。
- 组件测试 3 个：首屏 + 加载更早、日格点开详情、切月/回到今天（实测通过）。

## 9. 性能（实测请求数，不是静态推断）

用 `_CountingRepository` 记录每一次 RPC（`test/daily_qa_v2_perf_test.dart`，6 个测试全部通过）：

| 场景 | 优化前（重放旧调用序列） | 优化后（实测） |
| --- | --- | --- |
| 首次提交答案（未解锁） | 3 次（`submit` + `get_daily_question` + `get_today_together`） | **1 次**（`submit_daily_answer`） |
| 恰好解锁的那一次提交 | 3 次 | **2 次**（`submit` + 一次定向 `get_daily_question`） |
| 提交了「昨天」的过期日期 | 3 次 | **2 次**（`submit` + 一次 `get_today_together` 校正） |
| 从后台回前台（60 秒内） | 1 次（每次 resume 都刷） | **0 次** |
| 从后台回前台（超过 60 秒） | 1 次 | 1 次 |
| 历史首页 / 下一页 | 1 次 / 1 次（上限 60 条） | 1 次 / 1 次（可无限翻） |
| 按日期看一个月 | 无此能力 | 1 次（一次取整月） |

其它性能与稳定性改动：`_requestGeneration` 代际号保证旧响应不覆盖新状态（有 Completer 门控测试）；Realtime 事件 400ms 防抖合并；`dispose()` 取消定时器与通道；提交后不再「提交 → 拉题 → Realtime 再刷」三连；`runApp` 前没有新增阻塞请求。

## 10. Realtime 安全测试

- `couple_daily_answers` **已从 `supabase_realtime` 发布中移除**（断言 `pg_publication_tables` 查不到该表），`couple_daily_questions` 仍在发布中（题目本身不是敏感数据）。
- 新表 `couple_qa_events` 只授 `select`，`insert/update/delete` 对 `authenticated` 全部拒绝，`anon` 无任何权限，RLS 用 `is_active_couple_member`；写入只能经 `emit_couple_qa_event()`（对客户端不可执行），且该函数内部 `exception when others then null`，信号失败不影响答案写入；60 天前的信号自动清理。
- 客户端把 `couple_qa_events` 只当作「该重拉了」的信号，仍然通过 RPC 取数，所以未解锁答案永远不会出现在 payload 里。
- 真实 JWT 场景（`set local role authenticated` + `request.jwt.claims`）：A 提交后 B 既读不到 `partner_answer`，直查 `couple_daily_answers` 也是 0 行；B 提交后解锁、双方可见；退出成员的历史答案不计入解锁且伴侣看不到；非成员与已关闭空间一律 42501；锁定态重复提交报 `answers_already_unlocked`。
- **未覆盖（诚实标注）**：隔离环境只有 Postgres，没有 Supabase Realtime 服务，所以「WebSocket 订阅真的收到事件」「断网重连」「双设备并发」这三项**没有运行时证据**，只有发布配置、ACL 与订阅代码层面的证据（见 §19 剩余风险）。

## 11. 与评论功能（v032）兼容

- 并行窗口已交付（`docs/agent_handoff/DAILY_QA_COMMENTS_IMPLEMENTATION.md`，10-27 23:41），本轮在其收工后才做集成，且**没有修改它的任何文件**。
- v033 不依赖 v032：评论相关字段用 `qa_entry_comments_available()` 探测，缺列时 `comment_count/has_comments` 退化为 0/false，同一笔迁移在 `20261028120000_v032` 存在/不存在的库上都能应用（两库实测通过）。
- 评论可见性仍由 v032 的 `entry_comments_read_active_members` + `validate_entry_comment_target` 触发器的「必须已解锁」把关；V2 的解锁语义（当前两名活跃成员）与之完全一致，所以不会出现「V2 认为未解锁、评论却能进」的错位。
- 数据关联不变：评论仍挂 `(couple_space_id, entry_type='daily_question', entry_id=question_id, question_date)`；v033 只读这些字段算计数。
- 兼容测试（`test_comments.sql`，仅在含 v032 的库上跑）：软删除不计入、单日详情/月份视图/历史分页三处计数一致，全部通过。
- 客户端：详情页 Realtime 订阅表从 `couple_daily_answers` 改为 `couple_qa_events`（否则移出发布后详情页收不到解锁事件）；历史行显示评论气泡数；评论窗口自己的 `entry_comments` 通道未改动。

## 12. Flutter 测试结果

```
flutter analyze          → No issues found!
flutter test -j 1        → 01:24 +662: All tests passed!   （662 个测试，含原有 643 个）
```

新增测试（全部通过）：

| 文件 | 数量 | 覆盖 |
| --- | --- | --- |
| `test/daily_qa_v2_test.dart` | 10 | 模型解析（`server_today`/`date_stale`/`comment_count`）、首次提交不重拉、解锁只刷 1 次、过期提交触发 1 次刷新、旧响应不覆盖新状态、分页追加去重/首页重置、单日与月份取数 |
| `test/daily_qa_history_screen_test.dart` | 3 | 首屏列表 + 加载更早、日格点开详情、切月与回到今天 |
| `test/daily_qa_v2_perf_test.dart` | 6 | §9 的请求数实测 |

`test/today_together_test.dart` 的 fake 仓库补齐了 3 个新方法（`fetchHistoryPage`/`fetchDay`/`fetchMonth`），原有用例全部保持通过。

## 13. SQL 测试结果（隔离双库）

```
python setup.py     → BUILD=SUCCESS   （qa_nov032: backup→v031→v033；qa_with032: backup→v031→v032→v033）
python run_tests.py → TOTAL 17 runs, 17 passed, 0 failed   SUITE=SUCCESS
```

| 套件 | 两库结果 | 关键断言 |
| --- | --- | --- |
| `test_00_fixture` | PASS | 8 profiles / 3 spaces / 7 memberships（含 1 名退出成员、1 个已关闭空间） |
| `test_01_bank` | PASS（10 项） | 365/365、prompt 与 sort_index 唯一、七分类分布 70/65/55/55/50/45/25、原 20 条逐条比对 |
| `test_02_selection` | PASS | 400 天模拟：365 天 365 道、复用间隔 ≥91、同日确定性 |
| `test_03_rls_unlock` | PASS（21 项） | 未解锁不可读/不可直查、解锁后可见、退出成员不计入、非成员 42501、关闭空间 42501、未来/过旧/空白/501 字拒绝 |
| `test_04_history_pagination` | PASS | 游标无重复无遗漏、has_more/next_cursor、limit clamp、旧 RPC 兼容、未解锁不泄漏 |
| `test_05_month_day` | PASS | 单日详情不伪造历史、月份标记、未来月 clamp |
| `test_06_realtime_acl` | PASS（46 项） | 13 个函数 anon 全不可执行、5 个内部函数 authenticated 不可执行、7 个应用面 RPC 可执行、10 个 `prosecdef`、`couple_qa_events` 权限与 RLS、publication 归属 |
| `test_comments`（仅 with032） | PASS | 软删除、三处计数一致 |
| 幂等 | PASS ×2 | 重复应用 v033 成功（`INSERT`/`CREATE OR REPLACE`/`on conflict do nothing` 全幂等） |

调试过程中修复的 3 个迁移真实缺陷（均已验证）：①选题排序键把分类多样性排在「是否用过」之前，导致 365 天内出现 1 道重复；②历史分页缺 `unlocked`/评论字段；③`qa_today()` 的 EXECUTE 未显式授给 `postgres`，属性漂移时 definer 函数会 `permission denied`（现统一显式授权给 `postgres`/`service_role`，绝不放开给 `anon/authenticated`）。

测试脚本自身的问题（不是产品缺陷）也一并记下：fixture 的 `auth.users` 必须在切换到 `postgres` 角色**之前**插入；`daily_answers_unlocked` 必须在 `authenticated` 上下文里断言；`qa_today()` 对 `authenticated` 不可执行，所以测试的“今天”统一从 `qa_test.clock` 读。

## 14. 修改文件清单

仓库内（均为本轮改动，`git status` 可核对）：

| 文件 | 类型 | 说明 |
| --- | --- | --- |
| `supabase/migrations/20261029000000_v033_daily_qa_v2.sql` | 新增 | 1486 行 / 72925 B，SHA-256 `baf1e3a1665d3dcc5ac9054e641fb0b6122dbf5f8f972724a22538c1f66dfa8b` |
| `lib/data/models/light_interactions.dart` | 修改 | `serverToday/isToday/canAnswer/commentCount/hasComments/dateStale`、`DailyQaHistoryPage`/`DailyQaDay`/`DailyQaMonth`/`DailyQaMonthDay` |
| `lib/features/home/light_interactions_repository.dart` | 修改 | 新增 3 个 RPC 封装（分页/单日/月份） |
| `lib/features/home/light_interactions_controller.dart` | 修改 | 代际号、`serverToday`、提交去重、订阅换表、分页/单日/月份、`onAppForeground` |
| `lib/features/home/daily_qa_history_screen.dart` | 新增 | 556 行，月历 + 往期分页 UI |
| `lib/features/home/daily_qa_detail_screen.dart` | 修改 | Realtime 订阅表 → `couple_qa_events` |
| `lib/features/home/today_together_card.dart` | 修改 | 历史弹层加「按日期看」入口 |
| `lib/features/home/home_screen.dart` | 修改 | 回前台改走 `onAppForeground()`（60 秒节流） |
| `lib/app/app_strings.dart` | 修改 | 7 条新文案 × 5 语言 |
| `test/daily_qa_v2_test.dart` | 新增 | 10 个测试 |
| `test/daily_qa_history_screen_test.dart` | 新增 | 3 个组件测试 |
| `test/daily_qa_v2_perf_test.dart` | 新增 | 6 个请求数实测 |
| `test/today_together_test.dart` | 修改 | fake 仓库补 3 个方法 |
| `docs/architecture/DATABASE.md` | 修改 | 更新问答数据层口径 + 新增 v0.3.3 小节 |
| `docs/agent_handoff/DAILY_QA_V2_IMPLEMENTATION.md` | 新增 | 本报告 |

仓库外（验证脚手架，不入库）：`F:\Between-Us-QA-V2-Work\harness\`（`setup.py`、`run_tests.py`、`build_bank.py`、`patch_clock.py`、`sql\test_0*.sql`、`sql\test_comments.sql`）、`F:\Between-Us-QA-V2-Work\bank\part_*.sql`（7 个题库分片）。

**未改动**：`20261027120000_v031_daily_qa_p0_hardening.sql`、`20261028120000_v032_daily_qa_comments.sql`、评论功能全部 Flutter 文件（`daily_qa_comments_*`、`daily_qa_detail_screen.dart` 的评论区、`entry_comment.dart`、通知相关文件）、`pubspec.yaml`、品牌图标与主题。

## 15. 新增 Migration

- 文件：`supabase/migrations/20261029000000_v033_daily_qa_v2.sql`
- 规模：1486 行 / 72925 B；单事务 `begin; ... commit;`，全部 DDL 用 `if not exists` / `create or replace` / `on conflict do nothing`，**重复应用安全**（两库实测）。
- 内容 7 节：题库结构与 365 条种子 + 完整性闸门；受控信号表与 publication 收窄；选题算法；`get_daily_question`；`submit_daily_answer`；往期分页/单日/月份/旧 RPC 兼容；`get_today_together` + 末尾 ACL 显式授权。
- 事务性：整笔迁移在一个事务内，任一断言失败（例如题库不足 365）会整体回滚，不会留下半成品。
- 迁移历史：由 Supabase CLI 正常登记到 `supabase_migrations.schema_migrations`（命名规则 `20261029000000`）。

## 16. 生产迁移依赖顺序

1. `20261027120000_v031_daily_qa_p0_hardening.sql` — **已上线**（2026-10-27 23:28，生产 `schema_migrations` 43 → 44）。
2. `20261028120000_v032_daily_qa_comments.sql` — 评论功能，由评论窗口负责发布，**不是 v033 的硬前置**。
3. `20261029000000_v033_daily_qa_v2.sql` — 本轮待批。

三种顺序都成立：v031 → v033（评论稍后）、v031 → v032 → v033（评论先发布）。v032 之后不需要再改 v033。

## 17. 回滚方案

对象级回滚（不需要整库恢复，也不删任何历史答案）：

1. 从 `20261027120000_v031` 重放旧定义：`get_daily_question`、`submit_daily_answer`、`list_daily_qa_history`、`get_today_together`、`pick_daily_question`；从 `20261024150000_v017` 重放旧 `pick_daily_question` 与策略。
2. `drop function if exists public.list_daily_qa_history_page(uuid, date, integer);`
3. `drop function if exists public.get_daily_qa_day(uuid, date);`
4. `drop function if exists public.list_daily_qa_month(uuid, date);`
5. `drop function if exists public.emit_couple_qa_event(uuid, date, text); drop function if exists public.qa_candidate_question(uuid, date, integer); drop function if exists public.qa_entry_comments_available(); drop function if exists public.qa_today();`
6. `drop table if exists public.couple_qa_events;` 并 `alter publication supabase_realtime add table public.couple_daily_answers;`
7. 题库新增的 345 行可保留（不影响旧函数）；如需回退到 20 题，只把 `active` 置 false，**不要 delete**（历史外键仍指向它们）。
8. 客户端回滚：`light_interactions_controller.dart` 的订阅表改回 `couple_daily_answers`，并可忽略新增的 `server_today/date_stale` 字段（旧客户端对新字段无感，向后兼容）。

发布前已验证「备份可恢复 + 旧对象可重放」：P0 的隔离恢复演练（两库）已证明 `public` schema 与数据可从 `F:\Between-Us\release-delivery\production-backups\20261027-daily-qa-p0\` 完整还原。

## 18. 真机清单（未执行，需人工）

本轮未构建 APK、未上真机。发布前需在真机上确认：

1. 北京 00:00 之后打开首页，题目与日期同时翻到新的一天（不再等 08:00）。
2. 跨时区手机（把系统时区改成 UTC-8）仍按上海日期换题、提交不报 future/out_of_window。
3. A 作答后 B 端在数秒内看到「已解锁」并读到对方答案（Realtime）。
4. 断网 → 恢复网络 → 首页与弹层自动补拉（不出现空白或旧日期）。
5. 长开 App 跨过 00:00 自动刷新（客户端已有上海午夜定时器）。
6. 往期问答翻页到底、按日期看一个月、点日格进详情、评论区可读可发。
7. 后台放置 10 分钟后回前台：不出现重复请求（可用抓包或调试日志确认）。
8. 关闭空间/退出成员场景：退出成员无法再读问答与评论。

## 19. 剩余风险

1. **Supabase Realtime 运行时未验证**：隔离环境只有 Postgres，WebSocket 投递、断网重连、双设备并发三项没有运行时证据，只有发布配置 + ACL + 代码层面证据。上线前建议在真机或 staging 做一次双端联调。
2. **生产未部署**：v033 尚未在任何生产/staging 库执行；本报告一切结论来自隔离库与本地测试。
3. **v032 与 v033 的发布顺序未锁死**：两者互不阻塞，但如果评论窗口先改了 `entry_comments` 结构，需再跑一次 `test_comments.sql`。
4. **题库内容质量只能人工抽检**：345 条题由 7 个并行子代理生成，已做机器校验（长度/分类/句式/重复/危险字符），但「是否足够温柔、是否有压迫感」需要产品人工过一遍。
5. **题库耗尽降级是「轮转」**：题库 365 条且一年一天一道，第 366 天开始按最久未使用复用；如果用户希望「一年后重新洗牌」，需要产品决策。
6. **`submit_daily_answer` 的「昨天」宽限保留**：这是 m00261 明确要求保留的兼容窗口，副作用是用户在 00:00 后仍可补昨天答案，但补答不会让历史日解锁（除非另一人也补）。
7. **历史分页每页 60 上限**：单页最多 60 天；一次翻 6 个月需 3 次请求，但没有总量上限。
8. **月份视图的未来月 clamp**：只能看当月及以前，不能预看下个月（设计如此）。
9. **客户端仍保留 `list_daily_qa_history` 兼容路径**：旧 RPC 会在新客户端里以「不支持分页」方式出现（仅当注入的仓库未实现新方法），生产实现已覆盖。
10. **文档与代码同源风险**：`docs/architecture/DATABASE.md` 已更新，但 `docs/architecture/ROADMAP.md` 等未同步（本轮按多窗口约束不动其它文档）。

## 20. 是否具备发布条件

- 代码与 SQL：**具备**（analyze 干净、662 个 Flutter 测试全绿、17/17 SQL 套件全绿、迁移幂等、回滚路径明确）。
- 生产发布：**需要审批 + 一次受控发布**（备份 → 校验 → 唯一迁移 v033 → 只读验证），并建议先做一次真机双端 Realtime 联调。
- 本文档不执行任何生产操作，等待发布审批。
