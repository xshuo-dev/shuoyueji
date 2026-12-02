# 每日恋爱问答 P0 安全与日期修复报告

- 项目：`F:\Between-Us`
- 日期：2026-10-27
- 依据：`docs/agent_handoff/DAILY_LOVE_QA_AUDIT.md`
- 状态：**本地隔离环境修复与验证完成；生产迁移未执行，等待发布审批**
- 本轮未开发评论、未扩充题库、未修改无关功能。

## 结论

| 项目 | 本地结论 | 生产 |
| --- | --- | --- |
| `delete_closed_space` 越权删除 | **PASS**：客户端直接执行已撤销；受控 definer 清理路径仍可用 | 未部署、未测试 |
| `pick_daily_question` 越权写 | **PASS**：非成员直接执行被拒绝且未写入行；内部调用正常 | 未部署、未测试 |
| 每日日期统一为 Asia/Shanghai | **PASS（SQL + Dart）**：北京时间 00:00 边界已验证；真机/跨时区未测 | 未部署、未测试 |
| 解锁只认可当前两名活跃成员 | **PASS**：退出成员历史答案不能解锁，也不因解锁而暴露 | 未部署、未测试 |
| Flutter 回归 | **PASS**：`flutter analyze` 无问题；`flutter test -j 1` **637 PASS** | — |
| Realtime 未授权读取 | **PASS（本地）**：非成员订阅后未收到答案事件 | 生产未重放 |

**建议审批状态：CONDITIONAL GO（仅限先备份后发布）；当前禁止直接执行生产迁移。** 未完成生产备份、生产迁移后的只读 smoke、以及真机跨时区验证前，不应把本修复描述为生产已交付。

## 一、变更文件与哈希

### 新迁移

`supabase/migrations/20261027120000_v031_daily_qa_p0_hardening.sql`

- 大小：15,287 bytes
- 行数：460
- SHA-256：`1B9E41266DDC5F4B42F16116417680CF7540FC538FCD2ABDB6EBCD830AFBA1E4`
- 迁移版本：`20261027120000`
- 未修改任何历史迁移；未改表结构；未删除/覆盖表中已有数据。

### Flutter

| 文件 | SHA-256 |
| --- | --- |
| `lib/data/models/light_interactions.dart` | `57EB235694EA269133E1E605E9B4F16072F107E49768E04334BDEB67082A26EE` |
| `lib/features/home/light_interactions_controller.dart` | `ACE573547E953F7C91650666B68BE5C7C048D296C0B8842F2079D032A30ED502` |
| `lib/features/home/home_screen.dart` | `F5EE893223941970113E5D5D9EAC32BBD1E2755097675975689158B5A217F86F` |
| `lib/features/home/today_together_card.dart` | `E95442403949F296E91A2C901B16B7881471FC062A934587D92197DF8A66E4CD` |
| `test/light_interactions_test.dart` | `64E2EA8E2A306C05455DB0E2BD0428246A7A0A0C3BF3ADC73279FB3432A190FC` |
| `test/today_together_test.dart` | `19362F2669B2CDF3BBB22A58FEE0DA82006EC5666D98312F88586CC24E77B3A5` |

### 本地验证脚本与证据

| 文件 | 说明 |
| --- | --- |
| `tools/device_ui/daily_qa_p0_probe.py` | 真实 JWT REST 探针，SHA-256 `99190CED951E343511749402800CAB79B0A7542A607A52DA5CEAA28E7E1649FE` |
| `dist/daily_qa_p0_probe.json` | 12 项 REST 检查结果，SHA-256 `CC6575EAF68BE0330E128805C946CD685AD5106ECB18867E0C5769E232CCB4A5` |
| `dist/daily_qa_p0_realtime.py` | Realtime RLS 验证脚本 |
| `dist/daily_qa_p0_realtime.json` | 非成员收不到答案事件的结果，SHA-256 `5DF0012F1CF44A25DEBDDAFBBA4F5D03F87D5F949D143496B07630A6B8BBE7DB` |
| `dist/p0_former_*.sql/.py` | 退出成员历史答案测试与清理 |
| `dist/p0_nested_delete_test.sql` | 受控 definer 嵌套删除测试（事务内 rollback） |

