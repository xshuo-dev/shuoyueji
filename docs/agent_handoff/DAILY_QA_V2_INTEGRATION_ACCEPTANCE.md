# 每日恋爱问答 V2.0 集成验收报告

- 验收对象：仓库 `F:\Between-Us`，每日问答 V2.0（v031 P0 → v032 评论 → v033 V2.0 三笔迁移 + Flutter 客户端改造）
- 验收执行时间：2026-10-28 12:52 → 13:20（Asia/Shanghai）
- 验收性质：集成验收（不新增功能、不重构 UI），只验证与评论功能的协同、迁移顺序依赖、双人实时行为
- 结论摘要：**通过（ACCEPTED WITH CONDITIONS）**。SQL 与接口层 77 项真机 E2E 全绿（真实 JWT + 真实 Realtime WebSocket），隔离 Postgres 双库 17/17 套件全绿，Flutter `analyze` 干净 + `test -j 1` 662 项全绿；**生产与真机双端未验证，标注为 NOT TESTED**。
- 生产侧影响：**零**。本次验收未连接生产项目 `jkkwbguoslsndjepcrlw`，未执行任何生产迁移、生产查询或生产写入。

---

## 1. 结论

### 1.1 验收领域总览

| # | 验收领域 | 结论 | 证据位置 |
| --- | --- | --- | --- |
| 1 | 迁移顺序与依赖检查（v031→v032→v033） | **PASS** | §3 |
| 2 | 数据完整性（题库 365 / 原 20 题 / 历史问答·答案·评论） | **PASS** | §4 |
| 3 | 用户主流程（接口与组件层） | **PASS**（真机未验 → PARTIAL） | §5 |
| 4 | 双人兼容 E2E（真实 JWT + 真实 Realtime） | **PASS** | §6 |
| 5 | 日期与跨日 | **PASS**（客户端长开跨日 → PARTIAL） | §7 |
| 6 | 性能（客户端请求次数） | **PASS**（服务端时延 NOT TESTED） | §8 |
| 7 | 安全与权限矩阵 | **PASS** | §9 |
| 8 | 代码质量（analyze / test） | **PASS** | §10 |
| 9 | 前端运行质量（订阅/监听器/Stream/setState） | **PARTIAL**（静态审计 + 组件测试，无真机长跑） | §10.3 |
| 10 | 生产环境行为 | **NOT TESTED**（本次禁止生产操作） | §11 |

### 1.2 一句话结论

v033 与 v032、v031 三者**不冲突、可叠加、无数据丢失**；解锁隐私与 Realtime 通道收窄在真实网关（PostgREST + Realtime + RLS）上被验证为有效；客户端 V2 改造把提交路径的 RPC 次数从 3 降到 1 且未破坏双人实时性。**剩余风险集中在未验证域（生产、真机、服务端压测），不在已测代码路径。**

---

## 2. 环境

### 2.1 生产（只读认知，本次未触碰）

| 项 | 值 |
| --- | --- |
| Project ID | `jkkwbguoslsndjepcrlw` |
| 截至 P0 发布（2026-10-27 23:28 +08:00）的 ledger | 44 行，最新 `20261027120000`（v031） |
| 本次新增到生产的迁移 | **无** |

> v031 已在 2026-10-27 受控发布到生产（见 `DAILY_QA_P0_PRODUCTION_RELEASE.md`）。v032、v033 **未进入生产**。

### 2.2 本地真实 Supabase 栈（本次 E2E 主环境）

`supabase start` 一整套容器（`*_between_us`）：

| 组件 | 版本 / 端口 | 用途 |
| --- | --- | --- |
| `supabase_kong_between_us` | API `http://127.0.0.1:54321` | 统一网关 |
| `supabase_db_between_us` | PostgreSQL 17.11，端口 `54322` | 数据库 |
| `supabase_rest_between_us` | PostgREST v16.4 | 真实 REST/RPC 通道 |
| `supabase_realtime_between_us` | Realtime v2.143.4（healthy） | **真实 WebSocket 服务** |
| `supabase_auth_between_us` | GoTrue v2.197.0 | 真实用户与 JWT |
| `supabase_studio_between_us` | 端口 `54323` | 观测 |

- 本地 JWT secret：`super-secret-jwt-token-with-at-least-32-characters-long`（本地栈默认值，非生产）
- anon / service_role key：取自 `supabase status --output json`
- 迁移状态：应用前 ledger **45 行**（最新 `20261028120000`，v031+v032 已就绪，46 个本地迁移文件只剩 v033 未应用）→ 应用后 **46 行**（最新 `20261029000000`）

### 2.3 隔离 Postgres 双库（迁移矩阵验证）

