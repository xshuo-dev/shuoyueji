# 每日恋爱问答（Daily Love QA）现状审计

- 审计日期：2026-10-27
- 范围：`F:\Between-Us` 中现有「每日恋爱问答 / 往期问答」的 Flutter 代码、Supabase 迁移、RPC、RLS、Realtime、测试与交付文档。
- 方式：只读静态审计。未修改代码、未改生产 Supabase、未执行迁移、未改/删问答数据、未构建 APK、未提交 Git。
- 结论性质：以仓库代码和已提交迁移为证据；**生产实际数据/双端网络/Realtime payload 未做运行时复测**，相关项明确标为 NOT TESTED。生产题库数量来自迁移与交付记录，不是本次在线查询。

## 一、先回答你最关心的两句话

1. **题目不是 AI 生成的，也不是 Flutter 本地题库。** 题目来自 Supabase 的 `couple_question_bank`，由迁移一次性种入 20 条；当前没有 GPT / DeepSeek / Claude / 任何模型调用，也没有对应 Edge Function、endpoint 或触发链。详见 Q1、Q2。
2. **“我提交后，会先藏起来吗？”要分对象：**
   - **对自己不会隐藏**：提交后自己的答案仍显示在本端（`today_together_card.dart:408-413`）。
   - **对 TA 会隐藏**：对方在双方都答完前看不到你的答案，只看到“等 TA 写完，答案就一起打开”的提示。数据库层也拒绝提前读取（Q5、Q8）。
   - 因此这句提示只对“对方”成立，不是对自己隐藏。

## 二、10 个问题的结论摘要

| # | 问题 | 结论 | 一句话理由 |
|---|---|---|---|
| 1 | 题目来源 / 是否 AI | **PASS** | Supabase 迁移种入 20 条；无任何 AI SDK、模型、endpoint 或 QA Edge Function |
| 2 | 题量 / 日期确定性 / 重复 / 双方同题 | **PARTIAL** | 20 题、`hashtext(space+date)` 确定性；必然重复；“同一题”只在同一服务端 UTC 日期且客户端状态一致时成立 |
| 3 | 刷新时间 / 时区 / 未打开 / 跨时区 | **PARTIAL（有真实缺陷）** | 服务端按 UTC，北京实际 08:00 换题；无日界线定时器；跨时区可能答错日期 |
| 4 | 答案存储 / 可编辑 | **PARTIAL** | 存 Supabase `couple_daily_answers`；UI 无编辑入口，但解锁前服务端允许再次提交覆盖 |
| 5 | 解锁条件 | **PARTIAL** | 只数去重作者数 ≥2，不校验作者是否仍是当前两名活跃成员 |
| 6 | 解锁实时刷新 | **PARTIAL / NOT TESTED** | 只订阅答案等表，不订阅题目表；Realtime RLS/payload 未运行时验证 |
| 7 | 并发 / 重复 / 冲突 | **PARTIAL** | 唯一键 + upsert 防重复行；但存在未来日期预答、覆盖与刷新竞态 |
| 8 | UI 隐藏还是数据库保护 / API 提前读 | **PARTIAL** | 答案读取有 RLS + RPC 双重保护；但 `pick_daily_question` 缺成员校验，Realtime 未验证 |
| 9 | 解除关系后访问 / 保留 | **PARTIAL** | 正常解除后无访问；数据不删除；同两人复合会恢复旧问答；关闭空间可被硬删除 |
| 10 | 往期永久 / 日期浏览 / 分页 / 删除修改恢复 | **PARTIAL** | 数据长期保留；只显示最近 20（服务端最多 60），无日期浏览/分页/用户删除/恢复 |
| 11 | 性能：首页请求、启动、AI 成本、冗余请求 | **PARTIAL / 未测量** | 首页多 1 个 RPC；不在 `runApp` 前；无 AI 成本；提交后有重复刷新；无运行时延迟数据 |

状态说明：`PASS` 只表示该问题在内核代码/迁移层面符合预期；`PARTIAL` 表示有可用实现但存在明确缺口；`NOT TESTED` 表示本次只读审计不能证明运行时行为；`BLOCKED` 本次没有用于“完全无法判断”的主项。

## 三、威胁模型与信任边界

- **资产**：答案正文（可能包含私人内容）、答题日期、题目、情侣空间关系、是否已解锁。
- **参与者**：
  - A/B：当前活跃成员；
  - 已退出/历史成员：`couple_memberships.status='left'`；
  - 非成员/陌生人：有 Supabase Auth 账号但不在该空间；
  - 修改过的客户端：可绕过 Flutter UI，直接调 PostgREST/RPC；
  - 关闭空间调用者：知道一个已关闭空间 UUID 的任意登录用户。
