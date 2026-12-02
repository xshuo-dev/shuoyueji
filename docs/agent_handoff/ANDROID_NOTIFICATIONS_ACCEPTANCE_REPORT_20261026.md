# 烁悦纪 Android 消息通知系统 · 交付与验收报告
# 2026-10-26 · 版本 0.3.5+4015（Release Candidate）

## 1. 总体状态

| 模块 | 状态 |
|---|---|
| 首页铃铛 + 未读徽标 | PASS（debug 模拟器） |
| 消息中心（全部/未读/已读/分页） | PASS（debug 模拟器） |
| 通知数据库/触发器/RLS/去重 | PASS（本地 Supabase） |
| App 内 Realtime 同步 | PASS（本地/模拟器） |
| Android 本地系统通知（前台） | PASS（API 35 模拟器） |
| Android 13 POST_NOTIFICATIONS | PASS（权限弹窗/授权后投递） |
| 通知点击跳转/评论定位 | PASS（前台 + 冷启动点击） |
| 后台/锁屏/进程终止实时接收 | **FAIL / NOT GUARANTEED（本地通知限制）** |
| 生产数据库迁移 | **BLOCKED（未授权，未执行）** |
| Release Candidate APK | 已构建、签名验证、x64 安装/启动 PASS |
| arm64 正式包真机验证 | **NOT TESTED** |
| vivo / Redmi 真机兼容 | **NOT TESTED（仅静态评估）** |
| QQ 发送 | **未发送（无可验证设备会话）** |
| 完整正式上线 | **BLOCKED** |

**本包是 Release Candidate，不是已接通生产数据库的完整正式版。**

## 2. 本轮新增/修改文件

### Flutter
- `lib/features/notifications/local_notification_service.dart`（新增）
  - flutter_local_notifications 封装、通知渠道、权限、payload、去重、隐私预览。
- `lib/features/notifications/notifications_repository.dart`（前轮新增/本轮沿用）
- `lib/features/notifications/notifications_screen.dart`（前轮新增）
- `lib/features/settings/notification_settings_screen.dart`（重写为完整通知设置）
- `lib/app/app_controller.dart`
  - notifications Realtime 订阅、未读数量、系统通知投递、冷启动已读。
- `lib/app/app_shell.dart`
  - 系统通知点击消费、关闭覆盖页、精准 Tab/卡片/评论定位。
- `lib/app/app_strings.dart`：通知设置与权限文案。
- `lib/features/home/home_screen.dart`：铃铛徽标柔和出现动画、无障碍语义。
- `lib/features/timeline/entry_comments_section.dart` / `timeline_screen.dart`
  - 通知点击后展开评论区、高亮目标评论、滚动到评论。
- `lib/main.dart`：启动时初始化本地通知服务、读取冷启动通知 payload。
- `test/app_notification_test.dart`：新增 payload/设置门控测试。

### Android
- `android/app/src/main/AndroidManifest.xml`
  - 新增 `POST_NOTIFICATIONS`。
- `android/app/build.gradle.kts`
  - core library desugaring（flutter_local_notifications 要求）。
- `pubspec.yaml` / `pubspec.lock`
  - 新增 `flutter_local_notifications ^22.3.3`（及 timezone 传递依赖）。

### 数据库/文档
- `supabase/migrations/20261026130000_v030_notifications.sql`（前轮，本地已应用、生产未应用）
- `docs/agent_handoff/NOTIFICATIONS_*`、本报告。

## 3. 通知架构

```
业务写入（plans / notes / entry_comments）
  → 数据库触发器生成 notifications（幂等 dedupe_key）
  → Supabase Realtime（recipient 过滤）
  → AppController：未读数量 + 首页铃铛 + 消息中心刷新
  → LocalNotificationService：Android 通知栏
  → 点击 payload → AppShell 关闭覆盖页 → 目标 Tab/卡片/评论
```

- 通知生成在数据库完成，客户端不能 INSERT notifications。
- Realtime 只作为增量通道；恢复前台/重连会从数据库重新拉取未读与列表。
- 系统通知使用本地 Android Notification API；**不使用 FCM/厂商推送**，因此进程被终止/系统挂起时无法保证接收。
- 通知持久化与本地展示解耦：数据库记录始终保留，系统通知只是展示层。

