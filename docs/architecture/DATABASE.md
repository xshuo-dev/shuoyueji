# 数据库规划

这份文档用于约束当前产品方向下的数据模型、共享边界和敏感数据规则。

## 当前数据模型目标

当前产品围绕 4 个主界面构建：

- 首页
- 日历
- 计划笔记
- 我们

因此，数据结构也应围绕以下几类对象设计：

- 双人共享空间
- 日历事件
- 未定日期的计划
- 自由随记
- 个人偏好与共享设置
- 经期记录等敏感数据

## 设计原则

- 每条共享数据都必须属于一个 `couple_space`
- 个人偏好数据归个人所有，不归共享空间所有
- 日历、计划、随记的数据边界必须与页面边界保持一致
- 健康与敏感数据默认谨慎，不能默认完全共享
- 删除行为优先采用软删除策略，防止误操作
- 单人态采用能力白名单；白名单外默认不可用
- 除个人资料和个人偏好外，业务数据不得以 `profiles` 作为主归属
- 计划、随记、日历事件、空间状态等业务数据的主归属必须是有效双人空间的 `couple_space_id`
- `created_by`、`author_profile_id`、`updated_by` 等用户字段只表达作者或操作人，不表达业务数据归属
- 不设计“单人业务数据未来自动合并到双人空间”的默认路径

## 单人态与双人态的数据边界

单人态不是完整业务模式，而是进入双人空间前的过渡状态。数据库和前端都应采用白名单思维。

单人态仅允许产生或更新：

- 当前用户自己的 `profiles` 字段
- 当前用户自己的个人偏好
- 邀请流程所需的 `couple_space`、`couple_membership`、`couple_invite` 关系数据

白名单外默认不可写。计划、随记、日历事件、空间状态详情等业务数据，不应在单人态创建个人版本，也不应先挂在 `profiles.id` 下等待未来合并。

双人态才开放共享业务数据写入。判断标准不应只是“用户有 `currentSpaceId`”，还应确认该空间已经进入有效双人状态，例如 `couple_spaces.status = 'active'` 且存在两个活跃成员。

## 核心表

### `profiles`

用途：

- 存放用户个人资料与个人偏好

建议字段：

- `id uuid primary key`
- `display_name text not null`
- `gender text not null default 'unset'`（约束 check in ('male', 'female', 'unset')；`unset` 只用于兼容历史账号，新注册收尾时必须显式选择）
- `birthday date null`（可选，用于生日提醒）
- `avatar_url text null`
- `timezone text not null`
- `preferred_locale text not null default 'zh-CN'`
- `theme_preference text not null default 'system'`
- `notification_preview_enabled boolean not null default false`
- `cycle_sharing_enabled boolean not null default false`
- `has_password boolean not null default false`
- `created_at timestamptz not null`
- `updated_at timestamptz not null`

说明：

- 第一轮落地时，直接在现有 `profiles` 表上追加 `gender` 与 `birthday` 两列；已有用户通过 `gender default 'unset'` 兼容，后续由登录后引导补填
- `gender` 决定功能权限：仅 'female' 用户可记录经期，'male' 用户只能查看（需对方授权）
- `birthday` 用于生日倒计时和提醒功能
- `preferred_locale` 只影响该用户自己的界面语言
- 多语言扩展规划中，`preferred_locale` 的目标取值为 `zh-CN`、`zh-TW`、`en`、`ja`、`ko`；上线前允许新语言阶段性 fallback，但不能出现空字符串或无法恢复的偏好值
- `theme_preference` 只影响该用户自己的主题
- `cycle_sharing_enabled` 用于表达该用户是否愿意把经期相关内容共享给伴侣
- `has_password` 用于表达当前账号是否已设置密码登录能力；新注册用户在验证码验证通过后，只有当密码、昵称、性别一起写入完成并把 `has_password` 置为 `true`，才算注册闭环完成
- App 侧用 `has_password` 配合 `display_name` / `gender` 判断去向：`!has_password` 且昵称或性别未完成时，回到注册收尾页；`has_password == true` 但昵称或性别缺失时，进入历史资料补全页
- `profiles` 不承载计划、随记、日历事件、空间状态等业务数据的主归属