- **信任边界**：
  1. Flutter UI 只负责展示，**不是**隐私边界；
  2. PostgREST → RLS → `SECURITY DEFINER` RPC 是真正边界；
  3. Realtime 是第三条读取路径，必须单独验证 RLS；
  4. 本机没有 QA 本地数据库/通知缓存，故本轮不涉及通知内容残留；答案只存在 Supabase。
- **核心隐私不变量**：对方答案只有在“双方都完成”后才可读；当前实现大体依赖 `count(distinct author_profile_id) >= 2`，但这个条件没有绑定“当前两名活跃成员”，是本次最重要的结构性弱点之一。

## 四、逐项审计

### Q1. 题目从哪里来？有没有调用 GPT/DeepSeek/Claude？

**结论：PASS（来源与无 AI 调用）；生产实时行数未在线查询。**

证据：

- 题库表定义与种子在 `supabase/migrations/20261024150000_v017_light_interactions.sql:309-337`：
  - `create table public.couple_question_bank`；
  - `insert into ... (prompt, sort_index) values` 共 20 条中文题目；
  - `on conflict (prompt) do nothing`。
- 迁移目录中没有后续再向 `couple_question_bank` 插入题目的迁移；仓库中也没有 Flutter 本地题目数组作为运行时题库。
- 全仓库检索 `openai|deepseek|anthropic|claude|gpt|chatgpt|gemini|llm|supabase.functions|invoke(`：只命中无关的账号注销/恢复邮箱 Edge Function、文档和测试；QA 代码没有模型 SDK、API endpoint、密钥读取或 `functions.invoke`。
- `docs/agent_handoff/PRODUCTION_RELEASE_20261024.md` 记录生产题库种子为 20 条；这是交付记录，不是本次在线查询。

**没有模型名/endpoint，因为根本没有 AI 调用。** 题目的“生成”只有两条路径：迁移种入 + `pick_daily_question` 按日期从题库选一条。不存在定时任务、Edge Function、Cron 或推送触发题目生成。

### Q2. 内置题库多少题？按日期选题是否确定性？会不会重复？双方是否始终同一题？

**结论：PARTIAL。**

- **数量：20 条**（`20261024150000_v017_light_interactions.sql:316-337`）。`couple_question_bank` 还有 `is_active` 过滤；迁移种入时均为可用题。生产若有人用 service role 手工改动，静态审计无法发现。
- **确定性选题**：`pick_daily_question` 在 `:438-491`：
  - 先查 `(couple_space_id, question_date)` 是否已有行；
  - 没有则 `v_offset := abs(hashtext(space::text || ':' || date::text)) % count(active bank)`，按 `sort_index` 取第 `v_offset` 条；
  - `insert ... on conflict do nothing` 后再查回。
  - 同一个空间 + 同一个服务端日期，一旦行存在，后续双方拿到同一行；并发首次调用也会因唯一键/on conflict 收敛到同一题。
  - `hashtext` 不是跨 PostgreSQL 大版本稳定承诺；但每日行落库后不会再重算，正常升级不会改变既有历史，只影响尚未生成的新日期。
- **会不会重复**：会。题库只有 20 条，选择只按 `% 20`，没有“最近 N 天不重复”或轮转状态。20 天窗口内必有重复（抽屉原理），实际还会更早出现重复；连续两天同一题的概率约 1/20。
- **双方是否始终同一题**：
  - **同一空间、同一 UTC 日期**：服务端数据是同一行，**是**。
  - **端到端**：不保证。客户端会把设备本地日期用于答题请求（Q3），一方可能请求到前一天；App 长时间不刷新时 `today` 也可能是旧日期。此时双方看到的题/答的日期可能不同。
  - 因此只能标 PARTIAL，不能说“始终”。

### Q3. 每天几点刷新？以北京/UTC/设备本地时区为准？App 未打开会更新吗？跨时区情侣会不同题吗？

**结论：PARTIAL，存在真实日期/时区缺陷。**

#### 服务端日期

所有“今天”都以 **UTC** 为准：

- `get_daily_question`：`v_today := timezone('utc', now())::date`，默认 `v_day := v_today`（`20261024150000_v017_light_interactions.sql:504-505`）；`v_day > v_today` 直接报 `question_date_in_future`（`:519-521`）。
- `get_today_together`：默认日期同样是 UTC（`:701`）。
- `list_daily_qa_history`：只取 `question_date < v_today`（UTC）（`:645`、`:675`）。
- `submit_daily_answer`：以 UTC 今天为基准，允许 ±1 天（`:577`、`:590`）。