## 4. Supabase 数据库变更

迁移：`20261026130000_v030_notifications.sql`（依赖评论线程迁移）。

- `notifications`：recipient/actor/type/target/title/body/dedupe_key/read_at；
- `notification_preferences`：类型开关（客户端镜像用，本地系统开关以 SharedPreferences 为准）；
- `user_push_tokens`：预留远程推送设备表（本轮未接 FCM）；
- `notification_delivery_logs`：预留服务端推送投递日志（本轮未部署 dispatcher）；
- 触发器：计划/随记创建更新、评论/回复、纪念日 RPC；
- 纪念日：只有幂等 RPC，**没有生产定时调度**；客户端打开消息中心时才生成，不能保证准时提醒（**PARTIAL / 未完成定时机制**）。
- 解绑触发器撤销 token；
- 内部 helper `REVOKE EXECUTE`，客户端不能伪造通知。

## 5. RLS 安全审计

- 通知：用户仅能 SELECT/UPDATE 自己的行（active couple membership）；客户端无 INSERT/DELETE。
- 已读更新只允许 `read_at` null→非 null；`guard_notification_update` 阻止改收件人/actor/正文/来源。
- 通知偏好/推送 token：仅本人；token 插入要求 active 成员。
- 内部通知生成函数/触发器函数已撤销客户端执行权限，直接 RPC 返回 permission denied。
- 非成员读取 0 行；非成员写入被 RLS 拒绝。
- 解绑后 token 自动 revoke；触发器再校验 active 成员。
- 生产 RLS 尚未部署，生产实测为 **NOT TESTED**。

## 6. Realtime 实测

- 本地插入 notification → 首页铃铛实时 `2 → 1`（message center 打开时也刷新）。
- 消息中心全部/未读、时间倒序、全部已读写入数据库。
- 断线重连/前台恢复路径：controller 有 socket reopen/rejoin，消息中心下拉/监听 revision 重拉；断网恢复未做独立网络故障演练（NOT TESTED）。

## 7. Android 系统通知测试结果

环境：Android 15（API 35）x86_64 模拟器，debug 构建，本地 Supabase。

| 项 | 结果 |
|---|---|
| NotificationChannel `shuoyueji_messages` 创建 | PASS（importance 4） |
| Android 13 POST_NOTIFICATIONS 弹窗 | PASS（手动授权后 AppSettings importance=DEFAULT） |
| 前台系统通知展示 | PASS |
| 通知标题/正文 | PASS：`烁悦纪 · 评论` / `XiaoB 评论了你的计划` |
| 隐私预览关闭 | PASS：正文不包含评论内容；`vis=PRIVATE` |
| 通知点击（前台/后台界面） | PASS |
| 冷启动点击（app 进程被 kill 后点通知） | PASS：进入计划卡片并高亮目标评论 |
| 重复通知防护 | 代码以通知 ID 去重；未做长时间重复弹窗压力测试 |
| 通知分组 | channel/groupKey 已配置；未验证自动分组 summary |
| 后台 App 收到新通知 | **FAIL（模拟测试）**：app 进后台后插入通知未收到本地通知 |
| 锁屏通知 | **NOT TESTED** |
| 进程被终止时远程事件 | **不可用（本地通知架构限制）** |
| 权限拒绝流程 | 弹窗路径已验证；拒绝后的长期提示未完整回归（部分 NOT TESTED） |

## 8. 跨品牌兼容结论

目标：vivo/iQOO、小米/Redmi、OPPO/一加/realme、华为/荣耀、三星/Pixel。

- 使用纯 Android 标准 Notification API，不绑定厂商 SDK；理论兼容所有满足 minSdk 与系统通知权限的设备。
- 厂商后台限制（尤其 vivo/Redmi）会直接影响 Realtime 连接与本地通知：
  - App 可见时通常可展示；
  - 退到后台后可能被冻结/断网，本地通知不保证；
  - 进程被杀后无远程推送，无法通知。
- **vivo / Redmi 真机：NOT TESTED**；未连接设备，不能标记 PASS。
- 未使用保活、前台服务滥用或后台常驻轮询。

## 9. 自动化测试

