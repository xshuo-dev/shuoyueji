# Phase C-PROD 生产迁移执行报告

状态：**PASS（仅授权数据库迁移）**
执行时间：2026-10-26 14:46–14:52（Asia/Shanghai）
项目：`F:\Between-Us`
生产：`jkkwbguoslsndjepcrlw`（Northeast Asia / Tokyo）
Git：`master` / `c45ec48`
执行人：DSH Release Manager

## 1. 授权与范围

本轮仅执行：

1. `20261026100000_v030_comment_threads.sql`
   - SHA-256 `867534c8250a3761331b1c4d7c1d6417782758e5bfdfaff36ea2ed9c00222249`
2. `20261026130000_v030_notifications.sql`
   - SHA-256 `1d4060e0bc1d6582c3bdeef11e170ed209199fbfc6a433364d93d97767a3d434`

未执行其他迁移、未 reset、未 TRUNCATE、未修改 auth/storage、未部署 Edge Function/Cron/推送、未构建 APK。

## 2. 执行前门禁

| 检查 | 结果 |
|---|---|
| Supabase 登录/项目 | PASS，linked = `between-us` / `jkkwbguoslsndjepcrlw` / Tokyo |
| 迁移文件存在 | PASS |
| SHA-256 | PASS（逐字节匹配） |
| 备份 | PASS（仓库外，哈希与审批包一致） |
| 迁移台账 | PASS，41/41，最新 `20261025120000` |
| 目标结构 | PASS，`entry_comments` 旧结构；通知四表不存在 |
| 其他 pending | 仅两份授权迁移 |
| 执行机制 | `db push`，`--skip-vault`；逐份执行，dry-run 确认范围 |

备份（未修改）：

| 文件 | 大小 | SHA-256 |
|---|---:|---|
| `prod_schema_all.sql` | 196,780 B | `f89eac04…5c33` |
| `prod_schema.sql` | 184,416 B | `c90c569d…67d4` |
| `prod_data_public.sql` | 36,655 B | `e00f1555…7446` |

## 3. 第一阶段：评论线程迁移

- 执行方式：临时将通知迁移文件移出 migrations，`db push --dry-run` 仅显示评论迁移；执行后立即恢复文件并复核 SHA。
- 执行结果：**SUCCESS**
- 耗时约 5.84s
- 日志：`dist/prod_comment_dryrun.log`、`dist/prod_comment_push.log`
- 迁移台账：`20261026100000` 已登记；通知迁移仍 pending。

### 生产只读验收

- `entry_comments` 新增 `parent_comment_id`、`reply_to_profile_id`；
- 部分索引 `entry_comments_parent_idx`；
- select policy `entry_comments_read_active_members`（tombstone 可读）；
- update policy `entry_comments_soft_delete_author_or_owner`；
- `entry_comments_validate_target`、`entry_comments_guard_update` 存在；
- 无 `entry_comments_cascade_delete`（隐私修复）；
- 通知四表仍不存在；
- 历史数据对比：comments 17/17、plans 12/12、notes 16/16、profiles 4/4、spaces 2/2、memberships 4/4、anniversaries 5/5；缺失 0、新增 0、正文/删除状态变化 0、已删除评论 0。

**评论阶段验收 PASS，允许进入通知迁移。**

## 4. 第二阶段：通知系统迁移

- dry-run 仅显示 `20261026130000`；
- 执行结果：**SUCCESS**
- 耗时约 11.28s
- 日志：`dist/prod_notif_dryrun.log`、`dist/prod_notif_push.log`
- 迁移台账：43/43（41 + 两份授权迁移），无其他迁移。

### 结构与权限验收

四表存在：

- `notifications`
- `notification_preferences`
- `user_push_tokens`
- `notification_delivery_logs`

关键对象：

- `notifications_select_own`：仅 recipient + active couple + 未删除；
- `notifications_update_read_own`：只允许已读更新，`read_at is not null`；
- `plans_notify_created/updated`、`notes_notify_*`、`entry_comments_notify` 触发器；
- `notifications_guard_update`；
- `create_notification_for` / `create_partner_notification` 对 PUBLIC/anon/authenticated REVOKE，仅 service role；
- `notification_delivery_logs` 仅 service role；
- `notifications` 内部函数 search_path 为空；
- 评论/回复通知 trigger 不再写入 `left(new.body,300)`，正文为空；
- Realtime publication 添加 notifications（迁移事务内 DO 块；迁移成功说明该步骤成功）。

### 数据完整性

迁移后生产数据：

| 表 | 行数 |
|---|---:|
| profiles | 4 |
| couple_spaces | 2 |
| couple_memberships | 4 |
| plans | 12 |
| notes | 16 |
| entry_comments | 17（0 已删除） |
| anniversaries | 5 |
| notifications | 0 |
| notification_preferences | 0 |
| user_push_tokens | 0 |
| notification_delivery_logs | 0 |

未写入测试业务数据；历史评论/正文未变化。

**通知阶段验收 PASS。**

## 5. 安全/RLS 只读复核

- 通知表/偏好/token/delivery logs 策略与审批 SQL 一致；
- 内部 helper 客户端执行权限已撤销；
- comments guard/权限策略存在；
- 生产无测试通知数据，无法验证真实业务触发的生产链路；
- 未执行生产写入型 RLS smoke（按授权禁止创建测试数据）。

## 6. Flutter 兼容性

- `flutter analyze`：No issues
- `flutter test -j 1`：**635 PASS / 0 SKIP / 0 FAIL**
- 未构建/发布 APK；0.3.6 候选包为隐私修复前产物，不得作为本阶段正式包。

## 7. 未测试 / 限制

- 生产真实评论触发通知链路：**NOT TESTED**（未创建生产测试数据）。
- 生产 Realtime 订阅/推送：**NOT TESTED**。
- Android 系统通知/锁屏/后台/进程回收：**NOT TESTED**。
- 多设备、vivo/Redmi、Cron、FCM/厂商推送：未在本阶段执行。
- 生产数据库备份不含 auth/storage；迁移未触碰这些对象。
- tombstone 元数据对同空间成员可见（已接受风险）。

## 8. 异常与恢复

- 无 SQL 错误，无需回滚。
- 如后续需要回滚：使用迁移前备份恢复 public schema/data；注意迁移后新增通知/评论会丢失，redact 的评论正文不可逆。
- 未自动执行任何修复 SQL。

## 9. 最终结论

**数据库迁移：PASS。**
**应用正式发布：NOT EXECUTED（本阶段不构建 APK/不发送 QQ）。**

本轮授权任务完成，停止；不继续部署 Cron、推送、Edge Function 或修改生产权限。

执行日志：
- `dist/prod_comment_dryrun.log`
- `dist/prod_comment_push.log`
- `dist/prod_notif_dryrun.log`
- `dist/prod_notif_push.log`
- `dist/prod_phase10_suite.log`