**北京的实际换题时间：UTC 00:00 = 北京时间 08:00，不是本地 00:00。**

#### 客户端日期

- `lib/data/models/light_interactions.dart:222-227` 的 `lightInteractionDateKey` 返回**设备本地日历日期** `yyyy-MM-dd`。
- `lib/features/home/light_interactions_repository.dart:215-228` 打开答题弹层时调用 `get_daily_question`，未显式传日期时服务端按 UTC；但 `:235-252` 提交时用 `lightInteractionDateKey(questionDate)`，即本地日期字符串。

#### 北京凌晨的实际行为

- 北京时间 00:00–07:59，本地日期已经比 UTC 日期大 1 天。
- 首页 `get_today_together` 仍返回 UTC 的“昨天”题目；此时打开答题弹层，`fetchDailyQuestion` 发送本地日期，服务端判定 `question_date_in_future`，`fetchQuestion` 失败；界面保留旧题。
- 08:00 之后 UTC 日期追平，才可能显示“当天”题。
- **没有日界线定时器**：`LightInteractionsController` 没有在 08:00 自动 `load`；`HomeScreen.didChangeAppLifecycleState`（`home_screen.dart:94-99`）只刷新首页其他数据，**不刷新 light interactions**。
- 因此如果 App 从晚上一直开到第二天，即使过了 08:00，题目也可能仍是前一天的；只有以下情况会更新：
  - 用户下拉刷新：`HomeScreen` 的 `_onRefresh` 会调用 `_lightInteractions?.refresh()`（`home_screen.dart:489-493`）；
  - 收到 Realtime 的 miss/mood/answer 事件触发 force load；
  - 杀掉重开/重新进入能触发首次 `load` 的路径。
- “App 没打开时会自动更新吗”：**不会**。没有后台任务、推送、Cron；下次打开时由服务端按当时的 UTC 日期取题。

#### 跨时区情侣

- 服务端数据仍按 UTC 日期，所以同一绝对时间、同一空间下，服务端“今天”是一致的。
- 但两端本地日期不同，客户端的答题请求和展示会分叉：
  - UTC+8：本地凌晨到 08:00 前，客户端本地日期“超前”，请求被服务端拒绝，看到旧题。
  - UTC-7/-8 等负时区：当地傍晚时，服务端 UTC 已进入下一日；首页拿到的是“服务端的明天”，而答题弹层的 `fetchQuestion()` 发送本地日期（服务端的前一天）。服务端允许过去日期，于是**弹层显示/提交的是前一天，首页卡片却显示后一天**；`submitAnswer` 使用 `_question` 的日期，会把答案写到错误日期。
  - 这是本次审计中最严重的用户可见正确性问题，不只是“显示差一天”。
- 结论：**不能承诺跨时区双方始终看到同一题/答同一天**；需要服务端返回统一的 `server_today`/空间时区，并让客户端所有读写都用同一个日期。

#### 离线

- QA 没有本地缓存或离线答案队列。Miss 有 `PrefsPendingMissStore`（`light_interactions_controller.dart:48-79`），但 QA 没有类似机制。
- 冷启动离线：`get_today_together` 失败，题目为空/错误态；已加载到内存后断网，只能显示旧内存数据，提交失败，不会排队重试。
- Realtime 断线也不会补拉，除非用户手动刷新/重启。

### Q4. 答案存哪里？提交后能否修改？

**结论：PARTIAL。**

- 存储：Supabase 表 `public.couple_daily_answers`（`20261024150000_v017_light_interactions.sql:371-398`）：
  - `couple_space_id`、`question_date`、`question_id`、`author_profile_id`、`answer`、`submitted_at`、`updated_at`；
  - `answer` 长度 1–500，服务端 trim；
  - 唯一键 `(couple_space_id, question_date, author_profile_id)`。
- 不是设备本地数据库；没有 QA 的 SharedPreferences/SQLite 缓存。答案文本只存在服务端，UI 内存里展示。
- 提交走 `submit_daily_answer`（`:565-631`），客户端不直接 INSERT/UPDATE（表权限已 revoke，`:395-398`）。
- 修改：
  - **UI 没有编辑入口**：答完后卡片只展示自己的答案和等待 TA 的提示（`today_together_card.dart:408-413`），没有“修改答案”按钮。
  - **服务端允许修改**：解锁前再次调用 `submit_daily_answer` 会 upsert，覆盖 `answer` 和 `updated_at`（`:607-613`）；只有已解锁才用 `answers_already_unlocked` 拒绝（`:603-605`）。所以“UI 不可改”不等于“API 不可改”；修改过的客户端可以在解锁前改答案。
  - 解锁后 UI/API 都不应再改；但服务端只判断“当前是否已解锁”，没有历史版本或审计轨迹；`updated_at` 只保留最后一次。