容器 `qa-v2-test`（镜像 `public.ecr.aws/supabase/postgres:17.11.0.003`，端口 `55441`），两库均从 **P0 生产备份**（`public_schema.sql` + `public_data.sql`，SHA-256 `d7be75ed…` / `9fd8d9a7…`）还原后叠加迁移：

| 库 | 迁移路径 | 目的 |
| --- | --- | --- |
| `qa_nov032` | 备份 → v031 → **v033**（跳过 v032） | 证明 v033 不硬依赖 v032 |
| `qa_with032` | 备份 → v031 → v032 → **v033** | 证明三笔顺序叠加、评论能力共存 |

### 2.4 迁移指纹

| 迁移 | 大小 | SHA-256 |
| --- | --- | --- |
| `supabase/migrations/20261027120000_v031_daily_qa_p0_hardening.sql` | 15 287 B | `1b9e41266ddc5f4b42f16116417680cf7540fc538fcd2abdb6ebcd830afba1e4` |
| `supabase/migrations/20261028120000_v032_daily_qa_comments.sql` | — | `d7129d5fc7a83d01e91738316f75352674a7d2bf1003129d0fc8eb6c7e4b1d9e` |
| `supabase/migrations/20261029000000_v033_daily_qa_v2.sql` | 72 925 B / 1 486 行 | `baf1e3a1665d3dcc5ac9054e641fb0b6122dbf5f8f972724a22538c1f66dfa8b` |

---

## 3. 迁移顺序与依赖检查

### 3.1 实际应用证据

| 环境 | 命令 | 输出 |
| --- | --- | --- |
| 本地真实栈 | `supabase migration up --local` | `Applying migration 20261029000000_v033_daily_qa_v2.sql...` → `Local database is up to date.` |
| `qa_nov032` | psql 逐文件 `-v ON_ERROR_STOP=1` | `shim/schema/data → v031 → v033` 全部 exit 0 |
| `qa_with032` | 同上 | `… → v031 → v032 → v033` 全部 exit 0 |
| 幂等 | 重复应用 v033 ×2 | `ok=True`，counts 保持 365 |

### 3.2 对象签名冲突检查：PASS

- **v033 不含任何 `drop function`**（全文件 grep 为零），只使用 `create or replace function` 与 `create table if not exists`。
- v033 重定义的 6 个函数与 v031 的签名逐一相同：`get_daily_question(uuid, date)`、`submit_daily_answer(uuid, date, text)`、`get_today_together(uuid, date)`、`pick_daily_question(uuid, date)`、`list_daily_qa_history(uuid, integer)`、`daily_answers_unlocked(uuid, date)`；不存在「同参数列表不同返回类型」的重载冲突。
- v033 新增对象均为新名字：表 `couple_qa_events`，函数 `emit_couple_qa_event`、`qa_candidate_question`、`qa_entry_comments_available`、`list_daily_qa_history_page`、`get_daily_qa_day`、`list_daily_qa_month`。→ 与 v032 无交集。
- 真实栈应用后计数：public 函数 **79**、策略 **47**、表 **26**、触发器 **30**（与 v033 新增对象数量吻合，无意外替换）。

### 3.3 v032 → v033：评论能力不被破坏：PASS

| 检查 | 结果 | 证据 |
| --- | --- | --- |
| v033 是否改写评论表结构 | 否 | v033 只在 `qa_entry_comments_available()` 守护后用动态 SQL 读取 `entry_comments`（`:1067`、`:1224`、`:1347`） |
| 解锁日可发评论 / 可回复 | PASS | E2E `E1` 201、`E2` 201、`E3` rows=2 |
| 锁定日评论被拒 | PASS | `E6` 403 `daily_qa_comments_locked` |
| 软删除占位与回复保留 | PASS | `E4` body=`[deleted]`、`E5` rows=2 |
| 评论实时（新评论 / 软删 / 重连） | PASS | `F2`、`F3`、`F4` |
| 往期日期评论关联不丢 | PASS | `G12`、`G13`（history=1 detail=1） |
| 评论数聚合进历史与单日视图 | PASS | v032 环境下 `G5b` comments=0→`G13` history=1；`G7` comments=2 |

> 无 v032 的库（`qa_nov032`）上 v033 也能安装并全绿，说明两者的耦合是**可选的**：没有 `entry_comments.question_date` 时，评论数字段恒为 0/false，客户端无需分支。

### 3.4 v031 → v032 / v031 → v033：依赖方向：PASS