这些是本地测试资产，不是生产部署文件。

## 二、`delete_closed_space` 越权删除修复

### 原问题

历史定义：

- `supabase/migrations/20260612120000_space_recovery_and_cleanup.sql:15-58`
  - `delete_closed_space(p_space_id uuid)` 是 `SECURITY DEFINER`。
  - 只检查 `status = 'closed'`，没有调用者与该空间的成员关系校验。
- 同文件 `:58` 原先把 `EXECUTE` 授予 `authenticated`。
- 因此任何登录用户只要知道一个已关闭空间的 UUID，就能直接调用 RPC 删除整个空间及其子数据。

历史调用路径：

- `accept_couple_invite` 内部在 `:242`、`:264`、`:295` 调用该函数，用于清理调用者自己遗留的、已关闭的旧空间；这些调用都发生在 definer 函数内部。
- 没有 Flutter 业务代码直接调用 `delete_closed_space`；仓库中只有历史迁移与测试字符串引用。

### 修复方式

迁移 `20261027120000_v031_daily_qa_p0_hardening.sql:27-35`：

```sql
revoke all on function public.delete_closed_space(uuid) from public;
revoke all on function public.delete_closed_space(uuid) from anon;
revoke all on function public.delete_closed_space(uuid) from authenticated;
grant execute on function public.delete_closed_space(uuid) to service_role;
```

同时保留 `accept_couple_invite` 的 definer 内部调用能力。没有改函数体、空间 UUID 规则或数据模型，原因是现有数据模型无法可靠证明“任意 authenticated 用户拥有该 closed 空间的删除权”；按任务要求优先撤销客户端直接执行，把删除收敛到受控内部路径与 `service_role`。

### 权限矩阵（本地实测）

| 角色 | 直接执行 `delete_closed_space` | 通过 `accept_couple_invite` 内部清理 |
| --- | --- | --- |
| `anon` | 否 | 否（RPC 还要求登录） |
| `authenticated` 普通成员/非成员 | **否**（`permission denied`） | 仅能触发与自己 `left` 成员关系相关的既有清理逻辑 |
| `service_role` | 是 | 不涉及 |
| `postgres`（函数 owner） | 是 | 是 |

本地查询确认：

```text
authenticated_delete=false
service_role_delete=true
owner_delete=true
accept_couple_invite|t|postgres
delete_closed_space|t|postgres
```

### 验证证据

1. **直接调用被拒绝**：非成员用 space UUID 调 `delete_closed_space`，REST 返回 `403`，`message=permission denied for function delete_closed_space`。
2. **受控路径未被破坏**：在本地事务中构造合成 closed 空间、旧 `left` 成员关系、pending 邀请空间，以 `authenticated` 身份调用 `accept_couple_invite`；返回目标空间 UUID，旧的 closed 空间行数从 1 变为 0，目标空间变为 `active`，邀请标记 accepted；事务最后 `ROLLBACK`，没有留下测试数据。
3. 测试脚本：`dist/p0_nested_delete_test.sql`，执行结果 `nested_exit=0`。
4. 未在生产环境调用删除函数；未对生产数据做任何写操作。

## 三、`pick_daily_question` 越权写修复

### 原问题

历史定义 `supabase/migrations/20261024150000_v017_light_interactions.sql:438-491`：

- `SECURITY DEFINER`，仅 `set search_path=public`；
- 没有 `auth.uid()` 校验；
- 没有 `is_active_couple_member` 校验；
- 直接 `grant execute ... to authenticated`；
- 任意登录用户知道空间 UUID 后，可以为任意日期创建每日题目行，造成未来题/其他空间题写入污染。

