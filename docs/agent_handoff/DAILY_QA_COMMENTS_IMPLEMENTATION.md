# 每日恋爱问答 · 情侣悄悄话实施报告

- 日期：2026-10-27
- 范围：`F:\Between-Us` 本地实现与隔离测试
- 生产状态：**未部署、未写入、未执行生产迁移**（**已过期：见下方 2026-10-28 状态更新**）
- 本地结论：**CONDITIONAL GO（本地验收通过，生产待批准）**
- 用户请求：m01257

> **2026-10-28 状态更新（由生产发布窗口追加，仅补事实，不改本报告其它内容）**
>
> - **v032 已部署到生产**：`20261028120000_v032_daily_qa_comments.sql`（SHA-256 `d7129d5fc7a83d01e91738316f75352674a7d2bf1003129d0fc8eb6c7e4b1d9e`）于 2026-10-28 13:0x（+08:00）以「先 dry-run 单笔预演、再一次一笔」方式应用，`schema_migrations` 44 → 45，未执行其它 pending。
> - **生产只读复核（PASS）**：`entry_comments` 含 11 列（新增 `question_date`）、3 条策略（`entry_comments_insert_own` / `entry_comments_read_active_members` / `entry_comments_soft_delete_author_or_owner`）、3 个触发器（`entry_comments_validate_target` / `entry_comments_guard_update` / `entry_comments_notify`）、`notifications.target_date` 已加、`create_notification_for` 为 11 参数版；既有 30 条评论（27 根 + 3 回复）无损，历史答案与问答行数据指纹与迁移前逐字节一致。
> - 随后同一窗口应用 v033（每日问答 V2.0），历史列表 / 单日详情 / 月历视图开始返回 `comment_count` 与 `has_comments`；v033 通过 `qa_entry_comments_available()` 守护后动态 SQL 读取 `entry_comments`，因此在未装 v032 的库上也能创建。
> - **仍未验证的部分**：生产写入路径（发表评论、回复、软删除）、生产托管 Realtime WebSocket 运行时、真机视觉与交互 —— 原报告 §「未测试」项仍然成立。当前发布结论见 `docs/agent_handoff/DAILY_QA_V2_PRODUCTION_RELEASE.md`：`RELEASE PARTIAL`。
> - 本地开发栈已同步到 v033，评论功能在本地真实栈回归通过（评论写入 / 回复 / 软删除 / 实时 91 ms 送达 / 非成员 0 事件）。

## 1. 结论与边界

### 1.1 本次结论

本地已完成「每日恋爱问答」评论区的数据模型、RLS、服务端解锁校验、Flutter 界面、分页、Realtime、通知深链和测试。没有新增第二套评论系统；评论行、回复、墓碑、通知都复用现有 plan/note 评论设施。

| 项目 | 本地状态 | 生产状态 |
| --- | --- | --- |
| 新迁移 `20261028120000_v032_daily_qa_comments.sql` | 已应用，COMMIT，迁移账本已记录 | **未应用**（已过期：2026-10-28 已应用，见顶部状态更新） |
| `entry_comments` 扩展 | 已加 `question_date` / `daily_question` | 未变更 |
| 评论 RLS、服务端解锁校验 | 已应用，已做真实 JWT 测试 | 未变更 |
| Flutter 评论区、详情、通知深链 | 已实现 | 未发布 APK |
| 真实 JWT REST/Realtime | 16/16 PASS | 未测试 |
| Flutter analyze / 全量测试 | analyze 0 issue；643 PASS | 不适用 |
| 真实 Android 设备视觉/点击 | **未测试** | 不适用 |

### 1.2 明确没有做的事

- 没有修改生产 Supabase；没有生产 SQL、迁移、RLS、函数、触发器、publication 变更。
- 没有删除或改写生产/本地历史问答、答案、评论、通知。
- 没有修改 Auth、Storage、Edge Functions。
- 没有构建、覆盖或分发 APK；`release-delivery` 候选包未改动。
- 没有 Git commit/push。
- 没有新增远程推送；仅复用现有本地通知与站内通知链路。
- 没有把「清空评论」做成客户端能力；删除仍是作者软删。

### 1.3 生产前置依赖（重要）