账号安全字段：

- `recovery_email text null`
- `recovery_email_verified_at timestamptz null`
- `recovery_email_pending text null`

辅助邮箱是当前用户的账号安全属性，不进入 Supabase Auth 的 `email` 字段，也不作为登录凭证。第一版把已验证邮箱和待验证展示状态放在 `profiles`，原因是当前只允许每个账号有一个辅助邮箱，生命周期和 profile 一致，沿用现有 `get_my_profile()` 加载路径更简单。验证码 hash 和过期时间不放在 `profiles`，而是放入 `private.account_recovery_email_challenges`，避免历史 `profiles` 读权限让客户端通过 Data API 读到可离线爆破的 OTP hash。

私有挑战表：

- `profile_id uuid primary key references public.profiles(id) on delete cascade`
- `recovery_email_pending text not null`
- `otp_hash text not null`
- `expires_at timestamptz not null`
- `created_at timestamptz not null`

写入规则：

- Flutter 不直接更新辅助邮箱列。
- `authenticated` 只能列级更新公开允许的个人资料 / 偏好字段，不能直接写 `recovery_email*` 字段。
- `private.account_recovery_email_challenges` 对 `anon` / `authenticated` revoke all，只允许服务端受控逻辑访问。
- 绑定 / 更换的产品入口必须通过 Edge Function `send-recovery-email-otp` 发送验证码，再通过 `verify_recovery_email_change(p_token text)` 完成验证；兼容 RPC `request_recovery_email_change(p_email text)` 仍不返回明文 token。
- Flutter 入口不接受也不传递 user id；Edge Function 从当前 JWT 取 `auth.getUser()`，再用服务端 service role 调 `create_recovery_email_challenge_for_service(p_user_id, p_email)`。
- `recovery_email` 对未注销账号有部分唯一索引，保证一个已验证辅助邮箱不能被多个账号占用。
- `recovery_email_pending` 不做唯一占用，只建查询索引；验证成功写入 `recovery_email` 时再次检查唯一性，避免用户输错邮箱后长期锁住别人邮箱。
- 验证 token 由数据库生成，私有表保存 SHA-256 hash 和 15 分钟过期时间；`get_my_profile()` 只返回已验证邮箱和 pending 邮箱，不返回 hash、过期时间或明文 token。
- 开发环境验证码由 `send-recovery-email-otp` 发到本地 Supabase Inbucket，地址是 `http://127.0.0.1:54324/`；Flutter 只收到 pending 邮箱和过期时间，不收到明文 token。
- 私测 / 生产前必须把 Inbucket SMTP 替换为真实服务端邮件发送能力；邮件服务商密钥只能放在 Edge Function secrets 或服务端环境，不能进入 Flutter。

### `couple_spaces`

用途：

- 存放两个人之间唯一的共享空间

建议字段：

- `id uuid primary key`
- `created_by uuid not null`
- `space_name text null`
- `status text not null`
- `created_at timestamptz not null`
- `updated_at timestamptz not null`
- `closed_at timestamptz null`

### `couple_memberships`

用途：

- 存放用户与 `couple_space` 的关系

建议字段：

- `id uuid primary key`
- `couple_space_id uuid not null`
- `profile_id uuid not null`
- `role text not null`
- `status text not null`
- `joined_at timestamptz not null`
- `left_at timestamptz null`

约束：

- 一个用户同时最多只有一个活跃的 `couple_space membership`
- 一个 `couple_space` 同时最多只有两个活跃成员
- `pending_partner` 状态只用于邀请与成员关系准备，不开放计划、随记、日历事件等业务写入
- `active` 状态才代表有效双人空间，可作为共享业务数据写入容器