### 修复方式

迁移 `:92-165`：

- 已有题目先返回，不覆盖历史题；这保证历史题与历史答案不变。
- 新题要求：
  - `auth.uid()` 非空；
  - 调用者是该空间当前活跃成员；
  - 日期必须在 Asia/Shanghai 的 `昨天 .. 今天` 范围内；
  - 题目由活跃题库按 `hashtext(space:date)` 确定性选择，保持同日同题。
- 撤销 `public/anon/authenticated` 的直接 EXECUTE；仅由 `get_daily_question`、`submit_daily_answer` 等 definer 函数内部调用。

`get_daily_question`（`:167-245`）继续在入口做登录 + 活跃成员校验，因此普通客户端仍有合法路径。

### 验证证据

- 合法成员 `get_today_together` / `get_daily_question` 返回 `200`，日期 `2026-10-27`（Asia/Shanghai）。
- 非成员 `get_daily_question` 返回 `403 not an active couple member`。
- 非成员直接 `pick_daily_question` 返回 `403 permission denied for function pick_daily_question`；调用前后题目行数相同，**没有创建行**。
- 合法成员通过 `get_daily_question` 间接取题成功，证明 definer 内部调用链未被破坏。
- 已有历史题（本地 2026-10-24）未被迁移覆盖；本地最终历史答案仍为 2 条。

## 四、日期统一与客户端跨日刷新

### 服务端

新增内部函数 `qa_today()`（迁移 `:10-25`）：

```sql
select pg_catalog.timezone('Asia/Shanghai', pg_catalog.now())::date;
```

- 所有相关 RPC 的默认“今天”改用 `qa_today()`：
  - `get_daily_question`（`:178-179`）
  - `submit_daily_answer`（`:259`）
  - `list_daily_qa_history`（`:335`）
  - `get_today_together`（`:392-393`）
- `get_daily_question` 未来日期仍拒绝；`get_today_together` 的未来 headline date 仍拒绝。
- 北京时间 00:00 边界查询实测：

```text
qa_today() = 2026-10-27
timezone('Asia/Shanghai','2026-10-27 15:59:59+00')::date = 2026-10-27
timezone('Asia/Shanghai','2026-10-27 16:00:00+00')::date = 2026-10-28
UTC today = 2026-10-27
```

即 UTC 16:00 是北京时间次日 00:00；修复后不再在北京时间 08:00 才换题。

### Flutter

1. `lib/features/home/light_interactions_controller.dart:186`
   - 新增纯函数 `nextShanghaiMidnight(DateTime now)`，按 UTC 16:00 计算下一次北京日界。
2. 同文件 `:195-209`
   - `_scheduleDayBoundary()` 在每次 `load` 后调度定时器；到点后 `refresh()` 重新拉取。
   - 定时器在 `dispose` 中取消（`:579`）。
3. `lib/features/home/home_screen.dart:97`
   - App 从后台恢复时触发 `_lightInteractions?.refresh()`；覆盖“App 长时间挂起跨过 00:00”的场景。
4. `lib/features/home/light_interactions_controller.dart:361-379`
   - `fetchQuestion()` 若拿到更新的日期，会同步更新 `TodayTogether.date` 和 `dailyQuestion`；避免首页卡片与答题弹层显示不同日期。
5. `lib/features/home/today_together_card.dart:137-146`
   - 卡片只在新取到的题目日期**晚于**卡片题时替换；避免旧请求回包覆盖新一天。
6. `lib/data/models/light_interactions.dart:201-213`
   - 新增 `TodayTogether.copyWith`，保留 misses/moods，局部更新日期与题目。

### 验证

- Dart 边界单测：`test/light_interactions_test.dart:164`，验证 `15:59:59Z -> 16:00Z`、`16:00Z -> 次日16:00Z`、`16:00:01Z -> 次日16:00Z`。
- 控制器回归测试：`test/today_together_test.dart:252`，验证旧摘要日期在新题返回后推进到新日期。
- `dayBoundaryEnabled: false` 仅用于 widget 测试，避免长定时器泄漏；生产默认值为 `true`。