生产目前仍停在 `20261026130000`。本次评论迁移依赖「双方都答完」的服务端解锁语义；该语义的严格版本来自上一阶段 P0 迁移 `20261027120000_v031_daily_qa_p0_hardening.sql`，该迁移也**尚未上生产**。

因此生产批准不能只批评论迁移：

1. 先批准 P0 的 `20261027120000`（日期/解锁/越权修复）；
2. 再批准本次 `20261028120000`；
3. 两者都必须在同一生产备份、同一审批窗口内验证。

如果只应用评论迁移，评论会继承旧的 UTC 日期语义和「任意两个不同作者即可解锁」的弱点，不能视为安全完成。

## 2. 需求映射与架构选择

### 2.1 需求映射

| 要求 | 实现 |
| --- | --- |
| 双方答案下方的评论区 | `TodayTogetherCard` 在题目/答案区域末尾嵌入 `DailyQaCommentsSection` |
| 标题「我们的悄悄话」、数量 | `dailyQaCommentsTitle` + `EntryCommentsSection` 实时评论数 |
| 头像/昵称/正文/时间 | 复用 `EntryCommentsSection` 的行组件与 `resolveAuthorName` |
| 回复 | 复用 `parent_comment_id` / `reply_to_profile_id`，只允许一层父评论 |
| 删除 | 作者软删；`deleted_at` 墓碑；正文服务端改写为 `[deleted]` |
| 父评论删除后保留回复 | 无级联删除；删除根只影响根行，子回复仍可读 |
| 未解锁不显示 | 客户端 `locked` 隐藏正文/输入/操作；服务端 RLS + validator 双重拒绝 |
| 自动解锁 | 首页卡片由 `LightInteractionsController` 的答案 Realtime 触发刷新；详情页新增答案 Realtime 刷新 |
| Realtime | `entry_comments` 按 space 过滤，客户端再按 type/entry/date 精确过滤，180ms 防抖 |
| 分页 | 每页 30 条，按 `created_at asc`，按钮加载更多 |
| 防重复提交 | `EntryCommentsSection` 的 `_sending` 状态禁用发送；提交后重新加载 |
| 离线失败 | 加载失败显示重试；发送失败保留输入并显示错误，不伪造成功 |
| 历史按日期绑定 | `entry_id = question_id` + `question_date` 同时参与查询/唯一目标校验 |
| 通知 | 复用 `notifications`，新增 `target_date`；正文为空；点击进入准确日期详情 |

### 2.2 为什么复用 `entry_comments`

选择扩展现有 `public.entry_comments`，而不是新建 `daily_qa_comments`：

1. 已经具备作者软删、墓碑、回复、`reply_to_profile_id`、更新守卫和 RLS。
2. `EntryCommentsSection` 已经处理展开/收起、回复输入、删除确认、墓碑展示。
3. 避免两套评论模型造成通知、Realtime、删除语义分叉。
4. 通过 `entry_type='daily_question'` + `question_date` 把评论绑定到「某天某道题」，而不是只绑定题库题目 UUID。

为此新增的约束是：

- `entry_type = 'daily_question'` 时 `question_date` 必须非空；
- `entry_type` 为 `plan` 或 `note` 时 `question_date` 必须为空；
- 每日问答评论的 `entry_id` 存 `couple_daily_questions.question_id`，不是答案 id，也不是题目文本。

## 3. 数据模型与迁移

### 3.1 迁移文件

- 文件：[`supabase/migrations/20261028120000_v032_daily_qa_comments.sql`](../../supabase/migrations/20261028120000_v032_daily_qa_comments.sql)
- 330 行，SHA-256 `d7129d5fc7a83d01e91738316f75352674a7d2bf1003129d0fc8eb6c7e4b1d9e`
- 本地应用：先 `psql` 执行 COMMIT，再 `npx supabase migration up --local`，本地账本顶部为 `20261028120000`
- 生产：**未应用**

### 3.2 表结构变化

`public.entry_comments`：

| 变化 | 位置 | 说明 |
| --- | --- | --- |
| 新增 `question_date date` | `:13-14` | 仅每日问答评论使用 |
| `entry_type` 检查扩展 | `:16-20` | `plan` / `note` / `daily_question` |
| 目标一致性检查 | `:22-29` | 每日问答必须有日期；计划/笔记必须为空 |
| 新索引 | `:31-34` | `(couple_space_id, entry_type, entry_id, question_date, created_at)` |

