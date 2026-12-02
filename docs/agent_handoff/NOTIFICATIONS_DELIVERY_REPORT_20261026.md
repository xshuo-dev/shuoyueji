# 烁悦纪消息通知系统开发与 APK 交付报告（2026-10-26）

> 后续更新：本地 Android 系统通知、通知设置、权限、点击/冷启动路由已在本轮继续实现。
> 远程推送仍阻塞，生产迁移仍未执行。请以
> `release-delivery/Notifications-REPORT.md` 和
> `docs/agent_handoff/ANDROID_NOTIFICATIONS_ACCEPTANCE_REPORT_20261026.md` 为最新报告。

## 1. 结论先行

| 项目 | 状态 |
|---|---|
| App 内通知（铃铛/消息中心/已读/分页/跳转） | **已开发 + 本地测试 PASS** |
| Supabase 通知表/触发器/RLS/Realtime | **已开发 + 本地应用/测试 PASS** |
| 正式生产数据库部署 | **BLOCKED（未获迁移授权，未执行）** |
| FCM / Android 系统推送 / 后台 / 锁屏 / 终止态 | **BLOCKED / NOT TESTED（无 Firebase/厂商凭据）** |
| 中国大陆厂商推送 | **未接入（无账号/凭据/目标机型信息）** |
| 真机验收 | **NOT TESTED（仅有模拟器 UI smoke）** |
| 新 Release APK | **未构建、未交付（前置条件不满足）** |
| QQ 发送 | **未发送（无已验证的「我的设备」会话）** |

**不得将本阶段称为“完整推送正式版”。**

## 2. 功能完成情况

### 已开发

- 首页右上角铃铛：未读徽标，超过 99 显示 `99+`；点击进入消息中心。
- 独立消息中心（非底部 Tab）：
  - 全部/未读切换；
  - 按时间倒序；
  - 评论、回复、计划创建/更新、随记创建/更新、纪念日类型；
  - 单条已读、全部已读；
  - 点击后精准跳转计划/随记卡片或日历；
  - 空状态、加载状态、错误重试；
  - 分页（每次 20 条）。
- Supabase 持久化：
  - 业务触发器生成通知（计划/随记/评论/回复）；
  - 自己操作不通知自己；
  - 幂等键 + 唯一约束去重；
  - 通知持久化与推送投递解耦；
  - 解绑后 token 撤销，触发器/RLS 检查 active 成员；
  - 通知内容/收件人/actor 不可被客户端篡改；
  - 客户端无 notifications INSERT 权限；
  - 内部 notification helper 已撤销客户端 EXECUTE，禁止 RPC 伪造；
  - 纪念日 RPC 幂等生成 7 天内提醒。
- AppController：未读计数 + notifications Realtime 订阅；铃铛/resume/下拉刷新同步。

### 未开发 / 阻塞

- Firebase 初始化、FCM token、POST_NOTIFICATIONS、通知渠道、前台/后台/锁屏/终止态系统通知。
- 推送发送 Edge Function 实现（仅保留契约文档；无凭据不部署空壳）。
- 通知偏好设置 UI（表/repository 已就绪，但推送未接通，开关无实际意义）。
- FCM/厂商通道失效 token 清理的真实链路。
- 正式 APK 构建与 QQ 发送。

## 3. 自动化测试结果

- `flutter analyze`：**No issues**。
- `flutter test -j 1`：**630 PASS / 0 SKIP / 0 FAIL**。
- 新增测试：
  - `test/app_notification_test.dart`：通知解析、read 状态、偏好默认值；
  - `test/notifications_screen_test.dart`：消息列表、未读过滤、点击目标、纪念日目标。
- 本地 SQL 模拟（事务回滚）：
  - 计划创建 → 对方收到 `plan_created`；
  - 评论 → 条目创建者收到 `comment`；
  - 回复 → 被回复者收到 `reply`；
  - 自己操作不产生自己的通知；
  - 计划重复更新同一幂等键只 1 条；
  - 非成员读 0 行、写入被 RLS 拒绝；
  - 用户不能读/更新对方通知；
  - 通知正文/收件人篡改被 guard 拒绝；
  - 成员离开后 push token `revoked_at` 置位；
  - 纪念日 RPC 重复调用不重复插入；
  - 内部 helper 的客户端 EXECUTE 已撤销，触发器仍正常写入。

## 4. 模拟器验收

debug 构建、本地 Supabase、模拟器 5554：

- 首页铃铛显示未读数 `2`（截图 `notifications_evidence/home_bell.png`）。
- 消息中心展示评论/回复/新计划，未读圆点与时间正确（`message_center.png`）。
- “未读”过滤、全部已读、空状态正常（`message_all_read.png`）。
- 点击评论消息 → 关闭消息中心 → 切到计划笔记并滚动定位到目标卡片（`notification_target.png`）。
- 直接插入新通知后首页铃铛实时变为 `1`（`bell_realtime.png`）。
- 计划/随记原有页面、评论、动效未出现回归崩溃。