## 五、答案解锁条件与 RLS

### 原问题

历史 `daily_answers_unlocked`（`20261024150000_v017_light_interactions.sql:401-417`）只按“不同作者数 >= 2”判断；退出成员、历史作者或其他空间的答案行可能参与计数。RLS 也只要求“解锁”即可读，不限制解锁后能读到谁的行。

### 修复方式

迁移 `:40-90`：

- `active_members`：该空间 `status='active' and left_at is null` 的成员。
- `active_answers`：只统计这些活跃成员在该日的答案作者。
- 返回 true 要求：
  - 调用者仍是活跃成员；
  - 活跃成员恰好 2 人；
  - 活跃答案作者恰好 2 人。
- 替换 RLS policy `couple_daily_answers_read_unlocked`：
  - 活跃成员才能读；
  - 自己答案始终可读；
  - 伴侣答案只有在 `daily_answers_unlocked` 为 true 且作者属于当前活跃伴侣时才可读。

`get_daily_question`、`submit_daily_answer`、`list_daily_qa_history`、`get_today_together` 的伴侣答案查询也全部改为限制在 `active_partner_profile_ids`，不再用任意 `author != uid` 扫描。

### 验证证据

1. **一方回答时另一方不可见**：A 提交后 `unlocked=false answered_count=1`；B 未回答前 `partner_answer=null`。
2. **双方完成才解锁**：B 提交后 `unlocked=true answered_count=2`；A 才看到 B 的答案。
3. **退出成员不能触发解锁**：本地构造 B（活跃）+ C（`left`，历史答案）的日期，`daily_answers_unlocked=false`，API `partner_answer=null`，RLS 只返回 B 的行，不返回 C。
4. **两个活跃成员可正常解锁**：补入 A 的历史答案后，`unlocked=true`；RLS 作者恰好为 A+B，排除 C；API 返回 A 的答案和 B 的伴侣答案，不返回 C。
5. 测试完成后已清理 P0 测试行；本地最终 `P0-% answers=0`，该空间成员数为 2。

## 六、Realtime 验证

- 脚本：`dist/daily_qa_p0_realtime.py`。
- 方法：非成员 C 订阅空间 `couple_daily_answers` 的 `postgres_changes`；A、B 依次提交答案。
- 结果：
  - C 加入 channel 的 reply 为 `status=ok`；
  - A 提交后等待 5 秒，`outsider_events=[]`；
  - B 提交后服务端 `unlocked=true`。
- 结论：本地 Supabase Realtime 未向非成员发送答案 payload；这不代表生产 Realtime 配置/负载/断线重连已全部验证，生产仍需 smoke。
- 结果文件：`dist/daily_qa_p0_realtime.json`。

## 七、本地测试环境与迁移状态

- 独立本地 Supabase Docker，非生产；REST `http://127.0.0.1:54321`。
- 真实 HS256 JWT 测试用户：smoke.a、smoke.b、smoke-c（历史/退出）、smoke-d、diag.probe。
- 迁移应用：
  - 先 `docker cp` + `psql -v ON_ERROR_STOP=1 -f` 应用，输出 `COMMIT`；
  - 再 `npx supabase migration up --local` 记录 ledger；ledger 最新项为：
    ```text
    20261027120000|v031_daily_qa_p0_hardening
    20261026130000|v030_notifications
    20261026100000|v030_comment_threads
    ```
- 本地最终数据核对：
  - `qa_today=2026-10-27`
  - 活跃题库 20
  - 每日题目 1 条（历史 `2026-10-24`）
  - 历史答案 2 条（`2026-10-24`）
  - P0 测试答案 0 条
  - 该空间成员 2 人

## 八、回归测试