没有新增表，没有改历史 plan/note 行；已有行的 `question_date` 为 `NULL`，满足新检查。

### 3.3 通知表变化

`public.notifications`：

| 变化 | 位置 | 说明 |
| --- | --- | --- |
| 新增 `target_date date` | `:199-202` | 每日问答通知的精确日期 |
| `target_type` 检查扩展 | `:204-206` | 增加 `daily_question` |
| `target_date` 一致性检查 | `:208-214` | `daily_question` 必须有日期；其他类型必须为空 |
| 11 参数 `create_notification_for` | `:218-270` | 旧 10 参数重载先删除，末尾 `p_target_date date default null` |
| 注释通知触发器替换 | `:274-328` | 每日问答根评论/回复都写入 `target_date`，正文固定 `''` |

## 4. 权限、RLS 与服务端校验

### 4.1 权限矩阵

| 操作者/场景 | 读评论 | 写评论 | 更新/删除 | 读取对方答案 |
| --- | --- | --- | --- | --- |
| 当前 space 活跃成员，双方未答完 | 拒绝 | 拒绝 | 不适用 | 拒绝（答案 RLS/RPC） |
| 当前 space 活跃成员，双方已答完 | 允许（活跃评论 + 墓碑） | 允许 | 仅作者可软删 | 只返回活跃伴侣 |
| 非成员/外部用户 | 拒绝 | 拒绝 | 拒绝 | 拒绝 |
| 已退出成员 | 拒绝 | 拒绝 | 拒绝 | 拒绝 |
| 作者本人 | 允许 | 允许（同一目标） | 仅自己软删 | 仅按答案 RLS |
| 计划/笔记作者（entry owner） | 不受每日问答规则影响 | 不受影响 | 计划/笔记旧路径保留 | 不适用 |

### 4.2 读/写 RLS

`entry_comments_read_active_members`（`:38-49`）：

```sql
public.is_active_couple_member(couple_space_id, auth.uid())
and (
  entry_type <> 'daily_question'
  or public.daily_answers_unlocked(couple_space_id, question_date)
)
```

`entry_comments_insert_own`（`:51-63`）同样要求：

- `author_profile_id = auth.uid()`；
- 活跃成员；
- 每日问答必须已解锁。

`entry_comments` 的 update policy 沿用原逻辑：作者或 entry owner；每日问答没有 entry owner，因此实际只有作者可软删。`guard_entry_comment_update` 继续禁止改正文/目标，只允许 `deleted_at` 并强制正文变 `[deleted]`。

### 4.3 服务端目标校验

`validate_entry_comment_target()`（`:65-165`）新增 `daily_question` 分支：

1. 必须提供 `question_date`；
2. 必须存在 `couple_daily_questions` 行，满足 `(couple_space_id, question_date, question_id = entry_id)`；
3. 不满足时抛 `entry_comment_target_not_found`；
4. 未解锁时抛 `daily_qa_comments_locked`，errcode `42501`；
5. 父评论必须属于同一 `entry_type`、同一 `entry_id`、同一 `question_date`，且未删除；
6. plan/note 评论如果带 `question_date` 直接拒绝。

这意味着客户端即使伪造 `entry_type`、`entry_id`、`question_date` 也不能越过解锁；RLS 和触发器不是只依赖 UI。

### 4.4 通知权限与隐私

- `notify_entry_comment()` 只对 `couple_space_id` 内的活跃伴侣创建通知；
- 每日问答根评论通知接收者 = 作者的伴侣；
- 回复通知接收者 = `reply_to_profile_id`，缺失时回退到题目伴侣；
- 通知正文固定 `''`，不复制评论原文，也不复制答案；
- `dedupe_key = type:id` 避免同一评论重复通知；
- 自己不给自己发通知；
- `target_type='daily_question'`、`target_id=question_id`、`target_date=question_date` 供客户端精确打开；
- 触发器函数只由数据库执行，客户端无 EXECUTE 权限。

### 4.5 已验证的拒绝路径

真实 JWT + 本地 REST/Realtime（见 §6）：