### `couple_invites`

用途：

- 存放邀请第二位成员加入的记录

建议字段：

- `id uuid primary key`
- `couple_space_id uuid not null`
- `created_by uuid not null`
- `code_hash text not null`
- `expires_at timestamptz not null`
- `accepted_by uuid null`
- `accepted_at timestamptz null`
- `revoked_at timestamptz null`

### `anniversaries`

用途：

- 存放纪念日信息（相识纪念日、恋爱纪念日、自定义纪念日）

建议字段：

- `id uuid primary key`
- `couple_space_id uuid not null`
- `type text not null` — `first_met`（相识）、`relationship_start`（恋爱）、`custom`（自定义）
- `title text not null`
- `date date not null`
- `is_custom boolean not null default false`
- `created_at timestamptz not null`
- `updated_at timestamptz not null`

说明：

- 空间创建时自动预置 `first_met` 和 `relationship_start` 两条固有纪念日
- 用户最多可添加 2 条自定义纪念日
- 在一起天数基于 `type = 'relationship_start'` 的纪念日计算
- RLS 策略：同一 `couple_space` 的活跃成员可读写

### `calendar_events`

用途：

- 存放所有已确定日期或时间的共享内容

承载内容类型：

- 约会安排
- 提醒
- 已经确定日期的计划

建议字段：

- `id uuid primary key`
- `couple_space_id uuid not null`
- `created_by uuid not null`
- `event_type text not null`
- `title text not null`
- `description text null`
- `starts_at timestamptz not null`
- `ends_at timestamptz null`
- `all_day boolean not null default true`
- `recurrence text not null default 'none'`
- `source_plan_id uuid null`
- `created_at timestamptz not null`
- `updated_at timestamptz not null`
- `deleted_at timestamptz null`

规则：

- 只有明确绑定日期或时间的内容进入 `calendar_events`
- `event_type` 支持：`date_plan`（约会）、`reminder`（提醒）
- 纪念日已独立到 `anniversaries` 表，不再使用 `calendar_events`
- 如果事件来自计划笔记，应记录 `source_plan_id`
- `calendar_events` 必须归属于有效双人空间，不能归属于个人 profile
- 单人态不创建个人版日历事件

### `plans`

用途：

- 存放还没有明确日期的计划

建议字段：

- `id uuid primary key`
- `couple_space_id uuid not null`
- `created_by uuid not null`
- `title text not null`
- `body text null`
- `status text not null`
- `scheduled_event_id uuid null`
- `created_at timestamptz not null`
- `updated_at timestamptz not null`
- `deleted_at timestamptz null`

规则：

- `plans` 只放未绑定日期的计划
- 一旦计划进入日历，可以关联 `scheduled_event_id`
- 首版 `status` 建议支持：`idea`、`discussing`、`scheduled`、`done`、`archived`
- 计划是双人协作内容，不要求只允许作者编辑
- `plans` 必须归属于有效双人空间，不能归属于个人 profile
- 单人态不创建个人版计划

### `notes`

用途：

- 存放自由随记和轻量共享日记

建议字段：

- `id uuid primary key`
- `couple_space_id uuid not null`
- `author_profile_id uuid not null`
- `body text not null`
- `authored_at timestamptz not null`
- `author_local_date date not null`
- `created_at timestamptz not null`
- `updated_at timestamptz not null`
- `deleted_at timestamptz null`

规则：

- `notes` 用于自由记录，不要求绑定日期
- 双方都能看，但默认仅作者本人可编辑或删除
- 首版不强制“每天几条”的规则
- 首版不引入连续打卡逻辑
- `notes` 必须归属于有效双人空间，不能归属于个人 profile；`author_profile_id` 只表示作者
- 单人态不创建个人版随记

### `cycle_records`

用途：