### 静态分析与 Flutter 测试

```text
flutter analyze
No issues found!

flutter test -j 1
01:35 +637: All tests passed!
```

本轮新增/修改测试：

- `test/light_interactions_test.dart:164` 北京日界 UTC 16:00 边界；
- `test/today_together_test.dart:252` 新题推进旧摘要日期；
- `test/today_together_test.dart` 中所有带长定时器的 controller 传入 `dayBoundaryEnabled: false`，避免测试环境 pending timer 泄漏。

### REST / SQL / Realtime 证据

- `dist/daily_qa_p0_probe.json`：12/12 PASS（成员读取、非成员拒绝、直接 pick 拒绝且无写入、直接 delete 拒绝、A/B 解锁、RLS、未来日期拒绝）。
- 退出成员测试：`dist/p0_former_check_after.py` 等，全部 PASS；测试数据已清理。
- 嵌套删除测试：`dist/p0_nested_delete_test.sql`，全部 PASS，事务 rollback。
- 日界：SQL 查询（见第五节）。
- Realtime：`dist/daily_qa_p0_realtime.json`。

## 九、生产部署前备份方案

**本轮没有执行以下命令，也没有生产写入。** 经审批后，发布前应按此顺序执行：

1. 记录生产项目与当前迁移基线：
   - 项目 ref：`jkkwbguoslsndjepcrlw`
   - 当前生产 ledger：`20261026130000`（43/43）
   - 目标：新增 `20261027120000`，不修改历史迁移。
2. 新建目录：
   ```powershell
   $stamp = Get-Date -Format 'yyyyMMdd_HHmm'
   $dir = "F:\between-us-backups\${stamp}_v031_daily_qa"
   New-Item -ItemType Directory -Path $dir
   ```
3. 全量 public schema（结构）与 public 数据：
   ```powershell
   supabase db dump --project-ref jkkwbguoslsndjepcrlw --schema public -f "$dir\public_schema.sql"
   supabase db dump --project-ref jkkwbguoslsndjepcrlw --data-only --schema public -f "$dir\public_data.sql"
   ```
   若 CLI 版本参数不同，使用团队已验证的 Supabase CLI 版本；不要使用 `--debug` 输出密钥。
4. 额外备份本次直接相关表：
   ```powershell
   supabase db dump --project-ref jkkwbguoslsndjepcrlw --data-only `
     --schema public --table public.couple_question_bank `
     -f "$dir\qa_bank.sql"
   supabase db dump --project-ref jkkwbguoslsndjepcrlw --data-only `
     --schema public --table public.couple_daily_questions `
     -f "$dir\qa_questions.sql"
   supabase db dump --project-ref jkkwbguoslsndjepcrlw --data-only `
     --schema public --table public.couple_daily_answers `
     -f "$dir\qa_answers.sql"
   ```
5. 记录每个文件的 SHA-256，并确认文件非空；备份至少保留到验收通过后。
6. 说明：本方案的 public 备份足以恢复本次受影响的函数/policy/数据；不是完整灾难恢复（不含 `auth.users`、Storage 对象等）。如需完整灾备，必须另行备份 Auth/Storage，本轮未授权也未执行。

## 十、回滚方案

本次迁移**不改表结构、不插入/删除业务数据**，只替换函数、policy 和 EXECUTE 权限，因此回滚以对象级恢复为主：

1. 立即停止新的客户端 QA 写入（如发布过程中可临时 revoke `submit_daily_answer` 的 authenticated EXECUTE）。
2. 从历史迁移重新部署以下旧定义（不修改历史文件，只抽取/执行其 SQL）：
   - `20261024150000_v017_light_interactions.sql` 中的 `daily_answers_unlocked`、`pick_daily_question`、`get_daily_question`、`submit_daily_answer`、`list_daily_qa_history`、`get_today_together`、`couple_daily_answers_read_unlocked` policy；
   - `20260612120000_space_recovery_and_cleanup.sql` 中 `delete_closed_space` 的 `grant execute ... to authenticated`。