- 双方未答完时直接插入评论：403 `daily_qa_comments_locked`；
- 只答了一方时插入：仍然 403；
- 外部 space 用户读：`[]`；写：403；
- 外部 space 用户不能通过 `pick_daily_question`/`delete_closed_space` 越权（这两条属于 P0 本地探针证据，不在本次评论探针内）；
- 双方答完后才允许根评论/回复；
- 软删根评论后，其他用户仍能看到墓碑和未删除回复；
- 非成员 Realtime 收不到评论事件；伴侣收到插入事件；
- 退出 space 后读为 0，插入影响 0 行。

## 5. Flutter 实现

### 5.1 新增/修改文件

| 文件 | 作用 |
| --- | --- |
| `lib/features/home/daily_qa_comments_repository.dart` | 日期/题目范围内的 fetch/create/archive/watch |
| `lib/features/home/daily_qa_comments_section.dart` | 加载、锁定、分页、Realtime、错误重试、创建/删除 |
| `lib/features/home/daily_qa_detail_screen.dart` | 历史/通知的精确日期详情，答案 + 评论 |
| `lib/features/home/today_together_card.dart` | 首页题目下嵌入评论区；历史行可打开详情 |
| `lib/features/timeline/entry_comments_section.dart` | 通用评论行组件新增 title/locked/load-more 可选参数 |
| `lib/data/models/entry_comment.dart` | `questionDate` 字段 |
| `lib/data/models/app_notification.dart` | `targetDate` / `isDailyQuestion` |
| `lib/features/notifications/local_notification_service.dart` | 本地通知 payload 的 `target_date` |
| `lib/app/app_shell.dart` | `daily_question` 深链路由 |
| `lib/app/app_strings.dart` | 悄悄话/锁定/空态/重试/加载更多/详情文案 |

### 5.2 首页卡片

`TodayTogetherCard` 在题目和答案区域之后渲染评论区（`today_together_card.dart:497-511`）：

- 只有 `coupleSpaceId`、`selfProfileId`、`selfDisplayName`、`partnerDisplayName` 都可用时才显示，避免测试/旧调用缺身份时炸；
- `unlocked` 直接来自服务端返回的 `DailyQuestion.unlocked`；
- 未解锁时只渲染标题和「等你们都回答后，悄悄话就打开」，不请求评论；
- 解锁后加载第一页 30 条，并建立 Realtime；
- 历史行现在可点击，打开 `DailyQaDetailScreen`；父级只 pop 一次。

### 5.3 评论组件

`DailyQaCommentsSection`（`daily_qa_comments_section.dart`）：

- 锁定态：`EntryCommentsSection(locked: true)`，不 fetch、不订阅、不显示输入；
- 解锁态：`_load()` 分页，`_subscribe()` 只按 space 建 channel；
- Realtime callback 再按 `entry_type='daily_question'`、`entry_id`、`question_date` 过滤；180ms 防抖后重载；
- channel 名包含 space、question id、date、`identityHashCode(this)`，避免首页与历史详情同时打开时同名 channel 互相移除；
- `_create` 调用 repository 后重载；失败向上抛给 `EntryCommentsSection` 显示错误并保留输入；
- `_delete` 调 archive 后重载；软删墓碑由服务端返回；
- `hasMore` + `onLoadMore` 使用 30 条分页；加载更多失败保留当前列表。

`EntryCommentsSection` 的兼容性：

- `title` 为空时仍用 plan/note 原标题；
- `locked` 为 false 时原时间线行为不变；
- `hasMore` 只在传入时显示加载更多；
- 已删除根行仍走既有墓碑分支，隐藏回复/删除操作，保留子回复。

### 5.4 详情页与自动解锁

`DailyQaDetailScreen`：

- 用 `fetchDailyQuestion(onDate:)` 重新取准确日期，不信任历史列表缓存；
- 未解锁时隐藏对方答案和评论正文；
- 订阅 `couple_daily_answers`（space 过滤），伙伴答完后 250ms 防抖重新 fetch，页面自动从锁定态切到解锁态；
- 无评论或在未解锁时不请求评论；
- 通知深链带 `target_date`，用同一个详情页。

### 5.5 设计/可访问性