- 存放经期记录等高敏感生活数据

建议字段：

- `id uuid primary key`
- `couple_space_id uuid not null`
- `owner_profile_id uuid not null`
- `period_start_date date not null`
- `period_end_date date null`
- `note text null`
- `shared_with_partner boolean not null default false`
- `created_at timestamptz not null`
- `updated_at timestamptz not null`
- `deleted_at timestamptz null`

规则：

- 经期记录属于 `owner_profile_id`
- 只有记录者本人可以创建、编辑、删除
- 只有在 `shared_with_partner = true` 时，伴侣才可查看
- 首版只做手动记录，不做复杂预测

### `couple_space_exit_requests`

用途：

- 存放双人空间退出请求的生命周期记录
- 支持"A 发起退出请求，B 同意后关闭空间"的最小闭环

建议字段：

- `id uuid primary key`
- `couple_space_id uuid not null references couple_spaces(id)`
- `requested_by uuid not null references profiles(id)`
- `status text not null default 'pending'`
  - `pending`：等待对方审批
  - `approved`：对方已同意，空间已关闭
  - `cancelled`：发起方取消（预留，本轮未实现取消 RPC）
- `request_count int not null default 1`（预留：记录同一空间累计发起次数，用于后续强制退出判断）
- `requested_at timestamptz not null default now()`
- `responded_by uuid references profiles(id)`
- `responded_at timestamptz`
- `created_at timestamptz not null default now()`
- `updated_at timestamptz not null default now()`

约束：

- 同一个 `couple_space_id` 同一时间最多只有一个 `status = 'pending'` 的退出请求（部分唯一索引）
- `requested_by` 必须是该空间的 active member（由 RPC `request_couple_space_exit()` 保证）
- 审批人不能是 `requested_by`（由 RPC `approve_couple_space_exit()` 保证）
- 只有 active 双人空间才能发起退出请求（由 RPC 保证）

RLS 方向：

- active couple space 成员可以读取自己空间的退出请求
- 不开放客户端直接 insert/update/delete，所有变更通过 SECURITY DEFINER RPC 执行

## Row Level Security 方向

`RLS` 应确保以下原则成立：

- 用户可以读取和更新自己的 `profiles` 行
- 当前已支持用户读取和更新自己的 `display_name`、`gender`、`birthday` 以及个人偏好字段
- 同一 `couple_space` 的活跃成员可通过 `get_partner_public_profile()` 函数读取对方的 `display_name` 和 `avatar_url`（migration `20260604100000`）。不直接开放 RLS 行策略读取 profiles 整行，避免暴露 `gender`/`birthday` 等敏感字段
- 对方 `gender` / `birthday` 不能默认扩大暴露范围；如需展示，必须先确认产品边界和 RLS 策略
- 用户只能修改自己的语言、主题、时区和通知偏好
- 活跃成员才能读取所在 `couple_space`
- 活跃成员才能读取 `calendar_events`、`plans`、`notes`
- 活跃成员可以共同创建和维护 `calendar_events`
- 活跃成员可以共同维护 `plans`
- `notes` 仅作者本人可更新或删除
- `cycle_records` 仅记录者本人可更新或删除
- 伴侣只有在 `shared_with_partner = true` 时才可读取 `cycle_records`
- 已解绑或已关闭的空间，除非存在专门恢复流，否则应阻止新的写入
- 共享业务数据写入应要求有效双人空间；`pending_partner` 空间不应允许创建 `calendar_events`、`plans`、`notes`
- 已通过 `is_active_couple_member()` 函数和 migration `20260603100000` + `20260603120000` 实施：只有 `status = 'active'` 且拥有两名活跃成员的空间，其成员才能 select/insert/update 共享业务数据
- RLS 与前端 guard 都不应把 `profile_id` 当作计划、随记、日历事件的主归属依据
- `couple_space_exit_requests` 仅允许 active couple space 成员读取（select），不开放客户端直接写入，所有创建和审批通过 SECURITY DEFINER RPC 完成