- **v031 → v032 有语义依赖**：v032 的触发器与策略在第 47 / 61 / 110 行调用 `daily_answers_unlocked(...)`，该函数由 v031 重写为「两名活跃成员」语义。若缺 v031，v032 引用仍可解析（函数是 v017 时代的旧版），但解锁判定会退化为旧漏洞语义 → **顺序不可颠倒**。
- **v031 → v033 是硬前置**：v033 **不定义** `qa_today()`，其 5 个函数（`get_daily_question`、`submit_daily_answer`、`list_daily_qa_history_page`、`get_daily_qa_day`、`list_daily_qa_month`、`get_today_together`）全部调用 `public.qa_today()`。缺 v031 时 v033 的 `create or replace function` 会在创建期通过，但首次调用即报 `function public.qa_today() does not exist`。
- 依赖顺序结论：**`v031 → (v032 可选) → v033`**，与 V2 交付报告 §16 一致。

### 3.5 迁移历史登记

| 检查 | 结果 |
| --- | --- |
| ledger 行数 = 本地迁移文件数 | PASS（`I1`：46 = 46） |
| 最新已应用迁移 = v033 | PASS（`I2`：`20261029000000`） |
| 无更新的迁移被意外应用 | PASS（`I1b`：extra=[]） |
| 重复应用 v033 结果一致 | PASS（隔离双库各 1 次，bank 仍 365） |

---

## 4. 数据完整性

### 4.1 v033 应用前后对比（本地真实栈）

| 对象 | 应用前 | 应用后 | 判定 |
| --- | --- | --- | --- |
| `couple_question_bank` | 20 | **365** | 符合设计（扩充，不删旧） |
| `couple_daily_questions` | 1 | 1 | 不变 |
| `couple_daily_answers` | 2 | 2 | 不变 |
| `entry_comments` | 9 | 9 | 不变（v032 结构未动） |
| `auth.users` | 5 | 5 | 不变 |
| `schema_migrations` | 45 | 46 | +v033 |

### 4.2 题库结构核验（365）

| 断言 | 实测 |
| --- | --- |
| active 题数 | 365（`I3`、`test_01` 10 checks） |
| prompt 唯一 | 365 distinct |
| sort_index 唯一且连续 | 365 distinct，1..365 |
| `category` 非空 | 0 行 null |
| 分类分布 | 甜蜜日常 70 / 深入了解 65 / 恋爱回忆 55 / 共同未来 55 / 趣味脑洞 50 / 情感表达 45 / 生活习惯 25 = **365** |
| `difficulty` 合法 | 全部 ∈ {1,2,3} |
| 原始 20 题（prompt + sort_index）逐条比对 | **零偏差**（仅补 `category`/`difficulty`） |

### 4.3 历史数据未被改写

- 唯一一条历史题目完好：`question_date = 2026-10-24`，`question_id = 5007a16c-adc7-4d0d-beea-af9c7916e610`，prompt「最近你为我们的未来悄悄做了什么准备？」（属原 20 题之一），其 2 条答案行保持不变。
- 历史解锁语义保持：`list_daily_qa_history_page` 沿用「只列往期（`question_date < server_today`）」的既有语义（`G5`），当天由首页卡片承担。
- 未解锁答案仍受保护：`G6`（locked day `partner_answer=null`）、`G8`（`get_daily_qa_day` 对锁定日不伪造）、`C3`/`C9`（锁定态直查表 0 行）。

### 4.4 测试数据零残留

E2E 以 `E2E-QA-<run>` 前缀创建用户/空间/评论/事件，结束（含崩溃路径）自动 `purgeE2E()`：

- 测试前快照：`bank=365 questions=1 answers=2 comments=9 users=5 migrations=46`
- 测试后快照：`bank=365 questions=1 answers=2 comments=9 users=5 migrations=46`（`J1` PASS）

---

## 5. 用户流程验收

证据列说明：**接口**＝真实 PostgREST/RPC 调用的 E2E 断言；**组件**＝Flutter widget/单元测试；**界面**＝静态代码审计。