**真机 NOT TESTED**；后台/锁屏/终止态推送无环境验证。

## 5. Supabase 数据库状态

| 项 | 状态 |
|---|---|
| 生产项目 ref | `jkkwbguoslsndjepcrlw`（东京） |
| 生产已应用迁移 | 41/41（最新 `20261025120000`） |
| 评论线程迁移 `20261026100000` | **未应用生产** |
| 通知迁移 `20261026130000` | **未应用生产** |
| 本地数据库 | 两个迁移均已应用并通过 SQL 模拟 |
| 既有业务数据 | 未删除/未覆盖 |
| 推送 dispatcher | 未部署（无凭据） |

通知迁移依赖于评论线程迁移（`parent_comment_id`/`reply_to_profile_id`），生产必须按顺序先应用评论迁移，再应用通知迁移。

## 6. 生产迁移包

- `docs/agent_handoff/NOTIFICATIONS_MIGRATION_APPROVAL_20261026.md`
  - SQL 文件、SHA-256、影响分析、备份命令、执行检查清单、回滚 SQL。
- 迁移文件：
  - `supabase/migrations/20261026100000_v030_comment_threads.sql`
  - `supabase/migrations/20261026130000_v030_notifications.sql`
- 生产未执行；等待明确授权。

## 7. FCM / 中国大陆兼容评估

详见 `docs/agent_handoff/NOTIFICATIONS_PUSH_BLOCKERS_20261026.md`。

- 工程无 Firebase 依赖、无 `google-services.json`、无 Firebase 服务账号；
- AndroidManifest 无 `POST_NOTIFICATIONS` 与推送 service；
- FCM 在国内无 GMS 设备不可靠，不能假设全覆盖；
- 华为/荣耀/小米/OPPO/vivo 推送均需对应开发者账号、应用审核、服务端凭据；
- 聚合推送同样需要账号与审核。
- 最小可行路径：先上 App 内 Realtime（本阶段完成）；随后按目标机型接 FCM 或厂商 SDK；服务端 dispatcher 凭据只放服务端。

## 8. Release APK

**本阶段未构建正式 Release APK。**
原因：

1. 生产迁移未获授权，消息中心在生产会因缺少表而不可用；
2. FCM/系统推送未接通，不能宣称完整推送；
3. 按指令，缺少必要配置/授权时不得把未接通真实推送服务的 APK 标记为正式推送版。

现有历史产物：`release-delivery/ShuoYueJi-Release-20261026.apk`（0.3.4+4014，评论升级，不含消息中心）。
开发版本：`pubspec.yaml` 已提升到 **0.3.5+4015**，待迁移/推送条件具备后再构建签名 APK。

## 9. Git

- 本轮功能提交：`f7cc313 feat(notifications): add in-app message center and notification triggers`
- 后续报告提交：**见最终 Git log（本文件提交后记录）**。
- 未强制推送、未合并主分支、未修改正式签名。

## 10. QQ 发送状态

**未发送。**
本机有 QQ 进程，但没有可验证的「我的设备 / 我的 Android 手机」文件传输会话；桌面窗口内容无法确认接收方。按约束没有猜测账号、没有发给其他联系人/群。没有可交付的新 APK，因此本轮不发送旧包冒充新功能。

## 11. 未完成事项与需要用户操作

### 需要授权

1. 授权生产数据库按顺序应用：
   - `20261026100000_v030_comment_threads.sql`
   - `20261026130000_v030_notifications.sql`
2. 确认接受通知迁移的安全/删除/Token 策略。

### 需要提供

3. Firebase 项目 + `android/app/google-services.json`（若走 FCM）。
4. 或中国厂商/聚合推送账号、应用审核、服务端凭据；并告知实际手机型号（华为/荣耀/小米/OPPO/vivo 等）。
5. 锁屏预览策略（是否隐藏正文）。

### 需要确认

6. QQ 登录账号与「我的设备」会话，才能在构建新 APK 后发送到本人手机。

### 未验证

- 真机安装/启动/推送；
- 后台、锁屏、终止态通知；
- 生产双账号 Realtime 投递；
- 国内网络下 FCM/厂商推送可达性。

## 12. 成功标准核对

| 成功标准 | 结果 |
|---|---|
| 评论系统完整 | 本地 PASS；生产迁移待授权 |
| 通知权限校验正确 | 本地 SQL PASS |
| 必要生产数据库变更已授权并实施 | **未满足（BLOCKED）** |
| 自动化测试通过 | PASS（630） |
| APK 正式签名有效 | 历史 0.3.4 有效；本阶段未构建新包 |
| Release APK 构建成功 | **未执行** |
| 安装及启动验证 | 模拟器 debug PASS；正式包未构建 |
| 真实系统推送 | **未接通/未验证** |
| QQ 发送本人手机并确认 | **未完成** |

**总状态：IN-APP SYSTEM IMPLEMENTED / LOCAL VERIFIED / PRODUCTION + PUSH + APK + QQ BLOCKED。**
