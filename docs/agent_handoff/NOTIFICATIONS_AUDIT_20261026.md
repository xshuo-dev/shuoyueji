# 消息通知系统 · 只读工程审计（2026-10-26）

> 后续更新：本轮已加入 `flutter_local_notifications`、POST_NOTIFICATIONS、通知设置、
> 本地系统通知与点击路由。审计中的“无本地通知依赖”为审计时状态；最新报告见
> `release-delivery/Notifications-REPORT.md`。

## 1. Git / 工程

- 仓库：`F:\Between-Us`，当前分支 `master`。
- 审计时 HEAD：`d4fa9c1 docs(release): record comment upgrade APK verification and blockers`。
- 工作区仅保留历史未跟踪资料（ShuoYueJi kit、design kit 等），本轮新增改动尚未提交。
- Flutter：3.47.3 / Dart 3.13.3；Android applicationId `com.peakvision.between_us`。
- 正式签名：`android/key.properties` 存在，证书 SHA-256 `61277bce57e38eb049dc525d5ea2b62247099279070ec27ceacb949c0f315b75`（历史正式包一致）。
- 现有 release APK：`release-delivery/ShuoYueJi-Release-20261026.apk`（0.3.4+4014，评论升级；不含消息中心）。

## 2. 导航与页面

- `lib/app/app_shell.dart`：四 Tab（首页/日历/计划笔记/我们），`IndexedStack` 保持页面状态。
- 首页 `HomeScreen` 的 `_HomeHeader` 已有头像组合与伴侣活动提醒；新增铃铛入口使用 `onOpenNotifications` 可选回调，不改变四个底部入口。
- 消息中心采用 `Navigator.push` 覆盖页（非底部 Tab）；点击消息由 AppShell 切换 Tab，并把 `focusEntryType/focusEntryId` 传给计划笔记页。
- 计划笔记 `PlansNotesScreen` 支持计划/随记模式切换；已加入点击通知后的卡片滚动定位（`Scrollable.ensureVisible`）。

## 3. Supabase Auth / 情侣绑定 / RLS

- 认证：`AppController` 持有 `selfProfileId`、`currentSpaceId`、`memberCount`、`partnerDisplayName`；`hasActiveCoupleSpace` 要求两名 active 成员。
- 情侣空间：`couple_spaces` + `couple_memberships`（status active / left / removed，left_at 约束）。
- RLS 以 `auth.uid()` 和 `is_active_couple_member(space, uid)` 为核心；计划/笔记/评论已有 RLS。
- 生产项目 `jkkwbguoslsndjepcrlw`（东京）：**41 个迁移已应用**；待应用：
  - `20261026100000_v030_comment_threads.sql`
  - `20261026130000_v030_notifications.sql`

## 4. 现有业务模型

- 计划：`plans(id, couple_space_id, created_by, title, body, status, updated_at, deleted_at)`
- 随记：`notes(id, couple_space_id, author_profile_id, body, authored_at, updated_at, deleted_at)`
- 评论：`entry_comments`（已有表；本地已扩展 `parent_comment_id/reply_to_profile_id`）
- 纪念日：`anniversaries(id, couple_space_id, type, title, date, is_custom)`
- 日历：`calendar_events`（日期、纪念日/约会/提醒等）
- 通知相关表：审计前 **不存在** `notifications`、`user_push_tokens`、`notification_preferences`、`notification_delivery_logs`。
- 已有 `profiles.notification_preview_enabled` 布尔字段，仅控制设置页文案/预览偏好，无系统推送接入。

## 5. Android / 推送能力

- `AndroidManifest.xml`：仅有 `INTERNET` 权限；**没有** `POST_NOTIFICATIONS`、FirebaseMessagingService、通知渠道配置。
- `pubspec.yaml`：**没有** `firebase_core` / `firebase_messaging` / `flutter_local_notifications`。
- 工程内无 `google-services.json`、无 `google-services` Gradle 插件、无 Firebase options。
- 因此本轮**无法真实初始化 FCM**，也不能生成有效 token；服务端 FCM 凭据同样未提供。
- 现有 Edge Functions：`delete-account`、`send-recovery-email-otp`；无推送 dispatcher。

## 6. Realtime 与数据刷新

- `AppController._subscribeToRealtime` 已订阅 couple_spaces/memberships/calendar/plans/notes/anniversaries/cycle/covers 等。
- 本轮新增：
  - `notifications` Realtime 订阅（按 `recipient_profile_id` 过滤）；
  - 未读计数 `notificationUnreadCount`，首页铃铛显示 99+；
  - 消息中心监听 controller revision 主动刷新。
- 断线/resume：控制器有 socket reopen/rejoin；消息中心可下拉刷新；未读计数在 resume/pull 时重新查询。

## 7. 本地与生产数据库状态

- 本地 Docker Supabase：已应用评论线程迁移 + 通知迁移；四张通知表/函数/触发器/RLS 已建立。
- 生产：未执行上述两个迁移；未伪称线上可用。

## 8. 结论

- **可独立完成**：消息中心、首页铃铛、通知持久化/生成/RLS/Realtime、通知相关 SQL/本地测试。
- **需要授权**：生产迁移（评论线程 + 通知）。
- **受凭据阻塞**：FCM/厂商推送、后台/锁屏/终止态通知、真实推送送达。
- **无法确认**：真实目标手机型号与中国大陆厂商通道选型；没有真机推送验证环境。