| # | 步骤 | 期望 | 实际 | 证据 | 结论 |
| --- | --- | --- | --- | --- | --- |
| 1 | 首页显示当天题目 | 返回当天题目 + `server_today` | `200`，`prompt=在你心里，我们最珍贵的东西是什么？…`，`server_today=2026-10-28` | 接口 `B4`；组件 `test/today_together_test.dart`（662 套件内） | PASS |
| 2 | 提交答案 | 成功、`answered_count=1`、未解锁 | `unlocked=false count=1 stale=false` | 接口 `C1`；组件 `daily_qa_v2_test`「submit keeps request count 1」 | PASS |
| 3 | A 先答，B 看不到 A 的答案 | `partner_answer=null`，直查答案表 0 行 | `partner_answer=null unlocked=false`；`rows=0` | 接口 `C2`、`C3`；SQL `test_03`（21 checks） | PASS |
| 4 | B 作答后自动解锁 | `unlocked=true count=2`，WebSocket 主动通知 | `C4`；A/B 均收到 `couple_qa_events` 载荷；`answers_unlocked` 事件 | 接口 `C4`、`D3`、`D4`、`D9` | PASS |
| 5 | 双方答案可见 | 解锁后互见答案；锁定态不回传 | `C5`（`my=…partner=A 的答案：…`）、`C6`；`C8` 解锁后直查 2 行 | 接口 `C5`、`C6`、`C8` | PASS |
| 6 | 发表评论 | 解锁日可评论 | `201` | 接口 `E1`；组件 `test/daily_qa_comments_test.dart`（662 套件内） | PASS |
| 7 | 对方回复 | 回复成功且双方可见 | `201`，`rows=2`；实时收到 | 接口 `E2`、`E3`、`F2` | PASS |
| 8 | 删除自己评论 | 软删除占位 `[deleted]`，回复保留 | `200` `body="[deleted]"`，`rows=2`；实时收到更新 | 接口 `E4`、`E5`、`F3` | PASS |
| 9 | 查看往期问答 | 游标分页、无重复、无遗漏、锁定日不泄漏 | 第 1 页 `2026-10-27,2026-10-26` + cursor；第 2 页 `2026-10-25,2026-10-24`；`G6` 锁定日 `partner=null` | 接口 `G1`–`G6`；组件 `test/daily_qa_history_screen_test.dart`（3 项） | PASS |
| 10 | 按日期查看 | 单日详情 + 月份标记 + 未来月 clamp + 点日进详情 | `G7` unlocked+comments=2；`G9` 当天 `unlocked:true,my_answered:true,has_comments:true,comment_count:2`；`G10` 未来月→`2026-10-01`；组件测试覆盖日格点开详情 | 接口 `G7`–`G11`；组件 history screen 测试 | PASS |

> 步骤 1–10 的**接口与组件层**全部通过；**真机（Android/iOS 实机，双端）**未执行，因此整体在 UI 上标注 PARTIAL（见 §11）。

### 5.1 失败路径（同样属于流程的一部分）

| 场景 | 期望 | 实际 | 证据 |
| --- | --- | --- | --- |
| 未解锁时重复提交（伴侣未答） | 允许 upsert 覆盖（当天未解锁） | 通过；解锁后则 `answers_already_unlocked` | `C7`（`P0001`）、`test_03` |
| 锁定日评论 | 拒绝 | `42501 daily_qa_comments_locked` | `E6` |
| 未来日期读取 | 拒绝 | `22023 question_date_in_future` | `H1` |
| 两天前提交 | 拒绝（窗口 `today-1..today`） | `22023 answer_date_out_of_window` | `H2` |
| 空白 / 501 字答案 | 拒绝 | `22001 invalid_answer_length` | `H3`、`H4` |
| 已关闭空间 | 拒绝且**不删数据** | 题目/历史/月份 403；`answers=8`、`live_comments=3` 保持 | `K1`、`K2`、`K3` |

---

## 6. 双人兼容 E2E（真实 JWT + 真实 Realtime WebSocket）

### 6.1 测试方法

脚本 `F:\Between-Us-QA-V2-Work\harness\e2e\acceptance.mjs`（794 行，Node v24，使用全局 `fetch` 与 `WebSocket`）：

- 通过 GoTrue admin API 创建 3 个真实用户（A 空间创建者、B 伴侣、C 非成员），用本地 JWT secret 手签 HS256 token（`sub` = 真实用户 id，`role=authenticated`）。
- 所有业务调用走真实网关：`POST http://127.0.0.1:54321/rest/v1/rpc/<fn>`，携带 `Authorization: Bearer <jwt>` → 真实 PostgREST + RLS。
- Realtime 走真实 WebSocket：`ws://127.0.0.1:54321/realtime/v1/websocket?apikey=<anon>&vsn=1.0.0`，Phoenix `phx_join` + `postgres_changes`，验证 RLS 在 WebSocket 层同样生效。
- 断言总数 **77**，结果 **77/77 PASS，0 FAIL**（`RESULT=PASS`，日志见 §附录 A）。

### 6.2 逐条对照

| 要求 | 结果 | 证据 |
| --- | --- | --- |
| A 未答时 B 不可读 | PASS | `C2` `partner_answer=null`；`C3` 直查 0 行 |
| B 答后自动解锁（无需刷新） | PASS | `D3`/`D4` 双方收到 `couple_qa_events` INSERT；`D9` 出现 `answers_unlocked` 事件；`D6` 昨日的解锁也生效 |
| 非成员不可读、不可订阅 | PASS | `B7` 403；`C9` 0 行；`D5` 0 事件；`D8` 0 事件；`E7`/`E8` 评论侧同样拒绝；`G11` 月份视图 403 |
| 退出成员失权 | PASS | `L1` 一方 `left` 后双方 403（余下 1 名活跃成员不构成情侣空间）；`L2` 恢复 active 后立刻恢复 `unlocked=true`；SQL `test_03` 覆盖「left 成员的游离答案不计入解锁、伴侣看不到其内容」 |
| 断线重连恢复 | PASS | `F4` 重连后 `rejoin=true` 且继续收到评论事件 |
| 重复事件不重复插入 | PASS | `M2` 4 次并发提交 upsert 成 **1 行**；`I6` 单个解锁只产生 **1** 条 `answers_unlocked`、每次提交各 1 条 `answer_submitted`；客户端另有 400ms 防抖（§10.3） |
| 双设备并发不破坏 | PASS | `M1` 6 个并发读收敛到 **1 行**题目且返回同一 `question_id`；`M2` 并发写不产生多行；`M3` 伴侣随后提交解锁 `unlocked=true count=2` |
| Realtime 不广播未解锁答案 | PASS | `D7` `couple_daily_answers` 已无任何广播（events=0）；`I5` publication 中只剩 `couple_qa_events` |

