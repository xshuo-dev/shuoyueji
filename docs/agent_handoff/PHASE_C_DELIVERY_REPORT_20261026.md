# 烁悦纪 Phase C · 生产部署与后台推送交付报告

日期：2026-10-26
项目：`F:\Between-Us`
生产：`jkkwbguoslsndjepcrlw`（Tokyo）
阶段状态：**PREP PASS / PRODUCTION MIGRATION BLOCKED / REMOTE PUSH BLOCKED / REAL DEVICE NOT TESTED**

## 1. 生产迁移状态

| 项 | 值 |
|---|---|
| 生产迁移台账 | 41/41（最新 `20261025120000`） |
| `20261026100000_v030_comment_threads.sql` | **未应用** |
| `20261026130000_v030_notifications.sql` | **未应用**（已修复全新库执行顺序 bug） |
| 本轮生产写操作 | **无** |
| 生产备份 | 已完成（见第 2 节） |
| 隔离预演 | 已通过（见第 4 节） |
| 审批 | **未获得本轮明确生产迁移授权** |

迁移审批包：`docs/agent_handoff/PRODUCTION_MIGRATION_APPROVAL.md`

## 2. 数据备份结果

目录：`F:\between-us-backups\20261026_phase_c`（仓库外）

| 文件 | 大小 | SHA-256 |
|---|---:|---|
| `prod_schema_all.sql` | 196,780 B | `f89eac047a47c23dddd424cd07c2aa8b68b95a8a4d8129731246024ccbb25c33` |
| `prod_schema.sql` | 184,416 B | `c90c569de7f1b791e30ead9d519a6659dd8e986471d765064bed1ac24fee67d4` |
| `prod_data_public.sql` | 36,655 B | `e00f155503761baaadaebd6c913448570bdf68a2a5ee08c647b5e729740e7446` |

- 已通过隔离恢复验证（21 张 public 表；历史行数一致）。
- 备份未提交 Git、未放入公开目录。
- 隔离预演使用的生产数据副本在验证后已删除，只保留仓库外备份。

## 3. RLS 安全验证（克隆库）

- 用户仅能读取自己的 notifications（recipient + active membership）；
- 客户端无 notifications INSERT/DELETE；UPDATE 只能把 read_at 从 null 置为非 null；
- notification helper 客户端 EXECUTE = false；`generate_anniversary_notifications` = true（有意）；
- 评论策略：作者或条目创建者软删；guard 禁止修改作者/正文/父级；跨笔记父评论拒绝；
- 非成员读取 0 行、写入 RLS 拒绝；
- 解绑触发 token revoke；
- 触发 smoke 在克隆库事务内通过并回滚。

## 4. 隔离迁移预演

克隆库：本地 PostgreSQL，从生产 schema + public data 恢复。

- 评论线程迁移：PASS，约 0.14s；
- 通知迁移：PASS，约 0.15s（修复后）；
- 历史数据迁移前后一致：comments 17、plans 12、notes 16、profiles 4、spaces 2、members 4、anniversaries 5；
- 17 条历史评论 parent 全为 NULL；
- notifications 四表/策略/触发器/publication 存在；
- 评论/回复通知 smoke PASS；
- **预演发现的问题**：通知迁移原先在函数创建前执行 REVOKE，全新库会失败并回滚；已修复并重新预演通过。

## 5. 消息中心生产验收

**BLOCKED / NOT TESTED。**
生产未应用 notifications 迁移，无法在生产验证消息中心、铃铛、通知生成。不得用本地/模拟器结果冒充生产验收。

## 6. 通知偏好同步状态

已实现代码：

- Supabase `notification_preferences` 作为登录用户的类型开关权威源；
- SharedPreferences 作为本地缓存；
- 离线修改会标记 dirty，下次同步先尝试上传，再拉取云端；
- 系统通知权限/预览仍为设备本地设置；
- 设置页打开、登录加载、App 恢复前台时会尝试同步。

本地测试：PASS（新增 sync 测试）。
生产状态：**BLOCKED**（preferences 表迁移未应用）；生产多设备一致性 NOT TESTED。

## 7. 纪念日调度状态

- 当前已有幂等 RPC，但依赖客户端打开消息中心，不属于可靠定时提醒。
- 推荐方案：Supabase Cron/pg_cron 每日执行全空间函数；时区需确认（建议 Asia/Shanghai）。
- **未部署**；计划/影响/回滚见 `docs/agent_handoff/ANNIVERSARY_SCHEDULING_PLAN.md`。
- 状态：**BLOCKED（需审批 Cron/时区）**。

## 8. 推送服务选型

详细评估：`docs/agent_handoff/PUSH_PROVIDER_EVALUATION.md`

结论：