## 页面与数据的对应关系

- `首页`
  - 读取 `calendar_events` 的近期数据
  - 读取 `plans` 的待推进数据
  - 读取 `notes` 的最近一条记录
  - 读取 `couple_spaces` 的基础信息

- `日历`
  - 主要读取 `calendar_events`
  - 后续可读取 `cycle_records` 的共享可见数据

- `计划笔记`
  - `计划` 子区读取 `plans`
  - `随记` 子区读取 `notes`

- `我们`
  - 读取和更新 `profiles`
  - 读取 `couple_spaces`、`couple_memberships`、`couple_invites`
  - 后续承接敏感数据共享开关

## 邀请流程规则

1. 用户 A 登录后创建一个 `couple_space`
2. 用户 A 成为 `owner`
3. 用户 A 创建邀请
4. 用户 B 接受邀请并成为 `partner`
5. 空间进入 `active`

邀请流程是单人态白名单内的例外能力。它可以使用 `pending_partner` 空间承接邀请生命周期，但不能因此开放计划、随记、日历事件等共享业务写入。

必须处理的失败场景：

- 邀请过期
- 邀请撤销
- 用户已属于另一个活跃空间
- 目标空间成员已满

## 解绑、导出与删除规则

- 解绑后，被移除成员必须立即失去未来共享访问权限
- 永久删除前必须先支持导出
- 永久删除必须是显式行为，不能是解绑副作用
- 首版优先用软删除，减少误删风险
- 解除双人空间时，默认应关闭当前 `couple_space` 并阻止双方继续读写该空间的共享业务数据，而不是物理删除计划、随记、日历事件等历史数据
- 历史共享数据应进入不可见 / 归档状态；如需永久删除，必须设计独立的危险操作、明确确认和审计记录
- 后续解除流程需要可追踪状态：发起人、接收人、发起次数、同意 / 拒绝 / 超时结果、关闭时间
- 产品规划中的解除规则为：双方同意则关闭；对方拒绝则保留；同一方连续 3 次发起且均被拒绝后可强制关闭；对方 24 小时无操作则自动关闭

### 退出请求机制（已实现 MVP）

通过 `couple_space_exit_requests` 表和两个 RPC 实现最小退出闭环：

1. 用户 A 调用 `request_couple_space_exit()` 发起退出请求
2. 请求进入 `pending` 状态
3. 用户 B 调用 `approve_couple_space_exit(request_id)` 同意退出
4. 空间 `couple_spaces.status` 更新为 `closed`，设 `closed_at`
5. 双方 `couple_memberships.status` 更新为 `left`，设 `left_at`
6. 共享业务数据（`calendar_events`、`plans`、`notes`）不物理删除，随空间关闭自然不可见
7. AppController 刷新后双方回到单人态

本轮未实现的能力（留到后续阶段）：

- 对方拒绝退出请求
- 同一方连续 3 次被拒绝后强制关闭
- 对方 24 小时无操作自动关闭
- 发起方取消已发出的退出请求

## 敏感数据特殊规则

经期记录属于健康与隐私敏感数据，产品和数据库都必须遵守：

- 默认不共享
- 记录者本人拥有绝对控制权
- 共享必须显式开启
- 共享后对方只能查看，不应默认获得编辑权
- 首版不在数据库层承载医疗建议、预测模型或过度复杂的生理统计

## v0.1.7 轻互动数据层（2026-10-24，本地迁移 `20261024150000_v017_light_interactions.sql`）

四组轻互动全部由 SECURITY DEFINER RPC 写入，客户端只有 SELECT 权限；频率限制、去重、解锁条件都在服务端判定，改客户端无法绕过。

### 想你了 `couple_misses`