### 6.3 Realtime 载荷实际内容（收窄后）

`couple_qa_events` 的 INSERT 载荷只包含：`id`、`couple_space_id`、`question_date`、`kind`（`question_issued` / `answer_submitted` / `answers_unlocked`）、`actor_profile_id`、`created_at`。**不含任何答案正文**，客户端收到后按需重新拉取安全视图。这解决了审计 Q8「Realtime payload 未验证」的原始风险。

---

## 7. 日期与跨日验证

| 检查 | 结果 | 证据 |
| --- | --- | --- |
| `qa_today()` = Asia/Shanghai 当天 | PASS | `B1`：`qa_today=2026-10-28`，`shanghai=2026-10-28`，`expected=2026-10-28` |
| 服务端返回 `server_today`（读写同源） | PASS | `B3`（`get_today_together`）、`G1`/`G9`（历史与月份）、`C1`（提交响应） |
| 双方同一天拿同一题 | PASS | `B5` A/B `question_id` 完全一致 |
| 未来日期拒绝 | PASS | `H1` `22023 question_date_in_future` |
| 昨天仍在可提交窗口内 | PASS | `D2` 昨日提交成功且 `date_stale=true` |
| 两天前拒绝（窗口边界） | PASS | `H2` `22023 answer_date_out_of_window` |
| 旧日期仍可查询（历史不被破坏） | PASS | `H5` 昨日 `unlocked=true is_today=false`；`G1`–`G8` 往期分页与单日详情 |
| 未来月份视图自我收敛 | PASS | `G10` 请求未来月 → `month_start=2026-10-01` |

### 7.1 北京午夜切日

- 服务端：`qa_today()` 以 `timezone('Asia/Shanghai', now())::date` 计算，全部读写路径共用，**换题时刻 = 北京 00:00**（`B1` 证明与上海日期一致，`H1`/`H2` 证明窗口以该值为基准）。
- 客户端：`LightInteractionsController.nextShanghaiMidnight()`（UTC 16:00 日界）+ `_scheduleDayBoundary()` 定时刷新；`fetchQuestion()` 与 `submitAnswer()` 的日期一律采用响应里的 `server_today`/服务端 `question_date`，不再依赖设备时区。
- **未覆盖**：真机在北京 00:00 前后长开 App 的跨日刷新、以及负时区设备（UTC-7/-8）的真实表现 —— 见 §11（`PARTIAL`）。

---

## 8. 性能验收

### 8.1 客户端请求次数（逐 RPC 计数，`test/daily_qa_v2_perf_test.dart`，6 项断言）

| 场景 | 优化前 | 优化后 | 说明 |
| --- | --- | --- | --- |
| 提交答案（未触发解锁） | **3** | **1** | 旧：`submit` + `get_daily_question` + `get_today_together`；新：仅 `submit`，结果就地合并进 UI |
| 提交答案（这一答刚好解锁） | 3 | **2** | `submit` + 一次**定向** `get_daily_question`（只为取伴侣答案） |
| 提交过期日期（`date_stale=true`） | 3 | **2** | `submit` + 一次 `get_today_together` 校准首页日期 |
| 回前台（60 秒内） | **1** | **0** | `onAppForeground()` 在新鲜期内不发任何请求 |
| 往期首屏 | 1（一次取 20 条） | 1（游标分页，每页 20） | 不再受「最多 60 条」硬上限约束 |
| Realtime 触发刷新 | 每条事件 1 次 | 400ms 防抖合并 | 双向连续提交只刷新一次 |

实测断言见 `test/daily_qa_v2_perf_test.dart`：`expect(repository.log, <String>['submit_daily_answer'])`、`legacy == 3 && current == 1`、`legacy == 1 && current == 0`。

### 8.2 未测量项

- **服务端时延/吞吐**：未做压测（`submit_daily_answer`、`get_today_together`、`list_daily_qa_history_page` 的 p50/p95）→ **NOT TESTED**（§11）。
- **真机渲染与首帧**：未测量 → NOT TESTED。