- 删除：没有用户删除 RPC；表写权限 revoke；只能随空间硬删除级联删除（Q9/Q10）。

### Q5. 解锁条件是什么？双方都答完才解锁，还是另有条件？

**结论：PARTIAL。**

- 服务端函数 `daily_answers_unlocked(p_space,p_date)`（`:401-417`）：
  1. `auth.uid()` 必须存在（`:404-406`）；
  2. 调用者必须是该空间活跃成员（`is_active_couple_member`，`:408-410`）；
  3. 返回 `count(distinct author_profile_id) >= 2`（`:412-417`）。
- `get_daily_question` 和 `list_daily_qa_history` 都用这个函数决定是否返回 `partner_answer`；RLS 的 `couple_daily_answers_read_unlocked` 也用它（`:424-436`）。
- 因此“双方都答完”在**正常两人、当前成员**场景下成立：A、B 各一条，count=2，解锁。
- 但它**没有**验证“这两个不同作者就是当前两名活跃成员”，也没有排除历史/已退出成员。若同一空间/日期存在一个非当前成员的历史答案，count 可能被满足，进而提前解锁或让当前成员读到历史成员答案。正常双人空间通常不会同时存在第三人，但这是明确的结构性弱点，应按“防御性隐私不变量”处理（P1）。
- 另外：
  - `submit_daily_answer` 允许 UTC 昨天/明天 ±1（`:590`），未来日期可预答；不是“只能在当天答”。
  - 是否必须“同一道题”：答案是复合外键 `(couple_space_id, question_date, question_id)` 指向当天题（`:386-390`），同一日期只有一行题；所以正常路径同题。
  - 对方未加入空间时，首页卡片本身不显示（`home_screen.dart:130-149`、`:842-847` 仅 `memberCount>=2`），不会出现单方面解锁。

### Q6. 解锁后是否实时刷新？对方提交后本端如何知道？

**结论：PARTIAL / 运行时应标 NOT TESTED。**

- 代码订阅：`light_interactions_controller.dart:452-496` 只订阅：
  - `couple_misses`
  - `couple_moods`
  - `couple_daily_answers`
  - **没有订阅 `couple_daily_questions`**。
- 收到 answer 事件后走 `_spawnRealtimeRefresh`（`:517-526`）的 400ms 防抖，然后强制 `load`，重新拉 `get_today_together`。
- 迁移确实把 `couple_daily_answers`、`couple_daily_questions` 加入了 Realtime publication（`:762-794`），但客户端只用 answer 事件当“刷新信号”，不读取 payload。
- 所以正常在线、Realtime 连接正常时，对方提交后本端会刷新并解锁。
- 但：
  - **Realtime 是否按 RLS 过滤 payload 未做运行时验证**；这是 Q8 的隐私关键。
  - App 在后台/断网/Realtime 断开时不会推送、不会补拉；回到前台仅刷新首页其他数据，不刷新 QA（`home_screen.dart:94-99`），需手动下拉或重启。
  - 只订阅 answer 表并不等于题目日期会自动更新；跨日问题仍存在（Q3）。

### Q7. 双方同时提交、重复提交、网络重试会怎样？会不会冲突/重复？

**结论：PARTIAL。**

- 防重复行：`couple_daily_answers_day_key unique (couple_space_id, question_date, author_profile_id)`（`:383-390`），一个用户一天只有一行。
- `submit_daily_answer` 使用 `insert ... on conflict ... do update`（`:607-613`）：重复提交/网络重试是幂等“覆盖同一行”，不会产生两条答案。
- 双方同时提交：各自写自己的行；`daily_answers_unlocked` 在后续查询时按 count 判断，通常两边都写完后解锁。没有显式事务把“两次提交”锁在一起，但 unique + count 读模型能收敛。
- 冲突/竞态：
  - 解锁前覆盖：最后写入者生效；没有版本号/If-Match，两个设备同时改会丢前一次修改。
  - 提交和解锁竞态：`submit` 先查现有行是否已解锁（`:599-605`），再 upsert；如果另一人恰好在查询后提交并触发 count=2，理论上本端仍可能覆盖一次，但下一次提交会被 `answers_already_unlocked` 拒绝。没有行锁，属于低概率竞态。
  - 未来日期：`submit` 允许 UTC 明天（`:590`），配合 `pick_daily_question` 可预创建/预答未来题；若双方都这样做，可能在当天到来前就解锁。正常 UI 不会主动用未来日期，但这是 API 契约缺口。
  - UI 提交后：`submit` → `fetchQuestion` → 400ms 后强制 `load`；如果 Realtime 也触发一次 load，会造成重复 RPC，但不产生重复数据。

