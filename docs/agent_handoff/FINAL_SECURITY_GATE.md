# 生产迁移前最后一轮安全验收（FINAL_SECURITY_GATE）

> **执行后更新：** 用户随后授权并在 2026-10-26 14:46–14:52 成功应用两份迁移；
> 生产台账 43/43，数据/结构验收 PASS。执行记录见
> `docs/agent_handoff/PHASE_C_PRODUCTION_EXECUTION.md`。本文保留迁移前门禁结论。

日期：2026-10-26
项目：`F:\Between-Us`
状态：**CONDITIONAL GO / 生产只读 / 未授权迁移**
本轮使用本地隔离 Supabase 测试库与虚构用户 A/B/C；生产零写入、零迁移、零 Edge Function 部署、未构建 APK。

## 1. 新增测试及证据

- 虚构用户：A/B 属 S1，C 属 S2；
- A=owner，B=partner，C 与 S1 无关；
- 本地真实 REST（Bearer JWT）与本地 Realtime WebSocket；
- 合成评论/通知数据在测试后已删除；
- 证据文件：
  - `dist/security_active_output.txt`
  - `dist/security_unbound_output.txt`
  - `dist/rest_privacy_results.json`
  - `dist/realtime_privacy_results3.json`
  - `dist/privacy_audit_suite2.log`

## 2. 已解绑成员权限结果

将 B 从 S1 置为 `left` 后，用 B 的旧有效 JWT：

| 测试 | 结果 |
|---|---|
| B 读取原空间评论 | `200 []`（PASS，拒绝返回） |
| B 按评论 ID 读取 | `200 []`（PASS） |
| B 读取通知 | `200 []`（PASS） |
| B 发表评论 | `403 RLS`（PASS） |
| B 修改旧评论 | `200 []`（无变更，PASS） |
| B 旧 Realtime 订阅 | 无事件（PASS） |
| A 在同一空间的访问 | 因 `is_active_couple_member` 要求至少 2 个 active 成员，A 也失去读写；这是现有产品行为，不是隐私泄露 |

旧 JWT 不能绕过当前成员关系：JWT 仍有效，但所有 RLS/Realtime 事件均被拒绝。

## 3. 非成员 Realtime 结果

C（S2 成员，非 S1 成员）订阅 S1 的 `entry_comments` 与 `notifications`：

- A 在 S1 创建评论；
- C 在 6 秒窗口内收到 **0 个事件**；
- C 无法获取评论正文、删除事件或 S1 通知。

**PASS。**

## 4. 并发测试结果

| 场景 | 结果 |
|---|---|
| 删除根评论 vs B 同时回复 | 删除成功；回复返回 409 `invalid_parent_comment`；最终只保留 tombstone（body=`[deleted]`） |
| 删除后重复删除 | 第二次 UPDATE 0，无副作用 |
| 删除 vs 通知生成 | 评论 INSERT 后通知 body 为空；删除后仍无原文 |
| 删除 vs Realtime 投递 | UPDATE `record.body=[deleted]`，`old_record` 仅 id（前轮实测） |
| 解绑 vs 评论操作（顺序） | 解绑后旧 JWT 插入 403 / 读取 [] |
| 删除 vs 消息中心读取 | 删除前后合法读取均为 tombstone/无原文；严格同时刻未专项压测 |
| 删除 vs 回复在相反提交顺序 | **NOT TESTED** |
| 解绑与评论操作真正并发 | **NOT TESTED** |
| 网络断开时删除/重试 | **NOT TESTED** |

未发现权限绕过或原文重新出现。

## 5. REST API 补测

| 项 | 结果 |
|---|---|
| 按 entry_id 读取 | PASS |
| 按评论 ID 读取 | PASS |
| 自关联嵌套 `parent:parent_comment_id(...)` | PASS（回复返回 parent 对象） |
| `limit/offset` 分页 | PASS（结构正确；测试数据仅 2 条，offset=2 返回空，未做大数据分页） |
| 过期 JWT | 401 `JWT expired` PASS |
| 已解绑成员查询 | 200 `[]` PASS |
| 删除后按 ID/entry/过滤读取 | body=`[deleted]`，PASS |
| 多条件复杂过滤/深层嵌套 | **NOT TESTED** |

## 6. 通知隐私验证

- 评论/回复通知 `body` 为空（SQL/REST 实测）；
- 删除评论后通知仍存在但无原文；
- 通知 target 指向评论 ID，点击只能打开当前有权限的卡片；
- Android 本地通知正文仅“谁评论/回复了你”，不含评论正文（代码检查）；
- 已投递的旧 Android 通知不能远程撤回；本轮未做真机通知栏复测；
- `notification_delivery_logs` 未保存评论正文（当前未部署 dispatcher）。

## 7. 最终迁移 SHA256（未变；本轮未修改 SQL）

| 迁移 | SHA-256 |
|---|---|
| `20261026100000_v030_comment_threads.sql` | `867534c8250a3761331b1c4d7c1d6417782758e5bfdfaff36ea2ed9c00222249` |
| `20261026130000_v030_notifications.sql` | `1d4060e0bc1d6582c3bdeef11e170ed209199fbfc6a433364d93d97767a3d434` |

旧审批哈希已失效；生产执行以 `PRODUCTION_MIGRATION_APPROVAL.md` 为准。

## 8. 生产迁移风险

1. 生产仍未应用迁移，所有结论来自本地隔离环境，不是生产验收。
2. tombstone 对同空间成员可读（正文已脱敏），需产品明确接受。
3. 删除前已传播到客户端/截图/系统通知的原文无法收回。
4. 生产备份仅 public schema/data；不含 auth/storage（迁移不修改它们）。
5. 未验证生产 Realtime 配置、former-member 真实 JWT、并发和锁表影响。
6. 生产迁移仍需低峰窗口、备份校验、分阶段执行和测试账号 smoke。

## 9. 最终结论

**CONDITIONAL GO（隐私门禁有条件通过）。**

- 已解绑成员、非成员 Realtime、过期 JWT、删除后 REST 读取、父子回复保留、通知无正文均 PASS；
- 已知未测：并发反向顺序/真正并发、网络断开、复杂分页、Android 通知栏真机、生产迁移；
- 可在用户明确接受 tombstone 语义和残余风险后申请生产迁移授权；
- **当前不授权生产迁移，停止于此。**
- 现有 `release-delivery/ShuoYueJi-Notifications-Release-Candidate.apk` 为修复前的 0.3.6 候选包；**本轮未重建 APK，不能用它验证本轮隐私修复或用于发布。**
