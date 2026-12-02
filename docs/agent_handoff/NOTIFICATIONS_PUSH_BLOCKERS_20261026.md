# 推送服务阻塞与集成接口（2026-10-26）

> 后续更新：本地 Android 系统通知（flutter_local_notifications）、通知渠道、权限、
> 设置开关、点击与冷启动路由已实现并通过模拟器前台验收。
> **远程推送（FCM/厂商）仍未接入**；后台/锁屏/终止态接收不保证。最新报告见
> `release-delivery/Notifications-REPORT.md`。

## 结论

**系统推送 / 后台 / 锁屏通知在本轮无法完成。**
已完成的仅是 **App 内持久化通知 + 首页铃铛 + 消息中心 + Realtime**。
未接通 FCM，未生成任何真实推送 token，未向真实手机发送系统通知。

## 1. FCM 缺失项（审计证据）

- 工程无 `firebase_core` / `firebase_messaging` 依赖。
- 无 `android/app/google-services.json`。
- `AndroidManifest.xml` 无 `POST_NOTIFICATIONS`、无 FirebaseMessagingService、无通知渠道。
- 无 Firebase 项目配置、服务账号 JSON、FCM 发送凭据。
- 未在 Firebase 控制台注册 Android 包 `com.peakvision.between_us` 与正式签名指纹。

在缺少上述配置时：
- 不能初始化 Firebase；
- 不能获取/刷新 FCM token；
- 不能发送或验证后台/锁屏通知；
- **不得宣称推送完成**，也不得把服务账号密钥放进 APK 或 Git。

## 2. 中国大陆 Android 兼容评估

目标设备型号尚未提供，以下按常见情况评估：

| 通道 | 条件 | 结论 |
|---|---|---|
| FCM | 需要 Google Play 服务、Google 账号、海外网络 | 国内大量设备无 GMS/不可靠；不可作为唯一方案 |
| 华为 HMS Push | 华为开发者账号、AppGallery Connect 配置、HMS SDK | 无凭据，阻塞 |
| 荣耀 Push | 荣耀开发者平台账号、对应设备 | 无凭据，阻塞 |
| 小米 Mi Push | 小米开放平台账号、应用签名/包名登记、服务端密钥 | 无凭据，阻塞 |
| OPPO / OnePlus Push | OPPO 开放平台账号、应用审核、服务端凭据 | 无凭据，阻塞 |
| vivo Push | vivo 开放平台账号、应用审核、服务端凭据 | 无凭据，阻塞 |
| 聚合推送（个推/极光/友盟等） | 账号、应用 key、审核、可能企业资质 | 无凭据，阻塞 |

**最小可行路径：**

1. **现在可用**：App 内 Realtime 通知、首页铃铛、消息中心、已读同步（本轮已实现）。
2. **给有 GMS 的设备**：接入 FCM；需要用户提供 Firebase 项目与 `google-services.json`，服务账号 JSON 仅放服务端。
3. **国内无 GMS 设备**：按目标机型选择 HMS/小米/OPPO/vivo 或聚合推送；需要用户提供目标手机型号与各平台账号/应用审核。
4. 在凭据到位前，只能保留客户端 token 登记接口与服务端 dispatcher 契约，不伪造送达。

## 3. 服务端接口契约（待实现，不具备凭据）

Edge Function 名称建议：`notify-dispatch`

环境变量（只存在于可信服务端，不写入 APK/Git）：

- `SUPABASE_URL`
- `SUPABASE_SERVICE_ROLE_KEY`
- `NOTIFY_DISPATCH_SECRET`（调用方鉴权）
- `FCM_SERVICE_ACCOUNT_JSON`（或改由厂商 SDK 凭据）

处理逻辑：

1. 校验 `x-dispatch-secret`，拒绝匿名/客户端调用。
2. 读取新 `notifications`（按 created_at 游标）。
3. 核对 recipient 仍是 active couple member，读取 `notification_preferences.push_enabled` 与对应类型开关。
4. 读取 `user_push_tokens` 中未 revoked 的 token（可多设备）。
5. 用 `notification_delivery_logs(notification_id, user_push_token_id)` 唯一约束去重；失败任务限制 attempts 后重试。
6. 发送 FCM HTTP v1 / 厂商通道；payload 必须携带：
   - `notification_id`
   - `target_type`、`target_id`、`target_comment_id`
   - 用于点击路由；`type` 决定消息中心筛选。
7. 成功写 `sent`+`sent_at`；失败写 `failed`+error；token 失效时把 token `revoked_at` 置位。
8. 情侣解绑后：membership 触发器已撤销 token；dispatcher 仍应在发送前再次校验 active 成员。

客户端 token 接口（repository 已提供，未接 Firebase）：

- `NotificationsRepository.registerPushToken(...)`
- `NotificationsRepository.revokePushToken(...)`

客户端不得：
- 携带 FCM 服务账号或厂商服务端密钥；
- 直接插入 notification；
- 伪造 recipient/actor；
- 在缺少 token 时声称已订阅推送。

## 4. 还需要用户提供/确认

- 你实际使用的 Android 手机型号与系统版本（华为/荣耀/小米/OPPO/vivo/其他）。
- 是否只给自己手机推送，还是双方手机都要。
- Firebase 项目（或同意新建）与 `google-services.json`。
- 若走国内厂商：对应开放平台账号、应用审核与推送密钥。
- 锁屏隐私预览策略（是否隐藏评论正文）。

## 5. 当前状态

| 项 | 状态 |
|---|---|
| App 内 Realtime 通知 | PASS（本地/模拟器） |
| 消息中心/铃铛/已读 | PASS（本地/模拟器） |
| 通知数据库迁移 | LOCAL PASS / PRODUCTION BLOCKED |
| FCM 客户端 | BLOCKED（无配置） |
| FCM 服务端 dispatcher | BLOCKED（无凭据，未实现） |
| 后台/锁屏/终止态通知 | NOT TESTED / BLOCKED |
| 国内厂商推送 | BLOCKED（无账号/凭据/设备信息） |