---

## 9. 安全与权限矩阵

### 9.1 函数执行权限（真实栈实测，`has_function_privilege`）

| 函数 | anon | authenticated | service_role | 判定 |
| --- | --- | --- | --- | --- |
| `delete_closed_space(uuid)` | ✗ | **✗** | ✓ | P0 漏洞仍处关闭状态 |
| `pick_daily_question(uuid,date)` | ✗ | **✗** | ✓ | 内部选题器不对外开放 |
| `qa_today()` | ✗ | **✗** | ✓ | 日期工具仅内部用 |
| `qa_candidate_question(uuid,date,integer)` | ✗ | ✗ | ✓ | 新增，未开放 |
| `qa_entry_comments_available()` | ✗ | ✗ | ✓ | 新增，未开放 |
| `emit_couple_qa_event(uuid,date,text)` | ✗ | ✗ | ✓ | 信号写入仅内部 |
| `get_daily_question(uuid,date)` | ✗ | ✓ | ✓ | 应用面 RPC |
| `submit_daily_answer(uuid,date,text)` | ✗ | ✓ | ✓ | 应用面 RPC |
| `get_today_together(uuid,date)` | ✗ | ✓ | ✓ | 应用面 RPC |
| `list_daily_qa_history_page(uuid,date,integer)` | ✗ | ✓ | ✓ | 应用面 RPC（新增） |
| `get_daily_qa_day(uuid,date)` | ✗ | ✓ | ✓ | 应用面 RPC（新增） |
| `list_daily_qa_month(uuid,date)` | ✗ | ✓ | ✓ | 应用面 RPC（新增） |

（`I4` + `test_06` 46 checks 双向核对：内部函数关闭、应用 RPC 开放。）

### 9.2 越权路径实测

| 越权尝试 | 结果 | 证据 |
| --- | --- | --- |
| anon 直接调 RPC | `401` + `42501` | `B6` |
| 登录但非成员调应用 RPC | `403` `not an active couple member` | `B7` |
| 非成员直接调内部选题器 | `403` `permission denied for function pick_daily_question` | `B8` |
| 非成员直查答案表 | `0` 行 | `C9` |
| 非成员订阅 Realtime | `0` 事件（RLS 在 WS 层生效） | `D5`、`D8` |
| 非成员评论 / 读评论 | `403` / `0` 行 | `E7`、`E8` |
| 非成员月份视图 | `403` | `G11` |
| 已关闭空间（成员仍在） | `403` 题目/历史/月份 | `K1`、`K2` |
| 更新他人评论 / 复活软删除 | 由 v032 的 `guard_entry_comment_update` 拦截 | `test_comments`（隔离库） |

### 9.3 数据面保护

| 检查 | 结果 |
| --- | --- |
| `couple_qa_events` RLS 开启、authenticated 仅 SELECT | PASS（`test_06`） |
| Realtime publication 收窄 | PASS：`couple_daily_answers` 已移出，`couple_qa_events` 加入（`I5`、`D7`） |
| 通知不泄漏答案正文 | PASS：`G14` `answer_text_hits=0`（5 条 `daily_question` 通知） |
| 解锁判定的成员构成 | PASS：`pending`/`left` 成员不计入，需恰好 2 名活跃成员（`L1`、`test_03`） |

---

## 10. 代码质量

### 10.1 静态与测试

| 检查 | 结果 |
| --- | --- |
| `flutter analyze` | `No issues found!` |
| `flutter test -j 1` | `01:29 +662: All tests passed!` |
| 其中 V2 新增测试 | `test/daily_qa_v2_test.dart`（10）、`test/daily_qa_history_screen_test.dart`（3）、`test/daily_qa_v2_perf_test.dart`（6） |

### 10.2 隔离 SQL 套件（`F:\Between-Us-QA-V2-Work\harness`）

`python setup.py` → `BUILD=SUCCESS`；`python run_tests.py` → **17 runs / 17 passed / 0 failed**：

| 套件 | 断言数 | 结果 |
| --- | --- | --- |
| `test_00_fixture` | 8 profiles / 3 spaces / 7 memberships | PASS |
| `test_01_bank` | 10 checks | PASS |
| `test_02_selection` | 确定性选题探针 | PASS |
| `test_03_rls_unlock` | 21 checks | PASS |
| `test_04_history_pagination` | history suite | PASS |
| `test_05_month_day` | day/month suite | PASS |
| `test_06_realtime_acl` | 46 checks | PASS |
| `test_comments`（仅 `qa_with032`） | comments compatibility | PASS |
| `reapply v033` ×2 | 幂等 | PASS |

### 10.3 前端运行质量审计