- 容器、输入框、气泡复用现有奶油/玫瑰色调与圆角；
- 深色主题使用 `AppTheme.night*` 分支；
- 字体大小跟随系统文本缩放，不写死单行高度；
- 没有无限循环/高频动画；仅 Realtime 触发数据重载。

## 6. 测试与证据

### 6.1 本地 SQL/REST/Realtime

脚本：`tools/device_ui/daily_qa_comments_probe.py`

结果：**16/16 PASS**，JSON：`dist/daily_qa_comments_probe.json`

覆盖：

1. 活跃成员读取今日问答 200；
2. 双方未答完直接插评论 403 `daily_qa_comments_locked`；
3. 一方回答后仍锁定；
4. 第二方回答后解锁；
5. 根评论插入 201；
6. 回复插入 201；
7. 外部 space 读评论 `[]`；
8. 外部 space 写 403；
9. 根评论通知 target_type=`daily_question`、target_date 正确、body 为空；
10. 自己不收到自己的评论通知；
11. 回复通知 body 为空；
12. 软删根评论后正文 `[deleted]`；
13. 其他成员仍能看到墓碑与未删除回复；
14. 非成员 Realtime 0 事件；
15. 伴侣 Realtime 收到评论事件；
16. 迁移后的函数/策略允许合法评论写入。

补充 SQL：

- `dist/p0_comments_unpair_check.sql`：两名成员都置 `left` 后，A 读取评论为 0；插入影响 0 行；ROLLBACK，无数据残留。
- `dist/p0_comments_unpair_insert_check.sql`：退出后带 SELECT 的插入同样 0 行；ROLLBACK。
- `dist/p0_comments_cleanup.sql`：删除本次测试通知/评论/答案/题目；最终 `daily_question_comments=0`、`p0_answers=0`、`daily_question_notifications=0`，回归历史数据 20 题、1 道历史题、2 条历史答案、2 名成员。

说明：本地探针的 prompt 中文在 Windows 控制台显示为乱码；JSON 和数据库内容为正确 UTF-8。

### 6.2 Flutter 测试

最终运行：

```text
flutter analyze
No issues found!

flutter test test/daily_qa_comments_test.dart test/today_together_test.dart test/app_notification_test.dart test/entry_comments_section_test.dart -j 1
+29: All tests passed!

flutter test -j 1
+643: All tests passed!
```

新增/更新的覆盖：

- `test/daily_qa_comments_test.dart:119` 未解锁不 fetch、不显示输入；
- `:144` 解锁显示作者/正文并可发送；
- `:179` 删除根评论后保留回复且根无操作；
- `test/today_together_test.dart:459` 锁定态显示评论标题/提示；
- `:496` 解锁态在答案下显示评论；
- `test/app_notification_test.dart:33` `target_date` 解析与往返；
- `test/entry_comments_section_test.dart` 既有 plan/note 评论回归。

### 6.3 未测试

- 真实 vivo/Redmi 设备上的字体缩放、键盘遮挡、点击热区、深色视觉未跑；
- Android 真实本地通知的点击/深链未跑（只测 payload/model）；
- 详情页的「对方答完后自动解锁」代码已实现（`couple_daily_answers` Realtime），但没有做双客户端真实网络下的详情页 UI 验收；首页卡片的答案 Realtime 已有控制器测试；
- 生产 Supabase 的 RLS/Realtime 未跑；
- 多设备断网/重连的评论重试未跑；
- 大量评论（>60）滚动性能未实测。

## 7. 性能、启动与离线

### 7.1 启动影响

评论区不在 `main.dart` 的 pre-runApp 路径中，也不参与 `AppController.bootstrap()`。首页只有在已配对、题目已加载且身份字段齐全时才构建；未解锁不发评论请求。因此本次改动**不增加原生启动页等待**，也不改变既有 ~5 秒启动诊断的结论。

### 7.2 请求量

- 未解锁：0 次评论请求；
- 解锁首次：1 次评论查询（30 条）+ 1 个 Realtime channel；
- 发送：1 次 insert + 1 次重载（Realtime 事件可能再触发一次，180ms 防抖合并）；
- 删除：1 次 update + 1 次重载；
- 历史详情：1 次 `get_daily_question` + 1 次评论查询 + 答案 Realtime；
- 无 AI 调用，无 token 成本；
- 没有在每次首页刷新时重复加载评论；依赖 widget 生命周期。