### Q8. UI 只是把答案藏起来，还是数据库层有保护？能否通过 API 提前读取？

**结论：PARTIAL。**

#### 数据库层确实有保护（静态 PASS 部分）

- 表 `couple_daily_answers` 已启用 RLS（`:395-398`），客户端直接写权限被 revoke；答案只能通过 `submit_daily_answer` 写入。
- SELECT 策略 `couple_daily_answers_read_unlocked`（`:424-436`）：
  - 自己的答案：`author_profile_id = auth.uid()` 可读；
  - 对方答案：只有 `daily_answers_unlocked(...)` 为 true 才可读。
- `get_daily_question` 只有在 count>=2 时才把 `partner_answer` 放进返回值（`:534-546`）；`list_daily_qa_history` 同样按 `daily_answers_unlocked` 决定是否带对方答案（`:655-680`）。
- 因此，**不使用 UI、直接用普通 authenticated REST 查 `couple_daily_answers` 的对方行，在未解锁时应被 RLS 拒绝**；直接调 `get_daily_question` 也拿不到对方答案。这是数据库保护，不是纯 UI 隐藏。

#### 但仍有关键缺口

1. **`pick_daily_question` 没有成员校验**（`:438-491`）：它是 `SECURITY DEFINER`，并且 `grant execute ... to authenticated`（`:489-491`）。任意登录用户只要知道一个空间 UUID，就能为任意日期创建/预创建每日题目行。它不返回答案，所以不是“提前读答案”，但会污染数据、制造未来行/无用行，属于写侧越权。应该只允许内部调用，或至少校验 `auth.uid()` + 活跃成员 + 合理日期。
2. **解锁条件没有绑定当前活跃作者**（Q5）：历史作者的行可能参与 count，导致 RLS/RPC 返回本不该返回的历史答案。
3. **Realtime**：
   - 迁移把 `couple_daily_answers` 加入 publication（`:762-794`），但本次**没有**用真实 JWT 验证 Supabase Realtime 是否按 RLS 过滤 `postgres_changes` 的 payload。
   - Flutter 只把事件当刷新信号，不显示 payload；但修改过的客户端可以直接订阅同一个 channel。若 Realtime 端未正确套用 SELECT 策略，未解锁的 partner answer 可能在事件 payload 中泄露。**必须做运行时验证后才能宣称 Realtime 隐私安全。**
4. **答案读取的 RLS 策略在解锁后是“整张表该日期所有答案”**，不是“只读当前伴侣”。在正常二人空间无第三人时等价；一旦有历史第三人行，就会扩大读取面。

### Q9. 解除关系后，双方还能访问旧问答吗？数据保留多久？

**结论：PARTIAL。**

- 正常解除：`approve_couple_space_exit`（`supabase/migrations/20260609090000_block_deleted_profiles_access.sql:570-589`）：
  - 把所有活跃 membership 置为 `left`、`left_at`；
  - 空间置为 `closed`、`closed_at`。
- `is_active_couple_member`（同文件 `:123-153`）随后为 false；RLS/RPC 都要求活跃成员，因此**正常解除后双方都不能再通过 API/RLS 读旧问答**。
- 数据没有在解除时删除；`couple_daily_questions/answers` 行保留在关闭空间中，**没有自动 TTL/过期清理**。
- 同两人复合：`accept_couple_invite`（`20260612120000_space_recovery_and_cleanup.sql:198-268`）会重新激活旧 closed space 和双方 membership，**旧问答历史随之恢复可见**。这是“保留历史”的设计，但用户可能预期解除即隔离/删除，属于产品语义需要明确说明的隐私点。
- 新伴侣：使用新空间；旧的 closed space 不再可访问，除非又是同两人复合。
- 硬删除：`delete_closed_space`（`20260612120000_space_recovery_and_cleanup.sql:15-58`）最后删除 `couple_spaces`，QA 通过 FK `on delete cascade` 被删除。问题在于：
  - 该函数只检查 `status='closed'`（`:21-30`），**不检查调用者是否该空间成员**；
  - 却 `grant execute ... to authenticated`（`:56-58`）。
  - 因此任意登录用户只要知道一个 closed space UUID，就能删除该空间的所有数据（包括 QA）。这是跨功能的 P1 风险；虽然不在“问答 UI”里，但直接影响问答数据保留。
