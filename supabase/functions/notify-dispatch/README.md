# notify-dispatch（未部署 / 阻塞）

该目录只保留推送 dispatcher 的集成契约，**没有可执行实现**，原因见
`docs/agent_handoff/NOTIFICATIONS_PUSH_BLOCKERS_20261026.md`：

- 没有 Firebase 项目 / `google-services.json` / FCM 服务账号；
- 没有中国大陆厂商推送账号与凭据；
- 未获得生产迁移授权。

在凭据到位前不得部署一个假装能发送通知的函数。

## 计划环境变量（仅服务端）

- `SUPABASE_URL`
- `SUPABASE_SERVICE_ROLE_KEY`
- `NOTIFY_DISPATCH_SECRET`
- `FCM_SERVICE_ACCOUNT_JSON`

## 计划输入

POST JSON（调用方必须带 `x-dispatch-secret`）：

```json
{ "limit": 50, "cursor": "2026-10-26T00:00:00Z" }
```

## 计划输出

```json
{ "processed": 0, "sent": 0, "failed": 0, "skipped": 0 }
```

## 数据库契约

- 读取 `notifications`，仅未删除且收件人仍为 active couple member。
- 读取 `notification_preferences`，尊重 push/type 开关。
- 读取 `user_push_tokens`，跳过 revoked_at 非空。
- 用 `notification_delivery_logs` 的 `(notification_id, user_push_token_id)` 唯一约束去重。
- 发送 payload 必须带 `notification_id`、`target_type`、`target_id`、`target_comment_id`，供点击精准跳转。
- 失败重试需有 attempts 上限；失效 token 撤销；解绑后不再发送。

## 阻塞

- 无凭据时不要部署此函数。
- 不要把服务端密钥写入 APK、Git 或客户端 `--dart-define`。
- 真实后台/锁屏/终止态推送均 **NOT TESTED**。
