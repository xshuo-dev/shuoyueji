# 评论软删除隐私安全专项审计（Phase C-Security）

> **执行后更新：** 用户已授权并于 2026-10-26 成功应用两份迁移；
> 生产台账 43/43。执行与生产只读验收见
> `PHASE_C_PRODUCTION_EXECUTION.md`。本文保留迁移前审计结论。

> **补测更新（2026-10-26 最后一轮）：** 已解绑成员、非成员 Realtime、过期 JWT、
> 删除/回复并发、重复删除已补测并通过；最新结果以
> `docs/agent_handoff/FINAL_SECURITY_GATE.md` 为准。本文中标记 NOT TESTED 的
> 项目若已在该文件更新，以该文件为准。

日期：2026-10-26
范围：`20261026100000_v030_comment_threads.sql`、`20261026130000_v030_notifications.sql`、Flutter 评论/通知/Realtime/缓存链路
生产：`jkkwbguoslsndjepcrlw`（Tokyo）
**生产零写入、零迁移、零配置修改；本轮未构建 APK。**

## 1. 审计范围

- 评论创建/回复/软删除权限与数据库 guard；
- 评论 tombstone 的 SELECT/UPDATE RLS；
- 通过 Supabase REST API 的真实读取/删除；
- Supabase Realtime INSERT/UPDATE 的 old/new payload；
- 通知 trigger 摘要、notifications 表、Android 本地通知；
- Flutter 内存/本地持久化缓存；
- 父评论删除后的回复树；
- 隔离数据库迁移预演。

## 2. 威胁模型

| 角色 | 删除后可读 tombstone | 可读已删正文 | 删除权限 |
|---|---|---|---|
| 评论作者（同空间） | 是（设计允许） | 否 | 自己的评论 |
| 条目创建者 | 是（设计允许） | 否 | 该条目下评论 |
| 普通空间成员 | 是（设计允许） | 否 | 无额外删除权 |
| 非空间成员 | 否 | 否 | 否 |
| 已解绑成员 | 预期否 | 否 | 否（**未实测**） |
| 未登录 | 否（401） | 否 | 否 |
| 过期 Token | 由 Auth 拒绝 | 否 | 否（**未实测**） |
| 持有历史通知的用户 | 通知仅通用标题/ID，无评论文本 | 否 | — |

**重要边界：** 对方在删除前已经通过页面、截图、备份、通知渠道看到/保存的原文，服务端无法撤回。软删除只能保证删除后不再由服务端重新提供原文。

## 3. 数据流与泄露点

```
创建评论 → PostgreSQL entry_comments → REST/Realtime → Flutter 内存
                                      → notification trigger → notifications（原实现复制正文）
                                      → Android 通知
删除评论 → guard 把 body 改 [deleted] → Realtime UPDATE → UI tombstone
                                      → 历史通知/本地系统通知（原实现可能保留文本）
```

审计发现并修复的泄露点：

1. 通知 trigger 将评论正文复制到 `notifications.body`；
2. 根评论删除级联软删除其他用户回复；
3. 评论 API/解析过滤 tombstone，无法展示保留的回复树；
4. 客户端删除成功后若刷新失败，旧正文仍留在内存。

## 4. SQL 权限矩阵实测

| 场景 | 结果 |
|---|---|
| 评论作者/条目创建者读取正常评论 | PASS |
| 合法成员读取 tombstone | PASS（body=`[deleted]`） |
| 非空间成员读取正常/tombstone | PASS（REST `200 []`） |
| 未登录读取 | PASS（REST 401 permission denied） |
| 条目创建者删除对方根评论 | PASS（REST PATCH 200，body 脱敏） |
| 评论作者删除自己的评论 | PASS（本地 SQL/前轮验证） |
| 普通成员删除非自己评论 | PASS（拒绝，UPDATE 0） |
| 非成员删除 | PASS（拒绝） |
| 直接 UPDATE body（删除后） | PASS（REST 200 []，无行被修改） |
| 修改 parent_comment_id | PASS（403 `entry_comment_immutable`） |
| 修改 reply_to_profile_id | 由同一 guard 拦截（未单独 HTTP 实测） |
| 跨笔记父评论 | PASS（触发器拒绝，前轮+本轮预演） |
| 物理 DELETE | PASS（REST 200 []，无 DELETE policy，行仍在） |
| 客户端 RPC 伪造通知 | PASS（内部 helper 无 authenticated EXECUTE） |
| 已解绑成员 | **NOT TESTED** |
| 过期 Token | **NOT TESTED** |

## 5. REST API 实测