- 账号注销：当前未发现 QA 单独的账号注销清理路径；空间/成员关系仍是前提，未做运行时验证。

### Q10. 往期问答是否永久保留？能否按日期浏览/分页？能否删除/修改/恢复？

**结论：PARTIAL。**

- 保留：没有用户删除/过期任务；正常解除后关闭空间仍保留，直到硬删除或同两人复合。严格说不是“永久保证”，而是“无自动过期、无用户删除入口、随空间生命周期存在”。
- 读取：`list_daily_qa_history`（`:633-687`）：
  - 只返回 `question_date < UTC today`；
  - 默认 `p_limit=20`，服务端 clamp 1–60（`:643-646`）；
  - `order by question_date desc`（`:675-677`）；
  - 没有 offset/cursor，没有日期参数，没有“加载更多”。
- UI：`today_together_card.dart:793-874` 是一个列表，`loadHistory()` 默认 20（`:99-115`、`light_interactions_controller.dart:385-396`）；没有分页、没有日期选择器。
- 修改：只能改答案，且仅解锁前（Q4/Q5）；题目行没有用户更新入口；`couple_daily_questions` 的直接写权限被 revoke（`:350-369`）。
- 删除：没有用户删除 RPC；没有软删除标记；删除只可能随空间硬删除级联发生。
- 恢复：没有“恢复已删除问答”的入口；关闭空间复合会恢复整个空间的可见性，但不是单条恢复。
- “往期”缺日：如果某天双方都没打开 App，`get_daily_question` 没有被调用，通常不会生成该日 `couple_daily_questions` 行；历史列表就没有这一天。不是“每天自动预生成 365 天”。

## 五、权限矩阵（静态，基于迁移）

| 对象/操作 | anon | 登录非成员 | 当前活跃成员（自己） | 当前活跃成员（对方） | 已退出成员 | 备注 |
|---|---|---|---|---|---|---|
| `couple_question_bank` SELECT | 无 | 无 | 有（active 题） | 有（active 题） | 无 | `:339-348` |
| `couple_daily_questions` SELECT | 无 | 无 | 有 | 有 | 无 | 仅活跃成员 |
| `couple_daily_questions` INSERT/UPDATE/DELETE | 无 | 无 | 无 | 无 | 无 | 直接写 revoke；但 `pick_daily_question` definer 绕过 |
| `couple_daily_answers` SELECT 自己 | 无 | 无 | 有 | — | 无 | `:424-436` |
| `couple_daily_answers` SELECT 对方（未解锁） | 无 | 无 | 无 | 无 | 无 | RLS 拒绝 |
| `couple_daily_answers` SELECT 对方（已解锁） | 无 | 无 | 有 | 有 | 无 | 依赖 unlock |
| `couple_daily_answers` INSERT/UPDATE/DELETE | 无 | 无 | 无 | 无 | 无 | 直接写 revoke；只能 RPC |
| `get_daily_question` | 无 | 拒绝 | 有 | 有 | 无 | 服务端校验活跃成员 |
| `submit_daily_answer` | 无 | 拒绝 | 有 | 有 | 无 | 服务端校验活跃成员 |
| `get_today_together` | 无 | 拒绝 | 有 | 有 | 无 | 服务端校验活跃成员 |
| `list_daily_qa_history` | 无 | 拒绝 | 有 | 有 | 无 | 服务端校验活跃成员 |
| `daily_answers_unlocked` | 无 | 可调用但 false | 有（true/false） | 有 | false | 只校验当前调用者活跃；计数作者未过滤 |
| `pick_daily_question` | 无 | **有（越权写）** | 有 | 有 | **有** | **无 auth/成员校验** |
| `delete_closed_space` | 无 | **有（任意 closed 空间）** | 有 | 有 | 有 | 仅检查 closed，不检查成员 |
| Realtime `couple_daily_answers` | 无 | 无 | 应被 RLS 过滤 | 未解锁应被过滤 | 无 | **未运行时验证** |

## 六、性能与启动影响

### 首页请求