- FCM：首选，但需 Firebase 项目、`google-services.json`、FCM 服务账号；国内 vivo/Redmi 的 GMS/网络可达性必须实机验证，不能假设。
- 聚合推送（个推/极光）：可降低服务端适配，但官方多厂商接入仍要求厂商应用/包名/签名/证书与账号审核；不能消除厂商通道依赖。
- 厂商直连：用户不希望直接接 vivo/小米 SDK；且当前无账号。
- **未选择/未开通任何服务**，不部署假 dispatcher。

## 9. 第三方平台开通状态

**全部 BLOCKED**：

- Firebase/FCM：无项目配置、无 `google-services.json`、无服务账号；
- 个推/极光：无账号、应用审核、厂商参数；
- 华为/小米/OPPO/vivo：无开放平台账号/推送权益；
- 未代为接受协议/付费。

## 10. 后台通知测试结果

| 场景 | 结果 |
|---|---|
| 前台系统通知 | PASS（API35 模拟器，前轮） |
| App 退后台收到新通知 | **FAIL**（本地通知；模拟器实测未收到） |
| 锁屏通知 | **NOT TESTED** |
| App 进程被系统回收 | 无法接收远程事件（本地架构） |
| 用户强行停止 App | 不承诺后台投递（Android 限制） |
| 真实 FCM/厂商远程推送 | **未实现 / NOT TESTED** |

**不得将本地通知冒充远程后台推送。**

## 11. vivo / Redmi 真机验收

**NOT TESTED。**
当前只有 API35 x86_64 模拟器，无 vivo/Redmi 真机；不能宣称品牌兼容通过。静态评估：标准 Notification API 可用；厂商后台限制会影响 Realtime/本地通知，远程方案待凭据。

## 12. Flutter 测试结果

- `flutter pub get`：成功
- `flutter analyze`：No issues
- `flutter test -j 1`：**634 PASS / 0 SKIP / 0 FAIL**
- 新增 sync 测试：云端类型开关覆盖、设备本地开关保留、离线 dirty 重试。

## 13. Android 构建结果

- 使用原正式证书构建 arm64 Release Candidate；
- applicationId 保持 `com.peakvision.between_us`；
- x86_64 等价 release 在干净 AVD 安装 Success、启动 Complete（3.28s），显示登录页；
- arm64 真机安装 **NOT TESTED**。

## 14. APK 版本

**0.3.6 / 4016**（Release Candidate，不是完整生产正式版）。

## 15. APK SHA256

`release-delivery\ShuoYueJi-Notifications-Release-Candidate.apk`

- 大小：**40,648,456 B**
- SHA-256：`b0903af20497cf58b6953b513b65d0c686025df8197b5784038f6806eecc4d66`
- 签名证书 SHA-256：`61277bce57e38eb049dc525d5ea2b62247099279070ec27ceacb949c0f315b75`
- 生产 URL 已嵌入；无本地地址/服务端密钥。

## 16. 签名验证

apksigner verify PASS；与历史正式包相同证书。未更换签名、未写入密钥。

## 17. Git Commit Hash

本轮功能/迁移/报告提交：`938c521 feat(notifications): prepare production migration and sync preferences`
不 force push、不合并主分支、不提交私钥。

## 18. QQ 发送状态

**未发送。**
没有可验证的 QQ「我的设备/我的 Android 手机」会话；当前仅是 Release Candidate，生产迁移未完成，不冒充完整正式版发送。APK 保留在交付目录。

## 19. 未完成事项

1. 生产迁移未授权/未执行。
2. 生产消息中心/RLS/触发器未验收。
3. 远程推送未接通（无第三方凭据）。
4. 纪念日定时调度未部署/时区未确认。
5. 后台/锁屏/进程回收场景不保证；本地后台实测 FAIL。
6. vivo/Redmi 真机未测试。
7. 生产通知偏好多设备同步未验收（表未迁移）。
8. QQ 未发送。

## 20. 需要用户操作

1. 明确授权 `PRODUCTION_MIGRATION_APPROVAL.md` 中两个迁移（先评论线程、后通知）。
2. 提供 Firebase 项目与 `google-services.json`，或聚合推送账号及厂商审核/凭据。
3. 告知目标手机型号/是否有 GMS，确认时区。
4. 确认 QQ 设备会话，才能发送验后 APK。
5. 授权纪念日 Cron/时区方案。

## 21. 是否达到正式发布标准

**否。**

| 成功条件 | 状态 |
|---|---|
| 生产迁移完成 | BLOCKED |
| 生产 RLS/消息中心验收 | BLOCKED / NOT TESTED |
| 远程推送真实接通 | BLOCKED |
| 后台推送真机实测 | FAIL / NOT TESTED |
| vivo/Redmi 真机 | NOT TESTED |
| 正式 APK 签名/安装 | 候选包 PASS；正式发布未完成 |
| QQ 交付 | 未发送 |

**当前只能作为 Release Candidate；不得标记为完整正式版。**