使用本地隔离 Supabase + 虚构评论，`deadbeef-*` 测试数据已清理。

| 步骤 | HTTP/结果 |
|---|---|
| B 创建根评论 | 201，body 原文 |
| A 创建回复 | 201，parent/reply target 正确 |
| 删除前 A/B 读取 | 200，原文可见（合法成员） |
| 删除前外部用户读取 | 200 `[]` |
| A（条目创建者）PATCH `deleted_at` | 200，返回 body=`[deleted]` |
| 删除后 A/B 读取 | 200，body=`[deleted]` |
| 删除后外部用户读取 | 200 `[]` |
| 删除后读取子回复 | 200，回复 body 保留，parent 指向 tombstone |
| 作者删除后尝试改 body | 200 `[]`，无变更 |
| 修改 parent | 403 `entry_comment_immutable` |
| 物理 DELETE 尝试 | 200 `[]`，无删除 |
| 非成员 INSERT | 403 RLS |
| 无 Auth 读取 | 401 |

嵌套/分页/多条件过滤：**NOT TESTED**（本轮按 ID/空间过滤验证）。

## 6. Realtime old/new 实测

方法：本地 Realtime WebSocket，B 合法成员订阅 `entry_comments`，A 删除 B 的根评论。

| 事件 | 实际 payload |
|---|---|
| INSERT（删除前） | `record.body` 原文（合法成员在删除前本就可读；不能撤回） |
| UPDATE（删除后） | `record.body = "[deleted]"`；`old_record = {"id": ...}`，**不含原文** |
| 删除后重新查询 | tombstone body `[deleted]` |
| 非成员订阅/断线重放 | **NOT TESTED** |
| Replica identity | 默认主键；old_record 仅主键 |

结论：**删除后的 UPDATE 未泄露原文**；删除前的 INSERT 传播属于正常实时可见性，客户端已获得的内容无法撤回。

## 7. 通知摘要审计

原实现 `notify_entry_comment` 写入 `left(new.body,300)`，删除评论后历史通知仍可能保留原文。

**已修复：** 评论/回复通知不再复制正文，`notifications.body` 为空字符串；标题为通用类型，仅保留 actor/target/comment ID。客户端消息中心在 body 为空时显示标题；Android 本地通知只显示“谁评论/回复了你”，不显示正文。

验证：

- SQL 插入根评论/回复后，对应 notifications.body = 空；
- 删除根评论后，通知记录仍存在但无原评论文本；
- 生产 notifications 表尚未创建（本地为测试数据），不存在需要清理的生产历史通知；
- `notification_delivery_logs`/系统通知均未保存评论正文；
- 已经投递到 Android 通知栏的旧通知无法远程撤回（见残余风险）。

## 8. Flutter 缓存检查

实际使用：

- 评论仅保存在页面 `_comments` 内存和 Repository 返回值；
- 无 SQLite/Hive/评论 SharedPreferences 持久缓存；
- SharedPreferences 有通知设置、封面状态、伴侣活动已读时间，**不存评论正文**；
- 通知 payload 只含 notification/target ID，不含正文。

修复：

- 删除成功后先乐观地把内存中的评论标记为 `markDeleted`（body=`[deleted]`），再 reload；即使离线刷新失败，旧正文不再同时显示在评论区；
- 页面重新进入/App 重启通过 API 获取 tombstone；
- 已展示的 Android 通知/截图/系统记录无法撤回。

## 9. 回复树完整性

- 删除父评论不再级联删除回复；回复保留 `parent_comment_id`；
- 合法成员 API 获取 tombstone 根 + 活跃回复；
- 客户端显示“这条评论已删除”，其下回复继续展示；
- 回复计数只统计活跃评论；
- 禁止回复已删除父评论（validator 检查 deleted_at is null）；
- Widget 测试已覆盖：tombstone 占位 + 回复存活 + 原文不可见；
- 多层回复/排序/通知定位：**部分 NOT TESTED**。

## 10. 并发与异常

| 场景 | 状态 |
|---|---|
| 删除 vs 回复并发 | **NOT TESTED** |
| 删除 vs 通知 trigger 并发 | **NOT TESTED** |
| 删除 vs 消息中心读取并发 | **NOT TESTED** |
| 重复删除 | PASS（UPDATE 幂等；deleted_at 已非空时 RLS 不再匹配） |
| 删除重试 | PASS（无副作用） |
| 网络断开时删除 | **NOT TESTED** |
| 已删除父评论继续回复 | 触发器拒绝（设计；未单独 HTTP 实测） |
| 解绑与删除并发 | **NOT TESTED** |

## 11. 发现的漏洞