| 风险点 | 结论 | 证据 |
| --- | --- | --- |
| 重复 Realtime 订阅 | 已防 | `light_interactions_controller.dart:642-686` `_startRealtime()` 首行 `if (!realtimeEnabled || _spaceId == null || _channel != null) return;`，单 channel 订阅 `couple_misses`/`couple_moods`/`couple_qa_events` |
| 重复监听器 / 事件风暴 | 已防抖 | `_spawnRealtimeRefresh()` 400ms 防抖后 `load(force:true)`；详情页 `_subscribeAnswers()` 250ms 防抖，channel 名含 `identityHashCode(this)` 避免复用同名 channel |
| 未释放 Stream / channel | 已释放 | controller `dispose()`（`:727-731`）取消 `_realtimeDebounce`/`_pendingRetry`/`_dayBoundaryTimer` 并 `_stopRealtime()`；`daily_qa_detail_screen.dart:58-66` 取消 `_answerDebounce` + `removeChannel` |
| 销毁后 setState | 已防 | `daily_qa_history_screen.dart` 6 处 `if (!mounted) return;`（`:79 _loadFirstPage`、`:109 _loadMore`、`:137 _loadMonth` 等），`initState` 注册的 scroll listener 在 `dispose` 移除并释放 ScrollController |
| 旧响应覆盖新状态 | 已防 | controller `_requestGeneration` 代际号，`load()`/`loadHistoryPage()` 均在 await 后校验 `generation == _requestGeneration` |
| 分页重复插入 | 已防 | `_loadMore` 用 `_items.map((i) => i.dateKey).toSet()` 去重后再追加 |
| 遗留 `couple_daily_answers` 订阅 | 已清 | 全 `lib/` 仅剩 `couple_qa_events`（`daily_qa_detail_screen.dart:82`、`light_interactions_controller.dart:674`） |

---

## 11. 未覆盖项与剩余风险

### 11.1 NOT TESTED（明确未验证）

| 项 | 原因 | 影响 |
| --- | --- | --- |
| 生产环境行为（`jkkwbguoslsndjepcrlw`） | 本次验收明确禁止生产操作 | v033 未上产；生产 Realtime 配置与本地不同，需发布后回归 |
| 真机双端联调（Android/iOS 实机） | 无实机执行；仅有 widget/单元测试 | UI 交互、权限弹窗、断网恢复的真实体验未验 |
| 北京 00:00 长开跨日刷新 | 需要真机跨日观察 | 依赖 `_scheduleDayBoundary()`；逻辑有测试，端到端未验 |
| 负时区设备（UTC-7/-8） | 无设备 | 客户端已改为服务端日期为准，风险已大幅下降但未实测 |
| 服务端压测（p95 时延、并发上限） | 未做负载测试 | 大题库（365）与历史分页下的实际耗时未知 |
| 生产 Supabase Realtime 版本差异 | 本地 v2.143.4 | 生产为托管版，RLS-in-WS 行为理论上一致，实机未验 |

### 11.2 PARTIAL（已验但覆盖不完整）

| 项 | 已验 | 未验 |
| --- | --- | --- |
| 用户主流程 | 全部接口 + 组件测试 | 真机点击路径 |
| 前端运行质量 | 静态审计 + 组件测试 + 计时器/订阅代码审查 | 长时间运行的内存与订阅增长实测 |
| 日期系统 | 服务端日期、窗口边界、历史可读 | 设备时区极值下的 UI 呈现 |

### 11.3 剩余风险（低）

1. **历史月份视图首屏偶发偏移**：`daily_qa_history_screen.dart:51` 的初始 `_month` 仍用设备本地 `DateTime.now()`（`_shiftMonth`/`_backToToday` 已改用 `_serverToday ?? DateTime.now()`）。设备时区落后北京且恰逢月初时，首屏可能落在上个月；用户点「回到今天」即可自愈。**建议后续统一改为服务端 `server_today`**（本次按「不新增功能」未改）。
2. **`qa_today()` 属主显式授权依赖**：v033 末尾为 `postgres`/`service_role` 显式授权内部函数，防止属主漂移导致 definer 函数无权执行。生产由 `postgres` 应用迁移，形状正确；若未来用其他超级用户应用迁移，需复核该授权块。
3. **题库耗尽降级**：题库 365 时，365 天全不重复；超出后按「最久未使用」轮转（实测 400 天：`reuses=35`、`min_reuse_gap=365`）。这是设计行为，不是缺陷。
4. **测试装置强依赖 service_role 建库**：E2E 与隔离套件用 service_role/超级用户造数据，生产用户路径无此权限（已由 ACL 矩阵反向确认）。

### 11.4 本次验收的副作用（已复原）