### 7.3 离线

- 加载失败显示错误和重试，不清空已有评论；
- 发送失败由 `EntryCommentsSection` 展示错误，输入不丢；没有本地待发送队列；
- 删除失败不清除本地行；
- Realtime 断线不会伪造数据；重进页面会重新 fetch。

这是有意的保守选择：不把评论写入本地队列，避免离线重复/乱序；代价是断网时需要手动重试。

## 8. 风险与未覆盖

### P1（本地交付前需知）

1. **生产未验证**：所有 SQL/REST/Realtime 证据来自本地 Supabase；生产权限、Kong、Realtime publication 尚未验证。
2. **真实设备未验证**：软键盘、字体缩放、长列表、深色模式只有 widget test/静态审查。
3. **通知点击未验证**：只验证了 `AppNotification.targetDate` 和本地 payload；未在真机点击通知。
4. **评论无编辑**：符合现有 plan/note 评论语义，但用户若期望编辑需另行设计；当前只允许删除。
5. **本地测试数据已清理**，但本地迁移账本已记录 `20261028120000`；若重建本地库需从 migration 重放，不能只依赖手工 psql。
6. **生产 P0 未部署**：评论迁移单独上生产会继承旧 UTC/解锁弱点，必须与 P0 一起审批。

### P2（可后续优化）

- 评论加载更多目前是按钮，不是无限滚动；
- 评论列表没有本地缓存，离线重进需要网络；
- 评论区标题/空态字符串新增后，英文文案需产品确认语气；
- Realtime 过滤先按 space 再在客户端按 date/type/entry 过滤，服务端可利用 Postgres Changes 多条件过滤进一步降低流量；
- 通知目标日期字段目前只有评论使用，后续可复用于其他日期型内容。

本实现未发现需要在本地继续修复的 P0 阻断项；生产前必须重新跑生产只读核验和备份。

## 9. 生产备份、应用与回滚计划（未执行）

### 9.1 生产前置

1. 生产 `supabase_migrations.schema_migrations` 仍为 `20261026130000`；需要先批准 P0 `20261027120000`，再批准本迁移。
2. 生产预检只读：确认 `entry_comments` 现有行均为 plan/note 且 `question_date` 不存在；确认 `notifications` 现有 `target_type` 不含新值；记录表行数。
3. 记录当前迁移列表、函数 ACL、RLS policy 列表、publication 表列表。
4. 生成新的生产备份；不要复用 20261026 的旧备份作为唯一回滚点。

### 9.2 备份要求

建议新建仓库外目录：

```text
F:\between-us-backups\20261028_daily_qa_comments\
  schema_public.sql
  data_public.sql
  backup_manifest.json
```

要求记录：

- 文件 SHA-256、字节数、生成时间；
- `profiles`、`couple_spaces`、`couple_memberships`、`couple_daily_questions`、`couple_daily_answers`、`entry_comments`、`notifications` 行数；
- 迁移版本列表；
- Auth/Storage 不在本次迁移范围，但需在报告中明确「本备份不覆盖 Auth/Storage」。

### 9.3 应用顺序

1. 停写窗口（或至少禁止评论/问答写入）。
2. 应用 P0 `20261027120000`，做只读 RPC/RLS 冒烟。
3. 应用 `20261028120000`，确认 COMMIT 和迁移账本。
4. 只读验证：`entry_comments` 列/约束/索引/policy、`notifications.target_date`、函数 ACL、`notify_entry_comment` 触发器。
5. 真实账号只读验证：未解锁评论不可读、已解锁可读；不要用生产测试数据写评论，除非另有明确批准。
6. 失败即停止，不在生产现场手写补丁。

### 9.4 回滚

- **未写入评论前**：恢复 schema/data 备份最安全；或按迁移逆序恢复旧 policy/函数/约束并 drop `question_date`/`target_date`。
- **已写入每日问答评论后**：不要直接 drop `question_date`，否则会丢失日期绑定；应恢复备份或保留列并回滚 policy/函数，明确记录数据保留策略。
- 禁止用 `delete`/`truncate` 清生产评论来“回滚”；这会违反用户历史保留要求。
- 回滚后重新跑 `entry_comments` plan/note 回归、`notifications` 读取、Realtime publication 检查。