| ID | 严重度 | 问题 | 处理 |
|---|---|---|---|
| P1 | 高 | 通知 trigger 复制评论原文，删除后历史通知仍含正文 | **已修复**：不复制正文 |
| P2 | 高 | 父评论删除级联删除其他用户回复 | **已修复**：移除 cascade；保留回复树 |
| P3 | 中 | 删除成功后刷新失败，旧正文仍留在内存 | **已修复**：乐观 tombstone |
| P4 | 中 | tombstone SELECT 权限扩大（同空间成员可读） | 设计接受；body redact；当前生产 deleted=0；需产品明确批准 |
| P5 | 低 | push token owner 可把 revoked_at 改回 | 未部署 dispatcher；未来必须二次校验 active membership |
| P6 | 信息 | 删除前已收到的 Realtime/系统通知/截图无法撤回 | 架构限制，明确披露 |

## 12. 修复内容 / 修改文件

- `supabase/migrations/20261026100000_v030_comment_threads.sql`
  - 移除 `cascade_entry_comment_delete` 函数/trigger（并清理旧本地对象）；
  - tombstone 仍由 guard redact；回复保留。
- `supabase/migrations/20261026130000_v030_notifications.sql`
  - `notify_entry_comment` 不再写入评论正文（body 为空）。
- `lib/data/models/entry_comment.dart`：`isDeleted`、`markDeleted`。
- `lib/features/timeline/plans_notes_repository.dart`：读取/解析保留 tombstone。
- `lib/features/timeline/entry_comments_section.dart`：tombstone 占位、保留回复、仅统计活跃评论。
- `lib/features/timeline/timeline_screen.dart`：删除后乐观标记 tombstone。
- `lib/app/app_strings.dart`：`commentDeletedPlaceholder`。
- 测试：`entry_comment_test.dart`、`entry_comments_section_test.dart`。

## 13. 自动化测试

- `flutter analyze`：**No issues**
- `flutter test -j 1`：**635 PASS / 0 SKIP / 0 FAIL**
- 新增/更新测试：tombstone 解析、tombstone+回复树 Widget、原文不可见、计数。
- REST/Realtime 使用真实本地 HTTP/WebSocket，非 mock。
- 未覆盖项已标记 NOT TESTED。

## 14. 迁移 SHA-256（新，旧审批包作废）

| 文件 | SHA-256 |
|---|---|
| `20261026100000_v030_comment_threads.sql` | `867534c8250a3761331b1c4d7c1d6417782758e5bfdfaff36ea2ed9c00222249` |
| `20261026130000_v030_notifications.sql` | `1d4060e0bc1d6582c3bdeef11e170ed209199fbfc6a433364d93d97767a3d434` |

生产台账仍 41/41；两迁移均**未应用**。

## 15. 审批包

**需要更新：已更新为 `PRODUCTION_MIGRATION_APPROVAL.md`。**
所有旧 SHA-256 审批均失效，不得沿用。生产迁移仍需用户明确授权。

## 16. 残余隐私风险

1. 删除前已通过 Realtime/页面/Android 通知/截图获得的原文无法撤回。
2. 已投递到 Android 通知栏的旧通知不能远程擦除（新通知不含评论文本）。
3. tombstone 元数据（作者/时间/回复关系）对同空间成员可见；body 已脱敏。
4. 已解绑成员、过期 Token、Realtime 非成员订阅、并发删除/回复未实测。
5. push token 可被属主重新标记未 revoke；未来 dispatcher 必须校验 active membership，当前未部署推送。
6. 生产未迁移，所以所有生产结论仍是预演/本地，不是生产验收。

## 17. 结论

**CONDITIONAL GO（隐私门禁）。**

- 关键服务端原文泄露（P1）和回复误删（P2）已修复；
- tombstone 权限扩大需要产品明确接受；
- 生产迁移必须使用新哈希并重新审批；
- 真实生产迁移、生产 REST/Realtime、former member、并发与真机场景尚未执行/未测试。

**当前不得执行生产迁移；本轮生产零写入。**

## 18. 是否建议生产迁移

**CONDITIONAL GO：** 在明确接受以下条件后，可申请新的生产迁移授权：

1. 接受 tombstone 元数据对同空间成员可见、正文已脱敏；
2. 接受“删除前已被对方看到/截图/通知的原文无法撤回”；
3. 使用新 SHA-256 重新审批，并在生产前完成 former member、Realtime 非成员、并发场景的补充验证；
4. 生产迁移仍按低峰窗口、备份、分阶段执行。

在未完成上述条件及用户明确授权前：**不建议执行生产迁移。**