| 副作用 | 状态 |
| --- | --- |
| 本地开发栈（`supabase_db_between_us`）应用了 v033，题库 20 → 365 | **有意保留**（本地栈本就待应用下一笔迁移；如需回退可按 V2 报告 §17 恢复备份） |
| E2E 创建的用户/空间/评论/事件 | 已全部清除，快照复原（`J1`） |
| 仓库内零字节 `.dsh-ops-update-*.lock` 残留 | 已清理 |
| 仓库代码改动 | 均为 V2 交付内容，见 `DAILY_QA_V2_IMPLEMENTATION.md` §14 |

---

## 12. 发布建议与阻塞项

### 12.1 阻塞项

**无代码级阻塞项。** 已测路径全部通过；未通过的是「未验证域」（生产、真机、压测），而非失败项。

### 12.2 发布顺序建议

1. **v031 已在生产**（2026-10-27 受控发布，ledger 44 行）→ 无需再动。
2. **v032（评论）由评论开发窗口交付与发布**；若 v032 先行发布，v033 随后即可叠加（`qa_with032` 已证）。
3. **v033（V2.0）** 可独立于 v032 发布（`qa_nov032` 已证），但建议紧随 v032 之后，以便历史/单日视图直接带上评论数。
4. 发布方式沿用 P0 的受控流程：**一次性备份 → 校验 → 隔离恢复验证 → 仅目标迁移 → 只读验证**；`supabase db push` 无单迁移选择器，需用暂存目录（`push-staging`）+ `--dry-run` 先确认只应用 v033。
5. 发布后只读回归清单：`qa_today()` 返回上海日期、`pick_daily_question`/`qa_today` 对 authenticated 关闭、publication 已收窄、bank=365、历史问答/答案/评论行数不变。

### 12.3 上线前建议补做的三件事

1. 真机双端（A/B 两台设备）走一遍 §5 的 10 步，重点看解锁瞬间是否无需手动刷新。
2. 生产发布后用真实账号验证一次 Realtime（托管版），确认 `couple_qa_events` 事件到达且 `couple_daily_answers` 不再广播。
3. 若要更稳，补一次轻量压测：`get_today_together` / `submit_daily_answer` 各 50 并发，观察 p95。

### 12.4 最终判定

> **集成验收结论：通过（ACCEPTED WITH CONDITIONS）。**
> 条件 = §12.3 的三项补测（真机、生产 Realtime、轻量压测）在正式全量铺开前完成；不构成对已交付代码的否决。

---

## 附录 A 证据索引

| 证据 | 路径 |
| --- | --- |
| E2E 脚本（77 项，真实 JWT + 真实 WebSocket） | `F:\Between-Us-QA-V2-Work\harness\e2e\acceptance.mjs` |
| E2E 最终日志（77/77 PASS） | `F:\Between-Us-QA-V2-Work\harness\e2e\acceptance_final.log` |
| 隔离环境建库脚本 / 日志 | `F:\Between-Us-QA-V2-Work\harness\setup.py`、`setup.log` |
| 隔离 SQL 套件 / 日志 | `F:\Between-Us-QA-V2-Work\harness\run_tests.py`、`run_tests_final.log`、`harness\sql\test_0*.sql` |
| 题库分片与拼接 | `F:\Between-Us-QA-V2-Work\bank\part_*.sql`、`harness\build_bank.py` |
| 迁移 | `supabase/migrations/20261027120000_v031_daily_qa_p0_hardening.sql`、`20261028120000_v032_daily_qa_comments.sql`、`20261029000000_v033_daily_qa_v2.sql` |
| 三份前置文档 | `docs/agent_handoff/DAILY_LOVE_QA_AUDIT.md`、`DAILY_QA_P0_FIX_REPORT.md`、`DAILY_QA_COMMENTS_IMPLEMENTATION.md` |
| V2 交付报告 | `docs/agent_handoff/DAILY_QA_V2_IMPLEMENTATION.md` |
| 表现场设计文档 | `docs/architecture/DATABASE.md`（v0.3.3 每日问答 V2.0 章节） |
| Flutter 测试 | `test/daily_qa_v2_test.dart`、`test/daily_qa_history_screen_test.dart`、`test/daily_qa_v2_perf_test.dart`、`test/today_together_test.dart` |

## 附录 B 复现命令

```bash
# 1) 真实栈应用下一笔迁移（本地）
supabase migration up --local

# 2) 真实栈数据/结构冒烟（只读）
supabase db query --local "select count(*) from public.couple_question_bank where active;"

# 3) 双人 E2E（真实 JWT + 真实 Realtime WS）
node F:/Between-Us-QA-V2-Work/harness/e2e/acceptance.mjs

# 4) 隔离 Postgres 双库（备份 → v031 → [v032] → v033）+ 17 套件
python F:/Between-Us-QA-V2-Work/harness/setup.py
python F:/Between-Us-QA-V2-Work/harness/run_tests.py

# 5) Flutter 质量门
flutter analyze
flutter test -j 1
```