## 10. 文件清单、哈希与验收门

### 10.1 本次新增/修改

| 文件 | SHA-256 |
| --- | --- |
| `supabase/migrations/20261028120000_v032_daily_qa_comments.sql` | `d7129d5fc7a83d01e91738316f75352674a7d2bf1003129d0fc8eb6c7e4b1d9e` |
| `lib/app/app_strings.dart` | `b6b7af63dae334b7090f4cdab080856cc46a0abeabddbaea012e77afa3f7005b` |
| `lib/data/models/entry_comment.dart` | `3dc1ca408693686a945efddde5f381c90e48e05860d59f8fa19de5e8744b15d1` |
| `lib/data/models/app_notification.dart` | `d968c12536294fe773d06b000a746c34b2fcb320523f6b87ce63b941af66c85d` |
| `lib/features/home/daily_qa_comments_repository.dart` | `2f9877a6382ce4c34bc65b928d9c681762db12c9ec0bc2fbdff5ef5b42ae15c4` |
| `lib/features/home/daily_qa_comments_section.dart` | `253d3a78e467f0fbc3fa6b47e6db4882fd3ed209320054f942eca51c3db492df` |
| `lib/features/home/daily_qa_detail_screen.dart` | `538e047eda33d8c5397522e283bd35215dd3eb588f223f66ab47de7af9709299` |
| `lib/features/home/today_together_card.dart` | `4e7e86be8b8e24e7af63bf08c4aca8d5efe4c29a01dde1db1054d004c5ef78e5` |
| `lib/features/timeline/entry_comments_section.dart` | `e540c487fb52c00ddb8fd56e3ecbb41c154f1fecc91a4965318f72997ac626c1` |
| `lib/features/notifications/local_notification_service.dart` | `c7849685cb16c317a62f903fd75663b1aa0a21a2eb0f371a38ffd1e2d474598d` |
| `lib/app/app_shell.dart` | `579b8e69d5d3a9fc6eec7e0e5956ae26ddaa3c80b2c110cb2ae39437abb7c8ae` |
| `test/app_notification_test.dart` | `0a83101913c3d87dd16f8fe3c081a4a615f61a8102095b2d1efe16a5c4f69860` |
| `test/daily_qa_comments_test.dart` | `c04e851ba72d5046bfe3b85955f0d74912017f4de4517ca24351080165fc96ba` |
| `test/today_together_test.dart` | `968767076fed94508ca637f3d91b2952d1f2fcfb0ecc007b2cf55d16d479292f` |

### 10.2 证据文件

- `tools/device_ui/daily_qa_comments_probe.py`
- `dist/daily_qa_comments_probe.json`
- `dist/p0_comments_cleanup.sql`
- `dist/p0_comments_unpair_check.sql`
- `dist/p0_comments_unpair_insert_check.sql`

### 10.3 工作区状态

- 新增迁移、报告、探针和测试均未 commit。
- 上一阶段启动诊断的 `lib/main.dart`、`lib/app/between_us_app.dart` 仍为未提交改动，**不属于本任务，未回退、未发布**。
- 没有生产凭据写入文件；没有写入 service role key。
- 本次未构建/覆盖 APK；`release-delivery/ShuoYueJi-Phase-D1-Release-Candidate.apk` 未动。

### 10.4 验收门

本地可以验收：

- [x] 新迁移本地 COMMIT，迁移账本记录
- [x] 服务端 RLS/validator 双重解锁
- [x] 根评论/回复/软删/墓碑/保留回复
- [x] 外部 space/退出成员/Realtime 拒绝
- [x] 通知正文为空，target_date 准确，无自通知
- [x] Flutter analyze 0 issue
- [x] Flutter 全量 643 PASS
- [x] 本地测试数据清理

生产必须另行批准：

- [ ] 生产新备份及哈希
- [ ] P0 `20261027120000` 与评论 `20261028120000` 同一窗口应用
- [ ] 生产只读 RPC/RLS/Realtime 冒烟
- [ ] 真实设备和通知点击验收
- [ ] 回滚材料确认

**结论：CONDITIONAL GO（本地完成，生产待批准）。** 在获得明确生产批准前，不执行生产迁移、生产写入、APK 发布或 Git push。