- `flutter analyze`：**No issues**
- `flutter test -j 1`：**632 PASS / 0 SKIP / 0 FAIL**
- 新增：通知 payload 校验、本地通知设置门控；前轮消息中心/模型测试。
- 生产数据库未做自动化测试（未部署）。

## 10. Release Candidate APK

| 项 | 值 |
|---|---|
| 路径 | `release-delivery\ShuoYueJi-Notifications-Release-Candidate.apk` |
| 版本 | **0.3.5 / 4015** |
| 大小 | 40,582,928 B |
| SHA-256 | `e9e111a0e5d3795e6eadb6ecad747e6f0b9b7eae9881e243285aa85cdc5c73d5` |
| 签名证书 | `61277bce57e38eb049dc525d5ea2b62247099279070ec27ceacb949c0f315b75`（原正式证书，apksigner 通过） |
| applicationId | `com.peakvision.between_us` |
| 架构 | arm64-v8a |
| 生产 URL | 已嵌入东京 URL；无本地地址/服务端密钥 |
| 安装/启动 | x86_64 等价 release 在干净 AVD 安装成功、启动成功（登录页）；arm64 真机 **NOT TESTED** |

**候选包限制：** 生产尚未应用通知迁移，因此在生产登录后消息中心会显示加载失败/铃铛无数据；安装前请知悉，不要当作完整上线版。

## 11. Git

本轮提交：`bb42b85 feat(notifications): add Android local alerts, settings and tap routing`
前一轮提交：
- `f7cc313 feat(notifications): add in-app message center and notification triggers`
- `46612e4 docs(notifications): record in-app delivery, push blockers and APK gate`

未 force push、未合并主分支、未提交签名私钥。

## 12. 生产部署状态

- 生产迁移台账：**41/41**。
- `20261026100000_v030_comment_threads.sql`：**未应用**。
- `20261026130000_v030_notifications.sql`：**未应用**。
- 无生产 RLS/Edge Function 变更。
- 未经授权未执行生产迁移；详见
  `docs/agent_handoff/NOTIFICATIONS_MIGRATION_APPROVAL_20261026.md`。

## 13. QQ 发送状态

**未发送。** 没有可验证的 QQ「我的设备/我的 Android 手机」会话；且当前仅为 Release Candidate（生产迁移未完成），不冒充完整正式版发送。APK 已保留在交付目录。

## 14. 未完成事项

1. **生产迁移未执行**（需要授权，且先评论线程后通知迁移）。
2. **后台/锁屏/终止态实时通知无法保证**（本地通知架构，非 FCM）。
3. 真机（vivo/Redmi 等）安装与通知栏验收 **NOT TESTED**。
4. 通知分组 summary、权限拒绝的完整 UX、重复压力测试未覆盖。
5. 通知偏好仅本地 SharedPreferences 为真源，DB preferences 仅 best-effort 镜像；远程推送表未使用。
6. 生产消息中心/通知触发器未做真实环境 smoke。
7. QQ 未发送。

## 15. 后续建议

1. 授权并执行两个迁移（先 20261026100000，后 20261026130000）。
2. 若要真正的后台/锁屏/终止态提醒，需要 FCM 或国内厂商推送；本轮按边界未接。
3. 在 vivo/Redmi 真机验证：系统权限、通知栏、点击冷启动、后台限制。
4. 将通知偏好从本地 SharedPreferences 迁移为以数据库为准，并接入推送 dispatcher。
5. 迁移后做生产双账号 smoke 与 24h 后台行为观察。

## 16. 最终验收对照

| 标准 | 结果 |
|---|---|
| 首页铃铛/未读准确 | PASS（模拟器） |
| 消息中心 | PASS（模拟器） |
| 评论/回复/计划通知 | PASS（本地 DB） |
| RLS 安全 | PASS（本地 SQL） |
| Realtime | PASS（本地） |
| Android 通知栏展示 | PASS（前台，API35 模拟器） |
| 通知点击跳转 | PASS（含冷启动） |
| 必要生产迁移已授权并完成 | **BLOCKED** |
| Release APK 签名有效 | PASS（候选包） |
| 真实安装运行验收 | 模拟器 PASS / 真机 NOT TESTED |
| 无严重回归 | PASS（632 tests） |
| 完整上线 | **BLOCKED** |