- 字段：`couple_space_id`、`sender_profile_id`、`recipient_profile_id`、`note`（≤120 字）、`client_request_id`（唯一）、`created_at`、`seen_at`
- 写入：`send_couple_miss(space, client_request_id, note)`
  - `client_request_id` 幂等：同一次请求重试返回原记录，不重复插入
  - 同一发送者 60 秒内第二次发送返回 `miss_rate_limited`
  - 对方未加入时返回 `partner_not_joined`
- 已读：`mark_couple_misses_seen(space)` 只更新 `recipient_profile_id = auth.uid()` 的行
- RLS：仅当前情侣空间的 active member 可读；无 INSERT/UPDATE/DELETE 权限
- Realtime：已加入 `supabase_realtime`

### 今日心情 `couple_moods`

- 每人每天一行：`unique (couple_space_id, author_profile_id, mood_date)`
- `mood_key`：happy / calm / tired / sad / missing / excited / grateful / quiet
- `visibility`：`private` / `shared`；RLS 只允许作者本人或 `shared` 心情被伴侣读取
- 写入：`set_couple_mood(...)`（当天 ±1 天内可改）、`withdraw_couple_mood(...)`（撤回自己的当天心情）
- Realtime：已加入 `supabase_realtime`

### 每日恋爱问答

> v0.3.1（P0）与 v0.3.3（V2.0）已重写本节；下面是最新口径，历史描述见文末「v0.3.3 每日问答 V2.0」。

- `couple_question_bank`：题库（365 条，中文，`category` 七分类 + `difficulty` 1..3，`sort_index` 排序）
- `couple_daily_questions`：每个空间每天一道；选题由 `qa_candidate_question()` 的「最久未使用 → 分类轮换 → 哈希」三级排序决定，`pick_daily_question()` 用事务级 advisory lock 串行化并发
- `couple_daily_answers`：每人每天一条答案（≤500 字）
- `get_daily_question(space, date)`：返回题干、自己的答案、是否解锁，以及服务端 `server_today`；**对方答案只有当前两名活跃成员都提交后才返回**
- `submit_daily_answer(...)`：昨天与今天可提交/修改（服务端 `qa_today()` = Asia/Shanghai）；一旦解锁则拒绝再改；响应含 `server_today` 与 `date_stale`
- `list_daily_qa_history_page(space, before_date, limit)`：游标分页（每页 1..60，可翻页到底），`list_daily_qa_history(space, limit)` 保留为兼容包装
- `get_daily_qa_day(space, date)` / `list_daily_qa_month(space, month_start)`：单日详情与月度标记，供「按日期看」使用
- RLS：`couple_daily_answers` 的 SELECT 只允许作者本人，或 `daily_answers_unlocked()` 为真且作者属于 `active_partner_profile_ids()` 时读取对方答案；RPC 与 RLS 共用同一判定
- Realtime：**`couple_daily_answers` 已移出发布**（避免未解锁答案进 payload），客户端改订阅受控信号表 `couple_qa_events`

### 首页摘要 `get_today_together(space)`

一次返回：未读“想你了”数量、我近一天的发送数、我的今日心情、对方今日 `shared` 心情（`private` 不返回）、当日问答（含解锁状态）。首页不得自行推断对方私密内容。

## v0.2.0 共同回忆数据层（2026-10-24，本地迁移 `20261024160000_v020_shared_memories.sql`）

### 时光信箱 `couple_time_letters`

- 字段：`author_profile_id`、`recipient_profile_id`、`title`、`body`（≤4000 字）、`deliver_at`、`opened_at`、`deleted_at`、`revision`
- **服务端时间解锁**：PostgREST 直读的 RLS 条件是 `author = auth.uid() OR now() >= deliver_at`；`open_time_letter()` 再次用数据库 `now()` 校验。客户端修改手机时间无法提前打开。
- 写入：`create_time_letter`（解锁时间限定在 10 分钟～5 年后）、`update_time_letter`（作者本人、投递前、`revision` 乐观锁）、`delete_time_letter`（投递前软删除）
- 读取：`list_time_letters` 对未到期且非作者的信只返回元数据（`sealed=true`，`title/body` 为 null）；`time_letter_summary` 提供密封/可读/已打开计数
- Realtime：已加入 `supabase_realtime`