3. `drop function if exists public.qa_today();`
4. 验证：
   - `daily_answers_unlocked` 回到旧行为；
   - `delete_closed_space`/`pick_daily_question` 的 authenticated 权限恢复到迁移前；
   - QA 历史数据行数不变；
   - 客户端能正常读取旧题/历史。
5. 若对象级回滚失败，才考虑使用 `public_schema.sql` + `public_data.sql` 恢复；恢复 public schema 属于破坏性操作，必须单独审批，不能在发布窗口内自行执行。
6. 不由客户端直接调用旧 `delete_closed_space` 做“回滚测试”；生产删除函数测试仍禁止。

## 十一、剩余风险与未验证项

1. **生产未部署、未验证**：生产函数、policy、权限仍是迁移前状态；本报告不能表述为“生产已修复”。
2. **未在生产执行删除测试**：按约束没有调用生产删除函数；本地嵌套路径已用合成数据验证，但生产真实旧空间数据量/FK 情况未重放。
3. **真机/跨时区未测**：SQL 日界和 Dart 定时器已测；没有真实手机、不同系统时区、系统时钟偏差、前后台切换的端到端证据。
4. **定时器依赖设备时钟**：客户端按设备 UTC 时钟计算下一次 16:00Z；系统时钟严重偏差时会晚/早刷新，服务端仍以 `qa_today()` 为准，不能靠客户端伪造日期。建议后续用服务端时间或首次响应校准。
5. **`submit_daily_answer` 仍保留“昨天..今天”宽限**：这是为了不破坏跨日临界/慢请求的既有兼容；正常 UI 的答题弹层打开时会重新取服务端当天题，跨时区卡/弹层分叉已消除，但如果弹层跨过 00:00 且未刷新，仍可能提交昨天的题。建议 P1：提交前重新取题，或把服务端窗口收紧为仅今天；本轮没有扩大改动。
6. **Realtime**：本地只验证了非成员不收到答案事件；没有验证生产 Realtime 配置、断线重连、负载和所有表组合。
7. **`hashtext` 理论边界**：极小概率的 `abs(hashtext(...))` 整数溢出未处理；不影响本轮权限/隐私结论，可作为后续低优先级加固。
8. **迁移尚未提交/推送**：迁移和报告当前是工作区文件；未 commit，未 `supabase db push`，未构建/覆盖正式 APK。
9. 工作区存在与本任务无关的既有启动页改动（`lib/main.dart`、`lib/app/between_us_app.dart`）和其他未跟踪文件；本任务没有回退、提交或发布它们。

## 十二、审批请求

请审批以下生产动作（本轮未执行）：

1. 在生产执行备份并记录哈希；
2. 将 `20261027120000_v031_daily_qa_p0_hardening.sql` 纳入生产迁移；
3. 生产迁移后执行**只读** smoke：`qa_today` 日期、成员读取、历史题/答案行数、RLS 非成员拒绝；不在生产写入测试答案；
4. 真机跨时区/跨日验证另立窗口。

在收到明确生产发布授权前，停止在此处。

## 附录：关键路径

- 迁移：`supabase/migrations/20261027120000_v031_daily_qa_p0_hardening.sql`
- 历史 QA 定义：`supabase/migrations/20261024150000_v017_light_interactions.sql`
- 历史删除定义：`supabase/migrations/20260612120000_space_recovery_and_cleanup.sql`
- Flutter 控制器：`lib/features/home/light_interactions_controller.dart`
- 首页刷新：`lib/features/home/home_screen.dart`
- 卡片：`lib/features/home/today_together_card.dart`
- 模型：`lib/data/models/light_interactions.dart`
- 探针：`tools/device_ui/daily_qa_p0_probe.py`
- 报告：`docs/agent_handoff/DAILY_QA_P0_FIX_REPORT.md`