- 只有已配对（`memberCount >= 2`）才创建 `LightInteractionsController` 并 `load`（`home_screen.dart:130-149`）；单人/无空间不加载。
- 首次 `load` 调一次 `get_today_together` RPC（`light_interactions_controller.dart:139-177`）。该 RPC 内部调用 `get_daily_question`，并可能首次插入当天的 `couple_daily_questions` 行；还查询 miss/mood 汇总。数据库侧是一条客户端往返，服务端内部有多条 SQL。
- 同时建立一个 Realtime channel，订阅 4 张表（miss/mood/answers）。不是每次刷新都重建，但会增加一条长连接订阅。

### 打开答题/提交/历史

- 打开答题弹层：`fetchQuestion()` 一次 RPC（`today_together_card.dart:81-97`）。
- 提交：`submit_daily_answer` 一次 → 客户端再 `fetchQuestion(question.date)` 一次 → 400ms 后强制 `load` 一次（`light_interactions_controller.dart:350-383`）。若对方也在提交/Realtime 事件到达，还可能再触发一次 400ms 防抖内的 load。**正常一次提交最多产生 3 次左右的读/写请求**，存在可合并空间。
- 打开往期：一次 `list_daily_qa_history`；没有本地缓存，重复打开会重复拉。
- 历史 RPC 内部对每一行调用 `daily_answers_unlocked`（`:655-680`），RLS 读答案时也会逐行调用策略函数；最多 20/60 行，属于小数据量 N+1，当前规模可接受，但扩展后应改为一次 join/聚合。

### 对“~5 秒启动”的影响

- QA 不在 `main()`、`bootstrap()`、`runApp()` 之前；`HomeScreen` 中是在 didChangeDependencies 后创建 controller，并用 microtask 启动 `load`，没有 `await` 阻塞首帧（`home_screen.dart:130-149`；`light_interactions_controller.dart:139-177`）。
- 因此从静态调用链看，**QA 不是原生启动画面停留 5 秒的直接原因**，也不会阻塞 Flutter 首帧；它最多在首页出现后增加一个网络 RPC 和卡片更新延迟。
- 但本次没有测首页首帧/网络延迟，不能给出“对启动耗时影响 X ms”的结论；既有启动诊断是另一条工作，不应把两者混为一谈。相关项标记 **NOT TESTED**。
- AI token 成本：**0**，没有模型调用。
- 冗余点：
  - 提交后 `fetchQuestion` + 强制 `load` 重复；
  - Realtime 事件与主动刷新可能重叠（有 400ms 防抖，但不能完全去重）；
  - 历史无分页/缓存；
  - `get_today_together` 首次可能写题目行，首次请求比后续略重。

## 七、建议（本轮只给建议，不实施）

### P0：先修复，否则不能宣称“每日问答在跨时区正确”

1. **统一日期/时区契约**
   - 不要再用“服务端 UTC 日期 + 客户端本地日期”混用。
   - 由服务端返回 `server_today`（或空间时区下的 today）；客户端 `fetchQuestion`、`submit`、历史、UI 日期全部只用这个值。
   - 明确产品时区：中国用户建议 `Asia/Shanghai`（或给空间配置时区），不要依赖设备时区；跨时区时显示“按空间时区换题”。
   - 增加日界线定时器/前台恢复刷新，确保 App 长开时自动换题；`today.dailyQuestion` 与 `_question` 的优先级要统一，避免旧 `today` 覆盖新题。
   - 修复负时区“首页显示今天、弹层显示昨天”的分叉；所有写路径必须使用服务端返回的题目日期。
2. **修复 `pick_daily_question` 越权**
   - 从 `authenticated` revoke 直接执行；改为内部 helper（只由 `get_daily_question`/`submit_daily_answer` 的 definer 调用）。
   - 若必须暴露，至少校验 `auth.uid()`、`is_active_couple_member(p_space)`，并限制日期窗口（例如只允许 today ±1，不能任意未来）。

### P1：隐私/数据完整性

3. **解锁只认当前两名活跃成员**
   - `daily_answers_unlocked` 应基于当前 `couple_memberships` 的 active partner 集合计数，而不是任意 distinct author。
   - RLS 的解锁分支限制为“自己 + 当前活跃伴侣”的行，避免历史第三人答案被读出。
4. **Realtime 隐私运行时验证**
   - 用真实 JWT 测试：未解锁时 partner answer 是否出现在 `postgres_changes` payload；已退出成员是否收不到；非成员是否收不到。
   - 如果 Supabase Realtime 的 RLS 过滤不能保证，改用“只广播刷新信号/只订阅题目状态”或关闭 answers 的 publication；不能只依赖客户端不读 payload。
5. **`delete_closed_space` 授权**
   - 仅允许该空间成员或 service role 调用；不要只凭 closed 状态 + authenticated。
   - 同时明确关闭空间保留策略：解除后是否保留、保留多久、复合是否恢复、是否提供删除/导出入口。当前“无自动清理 + 同两人复合恢复”需要产品明确告知用户。