### 一起完成的 100 件事 `couple_bucket_items`

- 字段：`title`、`note`、`completed_at`、`completed_by`、`photo_path`、`sort_index`、`revision`、`deleted_at`
- 双方均可新增/编辑/完成；写入全部走 RPC，`update_bucket_item`/`delete_bucket_item` 用 `revision` 做乐观锁，过期写入返回 `bucket_conflict`
- `bucket_progress` 返回 `{total, completed}` 供首页/入口展示
- 完成照片存放在既有 `note-images` 私有桶，`photo_path` 只存路径

### 我们的时光轴 `get_memory_timeline`

聚合真实记录，不编造内容，返回 `(id, kind, occurred_on, title, subtitle, image_count, ref_table)` 的 JSON 数组：

| kind | 来源 |
|---|---|
| `note` | `notes`（含 `image_paths` 张数） |
| `event` | `calendar_events`（约会/提醒/日历纪念日） |
| `anniversary` | `anniversaries` 记录日期 |
| `photo` | `couple_cover_photos` 封面相册照片 |
| `wish_completed` | `couple_bucket_items` 已完成项（含完成照片） |

支持 `p_year` / `p_month` 过滤与 `p_limit`（≤500），只返回当前空间 active member 可见的数据。

> 2026-10-24 追加迁移 `20261024170000_v020_timeline_detail.sql`：每条记录补充 `detail`（随记正文 / 事件描述 / 愿望备注；纪念日表没有描述列，故为 null）与 `image_paths`，供「进入原始内容详情」使用；照片条目的 `image_paths` 为封面相册的存储路径。

## v0.3.0 长期体验数据层（2026-10-24，本地迁移 `20261024180000_v030_longterm.sql`）

### 年度报告 `get_annual_report(space, year)`

只统计真实记录，不编造：

- 随记数量与字数、封面照片数、日历事件数（含约会数）、完成心愿数、心愿总数；
- 信件写入/拆开数量；
- 当年的纪念日清单；
- 12 个月的活跃分布（`months`，没有记录的月份不出现）；
- 最近一条随记摘要、最近完成的心愿标题；
- `first_record_date` 与 `days_together`（按 `relationship_start` 纪念日起算）。

### 节日惊喜 `get_upcoming_festivals(space, days)`

返回未来 `days` 天内、按日期排序的节日列表，来源仅三类：

- `anniversary`：纪念日的年度重复日期；
- `birthday`：双人成员在 `profiles.birthday` 记录的生日（未填写则不出现）；
- `festival`：固定日期（2.14 情人节、5.20、5.21、12.24 平安夜、12.25 圣诞节）。

明确限制：**不含农历节日**（七夕、中秋等暂未接入），接口以 `source` 区分来源，前端不得伪造。

### 回忆导出 `export_memory_bundle(space)`

- 返回 `{schema_version, generated_at, checksum_sha256, payload}`；`checksum_sha256` 由数据库对 payload 规范文本计算，客户端原样保存以便日后校验；
- payload 含 `notes`（正文 + 图片路径）、`cover_photos`（存储路径）、`calendar_events`、`anniversaries`、`bucket_items`（含完成照片路径）、`time_letters`、`timeline`；
- **密封信件只导出元数据**：`sealed=true` 时 `title/body` 为 null，与服务端时间解锁规则一致；
- 客户端写入应用文档目录（`path_provider`），不上传任何第三方服务；图片二进制打包与 ZIP 校验留作后续。

## v0.3.3 每日问答 V2.0（2026-10-28，本地迁移 `20261029000000_v033_daily_qa_v2.sql`）

依赖顺序：`20261027120000_v031`（P0 加固）→ `20261028120000_v032`（评论，可选）→ `20261029000000_v033`（本层）。v033 在有无 v032 两种库上都能应用：评论相关字段用 `qa_entry_comments_available()` 探测，缺列时整页 `comment_count/has_comments` 退化为 0/false。

### 题库与编号

- `couple_question_bank` 增 `category text`（七类：甜蜜日常 / 深入了解 / 恋爱回忆 / 共同未来 / 趣味脑洞 / 情感表达 / 生活习惯）与 `difficulty smallint`（1..3）；原有 20 道保留原 `id/prompt/sort_index` 并补分类，新增 345 道接在 `sort_index` 21..365；当前分布 70/65/55/55/50/45/25 = 365。
- 迁移末尾有闸门：`total/active` 不足 365 或存在 `category is null` 时直接 `raise exception`，防止半成品题库上线。

### 选题算法

`qa_candidate_question(space, date, min_gap_days)`（内部函数，`authenticated` 不可执行）取候选：

1. `order by last_used_on asc nulls first`（先用尽未用过的题，保证题库足够时 365 天不重复）；
2. 其次 `category is not distinct from 前一天分类 asc`（尽量不连续两天同分类）；
3. 最后 `hashtextextended('daily_qa:space:date:id')` 定序（同日并发/重算可重现）。

`pick_daily_question(space, date)` 先返回已存在行（历史题永不被改写，无需登录），否则校验 `auth.uid()`、活跃成员与 `qa_today()-1 .. qa_today()` 日期窗口，取 `pg_advisory_xact_lock(hashtextextended('daily_qa:space:date'))` 串行化并发，锁后复查，再按 90 天 → 364 天 → 0 天（题库耗尽降级为轮转）三级取候选。

### 日期系统

- `qa_today()` = `timezone('Asia/Shanghai', now())::date`，`stable security definer`，只授 `postgres` 与 `service_role`；`anon/authenticated` 不可执行。
- 所有问答 RPC 都返回 `server_today`，客户端以它作为“今天”，不再用设备本地日期写入；`submit_daily_answer` 额外返回 `date_stale`，客户端收到后做一次静默刷新。

### 解锁与可见性

- `daily_answers_unlocked(space, date)`：当前空间活跃成员恰 2 人、且这 2 人都已提交当天答案才为真（退出成员的历史答案不计入）；策略 `couple_daily_answers_read_unlocked` 同时要求作者属于 `active_partner_profile_ids()`。
- 往期分页/单日/月份三个 RPC 同步计算 `unlocked`，未解锁日不返回对方答案，也不返回评论数。

### Realtime 收窄

- `couple_daily_answers` 从 `supabase_realtime` 发布中移除，避免未解锁答案出现在 WAL payload；新增受控信号表 `couple_qa_events(couple_space_id, question_date, kind ∈ question_issued|answer_submitted|answers_unlocked, actor_profile_id, created_at)`，只授 `select`，RLS 走 `is_active_couple_member`，由 `emit_couple_qa_event()`（不可执行给客户端）在选题/提交/解锁时写入，信号失败不影响答案写入；60 天前的信号行自动清理。客户端只把 signal 当“该重拉了”的信号，不读答案内容。

### 回滚

对象级回滚即可：从 `20261027120000_v031` 与 `20261024150000_v017` 重放被试写的 4 个 RPC（`get_daily_question`/`submit_daily_answer`/`list_daily_qa_history`/`get_today_together`）与 `pick_daily_question` 旧定义，`drop function public.qa_today()`、`drop function public.qa_candidate_question(uuid,date,integer)`、`drop function public.qa_entry_comments_available()`、`drop table public.couple_qa_events`，并 `alter publication supabase_realtime add table public.couple_daily_answers`；题库新增 345 行可保留（不影响旧函数），不删任何历史答案。