6. **修复提交后 stale `today`**
   - `submitAnswer` 后用返回/重新拉到的 question 同步更新 `_today.dailyQuestion`，或让卡片优先使用 `controller.question` 当日期匹配；不要出现已提交但仍显示“去回答”，或卡片旧题/弹层新题的分叉。
7. **未来日期/早期解锁**
   - `submit_daily_answer` 的 ±1 天窗口与 `get_daily_question` 的未来拒绝不一致；建议提交也禁止未来日期，或产品明确允许补答昨天但禁止预答明天。

### P2：体验/性能/测试

8. **往期问答分页/日期浏览**：增加 cursor/date 查询；服务端 60 上限不能替代分页；UI 加“加载更多”或日期选择。
9. **题库重复**：20 条固定题库必然重复；可扩充题库、加入最近 N 天不重复的轮转/排除逻辑。注意这会把“纯哈希确定性”变成“带状态选题”，需同时保证双方一致和可恢复。
10. **减少冗余请求**：提交后复用 `submit` 返回或一次 `get_today_together`；Realtime 事件与主动刷新去重；历史缓存；避免每次打开弹层都无条件 `fetchQuestion`。
11. **测试**：当前只覆盖模型解析/失败映射和 fake repository 的 UI（`test/light_interactions_test.dart`、`test/today_together_test.dart`），没有：
    - 北京时间 00:00/08:00、UTC 多时区、负时区；
    - 跨日长开 App、前台恢复；
    - 非成员/已退出成员 RLS、`pick` 越权；
    - Realtime payload/RLS；
    - 并发提交/解锁竞态；
    - 历史分页/边界。
12. **明确自有答案可见性**：产品如果希望“提交后自己也先隐藏”，当前实现不满足；如果只是“对 TA 隐藏”，当前文案应改为更明确的对象，避免误解。这个属于 UX 语义，不是安全漏洞。

## 八、证据索引

- 迁移/数据库：
  - `supabase/migrations/20261024150000_v017_light_interactions.sql:309-337` 题库/20 条种子
  - 同文件 `:339-348` 题库 RLS
  - 同文件 `:350-369` 每日题 RLS/权限
  - 同文件 `:371-436` 答案表、RLS、`daily_answers_unlocked`
  - 同文件 `:438-491` `pick_daily_question`
  - 同文件 `:493-563` `get_daily_question`
  - 同文件 `:565-631` `submit_daily_answer`
  - 同文件 `:633-687` `list_daily_qa_history`
  - 同文件 `:690-756` `get_today_together`
  - 同文件 `:762-794` Realtime publication
  - `supabase/migrations/20260609090000_block_deleted_profiles_access.sql:123-153`、`:570-589` 活跃成员与解除关系
  - `supabase/migrations/20260612120000_space_recovery_and_cleanup.sql:15-58` 关闭空间硬删除
  - 同文件 `:198-268` 同两人复合恢复旧空间
- Flutter：
  - `lib/data/models/light_interactions.dart:109-157`、`:222-227`
  - `lib/features/home/light_interactions_repository.dart:215-273`
  - `lib/features/home/light_interactions_controller.dart:139-177`、`:332-396`、`:452-526`
  - `lib/features/home/home_screen.dart:94-99`、`:130-159`、`:489-493`、`:842-847`
  - `lib/features/home/today_together_card.dart:81-115`、`:137`、`:334-437`、`:793-874`
- 测试：
  - `test/light_interactions_test.dart`
  - `test/today_together_test.dart`
- 交付记录：
  - `docs/agent_handoff/PRODUCTION_RELEASE_20261024.md`（生产题库种子 20）

## 九、审计边界与残留风险

- 未连接生产数据库执行 SELECT，未验证生产实际 `couple_question_bank` 行数/RLS 定义是否与仓库迁移完全一致；以迁移和交付记录为准。
- 未用真实用户 JWT 调用 PostgREST/RPC，未做 Realtime 订阅；Q6/Q8 的运行时结论需补测。
- 未在真机/双端验证时区与日界线行为；Q3 的跨时区结论基于服务端 UTC 与客户端本地日期的静态代码推导。
- 未对通知/Android 本地缓存做本功能专项检查；QA 没有通知/缓存副本，故本轮不涉及“通知残留答案”。
- 本次没有修改任何代码或数据库；以上 P0/P1/P2 均未实施，等待批准后再进入实现/迁移/测试阶段。
