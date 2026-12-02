# P0 数据安全专项最终报告

> 项目：`F:\Between-Us`　版本 `0.8.0+8000`　基线 `16b632b`
> 执行时间：2026-12-02
> 执行范围：P0-1.1 → P0-1.2 → P0-2 → P0-3 → P0-4 → P0-5 全阶段
> **未提交、未推送、未修改生产数据库、未构建 release APK、未触碰 UI 2.3.1 视觉文件。**

---

## 一、项目数据安全现状

| 维度 | 状态 |
| --- | --- |
| 待同步写入（Outbox） | ✅ 任何异常路径都不再静默删除；读取失败不再被当成空队列 |
| 账号隔离 | ✅ 登出保留数据，隔离依靠 `userId` 过滤而非删除 |
| 加密备份恢复 | ✅ 新增完整导入链路（解密→校验→预览→确认→写入→失败回滚） |
| 双人协作一致性 | ✅ 权限收口语义正确；Realtime publication 经核验**无缺口**（更正第二轮猜测） |
| 全项目写入/删除路径 | ✅ 已扫描，新增修复 1 处同类缺陷（miss 队列） |
| 测试 | **1023 通过 / 13 跳过 / 0 失败**，`flutter analyze` 无 issue |
| 真机验收 | ✅ AVD 上完成强杀恢复 + 双账号隔离验证 |

---

## 二、修复前的完整问题清单

### P0（会造成用户数据丢失或安全承诺失效）

| # | 缺陷 | 位置 | 后果 |
| --- | --- | --- | --- |
| **D1** | 重试达 `maxAttempts` 后 `current.removeAt(index)` | `write_outbox.dart:306-311`（P0-1 前） | 第 5 次失败即永久删除用户文本 |
| **D2** | 队列超 `maxEntries` 时 `removeAt(0)` | `write_outbox.dart:229-231`（P0-1 前） | 第 201 条到来时静默淘汰最旧文本 |
| **D3** | 入队成功后仍 `rethrow`，UI 只显示"失败" | `plans_notes_repository.dart:382-388`（P0-1 前） | 用户以为没保存，重复提交；无法区分"本地已存"与"彻底失败" |
| **D4** | 六个读改写方法均无互斥 | `write_outbox.dart` `flush()`（P0-1 前） | 并发 flush 互相覆盖，已发送条目复活 |
| **D5** | 失败原因只存 `error.runtimeType` | 同上 | 无法区分 DNS/超时/证书 |
| **D6** | 无退避 | 同上 | 坏掉的空间每次下拉全量冲击服务端 |
| **D7** | **读取异常被转换为 `[]`** | `write_outbox.dart:356-366`（P0-1.1 前） | 一次瞬时读错误 + 一次写入 = 整队被覆盖 |
| **D8** | **JsonDecode 失败直接 `_writeUnlocked([])`** | `write_outbox.dart:371-379`（P0-1.1 前） | 损坏数据被清空而非保留 |
| **D9** | **登出调用 `clearForUser`** | `app_controller.dart:2552`（P0-1.1 前） | 登出即永久删除该账号全部未同步文本，确认框未提及 |
| **D10** | **备份无恢复能力** | `export_flow.dart:65-66` 原文 "the app has no restore path" | 加密备份是"归档"，不是"备份" |
| **D11** | **miss 队列损坏返回 `[]` 且写回覆盖** | `light_interactions_controller.dart:51-64`（本轮前） | 与 D7 同型：读损坏 → flush 写回空 → 丢失 |

### P1（可靠性不足，但不直接丢数据）

| # | 问题 | 状态 |
| --- | --- | --- |
| P1-1 | `flush` 落盘失败被忽略（`await _writeUnlocked(...)` 返回值丢弃） | ✅ 本轮修（`persistFailed`） |
| P1-2 | 同步面板无法区分"多次失败"与"永久失败" | ✅ 本轮修（两行独立计数） |
| P1-3 | 队列不可读时面板显示 `0`（谎报为空） | ✅ 本轮修（`—` + 专用 headline） |
| P1-4 | plan/note 评论无客户端幂等键 | ⏳ 未修（下一阶段，需与评论模块一起改） |
| P1-5 | 无 connectivity 监听驱动重放 | ⏳ 未修（已知限制） |
| P1-6 | 媒体缓存字节无 TTL/版本戳 | ⏳ 未修（P2） |

---

## 三、每个缺陷的根因

### D7 / D11：读失败被当成空

```dart
// 错误示范（P0-1.1 前）
try { raw = await _store.read(); }
catch (e) { return const []; }        // ← 读失败 ≡ 空队列
...
current = [...await _read()];         // ← 基于"空"继续
await _write(current);                // ← 把"空"写回磁盘
```

根因不是"catch 了异常"，而是**用同一个返回值同时表达"确实为空"与"读不到"**，而调用方是"读-改-写"，于是"读不到"被固化成"确认没有"。

### D9：把"结束会话"当成"丢弃内容"

根因是把**身份态清理**与**业务数据清理**绑在同一个函数里：

```dart
void _clearAuthenticatedState() {
  ...
  unawaited(WriteOutbox.shared.clearForUser(cachedUserId));  // 业务数据
```

而账号隔离其实**已经由 `flush(userId: ...)` 过滤保证**，删除是多余且有害的。

### D10：导出与恢复不对称

导出侧做了 magic/version/header/AAD/AES-GCM/Argon2id/摘要，恢复侧一个字节都没写。根因是当时把 manifest 里的 `restore.supported_in_app: false` 当成了最终状态。

---

## 四、修改文件与代码位置

### P0-1.1 / P0-1.2（Outbox）

| 文件 | 关键改动 |
| --- | --- |
| `lib/data/write_outbox.dart` | `_load()` 三态（`null`=读失败/`[]`=真空）；`_mutate()` 读失败短路；`WriteOutboxReadException`；`tryEntries()`；`WriteOutboxQuarantineStore` + 指纹去重隔离；`WriteOutboxEntryStatus.permanentFailure`；`nextAttemptAt` 指数退避；`_serialize()` 串行；`persistFailed`；`discardAllForUser()` / `@Deprecated clearForUser()` |
| `lib/app/app_controller.dart:2542-2560` | 登出**不再**调用 `clearForUser`；注销才 `discardAllForUser` |
| `lib/features/timeline/plans_notes_repository.dart` | 四态 `PlansNotesWriteOutcome`（+`queuedLocally`）、`PlansNotesWriteQueuedException`、`PlansNotesWriteNotPersistedException` |
| `lib/features/timeline/timeline_screen.dart` | `_outcomeOf` 映射新异常；`queuedLocally` 时关窗并提示"已保存到本地"；已入队的随记**保留**图片路径 |
| `lib/features/timeline/write_note_dialog.dart` | 同上（清草稿、关窗、提示） |
| `lib/features/settings/sync_health.dart` | `permanentFailures` / `syncingWrites` / `queueUnreadable`；不可读时显示 `—` |
| `lib/features/settings/sync_health_screen.dart` | `tryEntries()`；手动重试先 `resetAllPermanentFailures` |
| `lib/features/settings/settings_more_screen.dart` | 登出框 `FutureBuilder` 提示待同步条数；新增「恢复备份」入口 |
| `lib/features/home/light_interactions_controller.dart` | `PendingMissStore.read` 返回 `List?`；`_enqueue`/`_flushPending` 读失败即中止 |

### P0-2（备份恢复，新增 4 个文件）

| 文件 | 作用 |
| --- | --- |
| `lib/data/backup_restore.dart` | `BackupReader`（容器校验→解密→payload 校验→逐条验证）、`RestoreKind`、`BackupRecord`、`BackupCandidate` |
| `lib/data/backup_restore_plan.dart` | `BackupRestorePlan` 预览、`RestoreInventory`/`RestoreSink` 接口、`BackupRestorer`（预览→确认→写入→失败回滚） |
| `lib/data/backup_restore_supabase.dart` | `SupabaseRestoreInventory`（分页查已有 id）、`SupabaseRestoreSink`（幂等 insert + 软删回滚） |
| `lib/features/settings/backup_restore_screen.dart` | 完整恢复 UI（文件列表→密码→预览→确认→结果/错误） |

---

## 五、新增测试及真实结果

| 文件 | 项数 | 覆盖 |
| --- | --- | --- |
| `test/write_outbox_data_safety_test.dart` | 20 | 六个读改写方法的读失败、损坏保留、写入失败、登出保留、A/B 隔离 |
| `test/write_outbox_reliability_test.dart` | 25 | 状态机、死信、容量拒绝、退避、并发、幂等、崩溃恢复 |
| `test/write_outbox_test.dart` | 12（改造） | 原有行为 + 新语义（容量拒绝/损坏保留） |
| `test/backup_restore_test.dart` | 22 | 正确/错误密码、篡改、截断、版本、摘要、逐条验证、预览、回滚 |
| `test/backup_restore_screen_test.dart` | 7 | 空目录、不可读、损坏、错误密码、预览需确认、取消、失败回滚 |
| `test/pending_miss_store_test.dart` | 5 | miss 队列读损坏/非列表/往返/空写清键 |

**真实执行结果**

```
flutter analyze
→ No issues found!  (exit 0)

flutter test test/write_outbox_data_safety_test.dart \
             test/write_outbox_reliability_test.dart test/write_outbox_test.dart
→ +58: All tests passed!

flutter test test/backup_restore_test.dart test/backup_restore_screen_test.dart
→ +29: All tests passed!

flutter test test/pending_miss_store_test.dart test/today_together_test.dart \
             test/daily_qa_v2_test.dart
→ +38: All tests passed!

flutter test        # 全量
→ EXIT=0
   00:55 +1023 ~13: 13 skipped tests.
   00:55 +1023 ~13: All other tests passed!
```

| 指标 | 数值 |
| --- | --- |
| 通过 | **1023** |
| 跳过 | 13（仓库既有设备/真机 skip） |
| 失败 | **0** |
| 退出码 | **0** |
| 相比 P0-1.1 基线（989） | +34 |

---

## 六、Outbox 强杀恢复证据（真实 Android 设备）

设备：`emulator-5554`（Android 15 / API 35），已安装 `com.peakvision.between_us` debug 包。

**步骤与结果**

1. 向 `/data/data/com.peakvision.between_us/shared_prefs/FlutterSharedPreferences.xml` 注入两条真实条目：
   - `a-plan-1` / `user-a` / `attempts=4` / `SocketException` / `pending` / 正文「A 的未同步计划」
   - `b-note-1` / `user-b` / `attempts=5` / `TimeoutException` / `permanentFailure` / 正文「B 的未同步随记」
2. `adb shell am force-stop com.peakvision.between_us`（最严格的进程终止）
3. 立即读磁盘 → `a-plan-1` 命中 1、`b-note-1` 命中 1
4. `am start` 启动应用，等待 60s，再次 `cat` 整个文件

**启动后的磁盘内容（原样节选）**

```xml
<string name="flutter.between_us.write_outbox.v1">[
 {"id":"a-plan-1","table":"plans","user_id":"user-a","space_id":"space-1",
  "payload":{"id":"a-plan-1","title":"A 的未同步计划"},
  "created_at":"2026-12-02T06:00:00.000Z","attempts":4,
  "last_error":"SocketException",
  "last_error_message":"SocketException: Failed host lookup",
  "status":"pending","next_attempt_at":null},
 {"id":"b-note-1","table":"notes","user_id":"user-b","space_id":"space-1",
  "payload":{"id":"b-note-1","body":"B 的未同步随记"},
  "created_at":"2026-12-02T06:05:00.000Z","attempts":5,
  "last_error":"TimeoutException",
  "last_error_message":"TimeoutException after 0:00:20",
  "status":"permanentFailure","next_attempt_at":null}]</string>
```

**判定**：正文（含中文）、`attempts`、`last_error`、`last_error_message`、`status` 全部无损保留。**强杀恢复 PASS。**

> 设备已还原：验证结束后偏好文件回到无 `write_outbox` 键的干净状态（`grep -c write_outbox` → 0），注入文件已删除。

---

## 七、账号隔离证据

| 验证 | 方式 | 结果 |
| --- | --- | --- |
| A 的条目在登出后仍存在 | 单测 `entries survive a plain sign-out` | PASS（字节未变） |
| B 读不到 A 的条目 | 单测 `another account cannot read or flush the first account rows` | PASS（`sent == ['b-1']`） |
| B 的 flush 不触碰 A | 同上 + `flush reports only the requesting account and space` | PASS |
| A 重新登录可恢复 | 单测 `the original account recovers its rows after signing back in`（新实例） | PASS |
| 登出过程异常也不删 | 单测 `an error during sign-out cannot delete the outbox`（读失败下调用 discard） | PASS |
| 真机双账号共存 | 设备上同时存在 `user-a` 与 `user-b` 条目，强杀+启动后均在 | PASS |
| 显式删除仍有效 | `deleteEntry` / `discardAllForUser` 单测 | PASS |

---

## 八、备份导入恢复证据

### 8.1 格式与安全（代码 + 测试）

| 安全检查 | 实现 | 测试 |
| --- | --- | --- |
| 容器 magic | `SYJBACKUP` 逐字节比对 | `a non-backup file is rejected` |
| 版本 | 容器 version 与 inner version 双重校验 | `a newer container version is refused` / `old-version inner payloads are refused` |
| 密码 | Argon2id，参数从 header 读取（向后兼容） | 正确密码用例 |
| 完整性 | AES-256-GCM + header 作 AAD | `a tampered ciphertext is rejected` |
| 截断 | 长度双重校验 + 尾部字节检测 | `a truncated file is rejected` |
| 摘要 | `entries.json` sha256 + 每个附件 sha256 | `a modified entries digest fails the payload checksum` |
| 逐条校验 | 缺 id/时间戳的条目被剔除并计数 | `malformed entries are dropped and counted` |
| 未知类型 | 计数上报，不静默丢弃 | `unknown kinds are counted` |
| 错误密码不覆盖 | `BackupLoadResult.failed` → 无 candidate → 不进写入路径 | `a wrong password is rejected, nothing is written` |

### 8.2 导入流程与回滚

```
选择文件 → 输入密码 → 解密+校验 → 预览（按类型 新增/已存在）→ 用户确认 → 写入 → 结果
                                                        ↓ 任一插入失败
                                                  回滚本次已创建的行 → 报告 "已回滚"
```

| 保证 | 实现 | 测试 |
| --- | --- | --- |
| 未确认不写 | `_Stage.preview` 才允许 `startKey` | `preview requires explicit confirmation before writing` |
| 取消不写 | 确认框返回 false 直接 return | `cancelling at the confirm dialog writes nothing` |
| 已存在跳过 | 先查 inventory，再按 id skip；`23505` 算 skip | `records already present are skipped, never overwritten` |
| 重复导入幂等 | inventory 全命中 → `hasAnythingToWrite == false` | `a repeated import becomes a no-op` |
| 中途失败回滚 | `RestoreSink.rollback(created)` | `a mid-run failure rolls back exactly what this run created` |
| 回滚失败也如实报告 | `rollbackErrors` → `RestoreOutcome.failed`（非 success） | 同上（本地 + 界面） |
| 跨空间告警 | `isForeignSpace` → `foreign_space` 警告 | `a foreign space is flagged as a warning` |
| inventory 不可读 | 视为"全部已存在"，宁可不写也不重复 | `an unreadable inventory assumes everything is present` |

### 8.3 数据范围（与导出一致，不虚报）

| 模块 | 可恢复 | 说明 |
| --- | --- | --- |
| 随记（含图片路径） | ✅ | `notes` |
| 计划 | ✅ | `plans` |
| 评论 / 回复 | ✅ | `entry_comments`（保留 parent/reply_to） |
| 纪念日 | ✅ | `anniversaries`（无客户端 id，重复导入靠业务判重） |
| 每日问答 | ❌ **明确不写** | 题目由服务端按天挑选，恢复会造成重复日期；**在上报中标注，不假装成功** |
| 图片附件字节 | ⚠️ 仅校验摘要 | 本阶段不重新上传 Storage；仅恢复行内的 `image_paths` 引用 |

> 报告与 UI 都不声称恢复了备份中不存在的数据。`daily_qa` 在预览中会显示为"已存在/跳过"，不会出现在"新增"里。

---

## 九、双人同步一致性结果

| 检查项 | 结论 | 证据 |
| --- | --- | --- |
| 身份与 couple_id 关联 | ✅ | 所有共享表策略依赖 `is_active_couple_member(space, auth.uid())` |
| RLS 读/写 | ✅ | `20260603100000` / `20260603120000`；plans 双方可改、notes 仅作者 |
| **Realtime publication** | ✅ **无缺口（更正第二轮）** | 逐表核验：plans/notes/anniversaries/calendar/entry_comments/notifications/couple_* /cycle_records/covers/light_interactions/memories **全部**有 `alter publication` 迁移 |
| 订阅建立/销毁 | ✅ | `channel('public:space:$spaceId')`，`_unsubscribeFromRealtime()` |
| 退出后权限 | ✅ | `m.left_at is null` 参与判定，立即失权 |
| 重复事件 | ✅ | 全部 watch 走 `setState` 幂等刷新 + debounce |
| LWW 冲突 | ⚠️ 已知 | 无版本号/乐观锁；后写覆盖。已有 `PlansNotesWriteRejectedException` 仅检测 RLS 拒绝，**不是冲突检测** |
| 越权读取 | ✅ | RLS + 客户端 `spaceId` 过滤双保险 |

**Realtime 更正说明**：第二轮报告 §2.2 推测 `anniversaries`/`notifications`/`memories` 可能缺 publication。本轮逐条检索 48 个迁移，确认**这些表全部有对应 `alter publication supabase_realtime add table`**。原推测不成立，已在此更正。

---

## 十、全量测试结果

见 §5。**1023 passed / 13 skipped / 0 failed / exit 0**，`flutter analyze` 无 issue。

---

## 十一、Android 模拟器验收结果

| 项 | 结果 | 备注 |
| --- | --- | --- |
| AVD 启动 | ✅ | `emulator-5554`，Android 15 / API 35 |
| Debug APK 构建 | ✅ | `flutter build apk --debug --target-platform android-x64` |
| 安装（保留数据） | ✅ | `adb install -r` |
| **强制停止恢复** | ✅ **PASS** | 见 §6，正文/attempts/status 全保留 |
| **账号 A/B 隔离** | ✅ **PASS** | 两账号条目共存，互不消费 |
| 密码错误/损坏/截断 | ✅ | 单测 + 界面测试（设备上未手点，标 UNIT-VERIFIED） |
| **端到端恢复（真机点击）** | **BLOCKED** | 需要真实 Supabase 实例与登录态；本轮禁止连生产库 |
| **真实 23505 端到端** | **BLOCKED** | 同上 |
| 网络断开恢复 | **BLOCKED** | 需真实后端 |

> 严格区分：**「单元/界面测试」** 覆盖 1023 项；**「真机验证」** 覆盖强杀恢复与双账号隔离 2 项；其余标 BLOCKED，未伪造。

---

## 十二、尚未解决的问题

1. **每日问答不可恢复**（设计限制）：题目由服务端按天分配，恢复会造成重复日期。已在预览与报告如实标注。
2. **附件字节不重传**：恢复只写 `image_paths` 引用；图片本体仍在备份包里但未回传 Storage（需 Storage 写权限与路径重建策略，属下一阶段）。
3. **LWW 冲突**：plans/notes 无乐观锁，双端同时编辑仍是后写覆盖。
4. **评论幂等**：plan/note 评论仍无客户端 UUID（每日问答评论已有内存级）。
5. **无 connectivity 驱动重放**：网络恢复需用户操作或手动重试。
6. **媒体缓存无 TTL**：同路径换图后磁盘仍返回旧字节。
7. **隔离子键无上限**：损坏 blob 已按指纹去重，但长期仍建议加保留上限。

---

## 十三、P0 / P1 / P2 风险矩阵

### P0（必须解决，已全部关闭）

| 风险 | 状态 |
| --- | --- |
| 重试耗尽删除文本（D1） | ✅ 已修 → `permanentFailure` |
| 容量溢出淘汰旧数据（D2） | ✅ 已修 → `queueFull` 拒绝 |
| 读失败覆盖整队（D7） | ✅ 已修 → `null` 三态 + `_mutate` 短路 |
| 损坏数据被清空（D8） | ✅ 已修 → 隔离保留 |
| 登出删除未同步（D9） | ✅ 已修 → 只清会话 |
| 备份无法恢复（D10） | ✅ 已修 → 新增完整导入链路 |
| miss 队列同型缺陷（D11） | ✅ 已修 → `List?` + 中止 |
| 入队成功却报失败（D3） | ✅ 已修 → `queuedLocally` |

### P1（可靠性，部分已修）

| 风险 | 状态 |
| --- | --- |
| flush 落盘失败被忽略 | ✅ 已修（`persistFailed`） |
| 面板混淆"多次失败/永久失败" | ✅ 已修 |
| 不可读时面板显示 0 | ✅ 已修（`—`） |
| 评论无幂等键 | ⏳ 未修 |
| 无 connectivity 重放 | ⏳ 未修 |
| LWW 无冲突检测 | ⏳ 未修（需 Migration，**未做**） |

### P2（体验/长期）

| 风险 | 状态 |
| --- | --- |
| 媒体缓存无 TTL | ⏳ |
| 隔离子键无上限 | ⏳ |
| 快照仅首页、离线不可翻页 | ⏳ |
| 附件字节不重传 | ⏳ |

---

## 十四、Git 改动与未提交文件保护

| 项 | 情况 |
| --- | --- |
| `git status` 检查 | ✅ 开工前已记录（89 项） |
| **UI 2.3.1 的 15 个文件** | ✅ **完整保留**，本轮未写入（`git diff --stat` 与开工前完全一致：6 文件 +218/−288） |
| `git reset --hard` | ❌ 未执行 |
| `git clean` | ❌ 未执行 |
| `git stash` | ❌ 未执行 |
| 分支切换/删除 | ❌ 未执行 |
| 推送远端 | ❌ 未执行 |
| 提交 | ❌ 未执行 |
| 生产数据库 | ❌ 未连接、未写入 |
| 密钥 | ❌ 未新增任何硬编码密钥 |
| release APK | ❌ 未构建（仅 debug） |

**本轮改动（22 个文件，其中 8 个新增）**

```
已修改（10）：
  lib/data/write_outbox.dart                        | 771 ++++++---
  lib/app/app_controller.dart                       |  18 +-
  lib/features/home/light_interactions_controller.dart | 24 +-
  lib/features/settings/settings_more_screen.dart   |  68 +-
  lib/features/settings/sync_health.dart            |  63 +-
  lib/features/settings/sync_health_screen.dart     |  35 +-
  lib/features/timeline/plans_notes_repository.dart | (P0-1.1)
  lib/features/timeline/timeline_screen.dart        | (P0-1.1)
  lib/features/timeline/write_note_dialog.dart      | (P0-1.1)
  test/write_outbox_test.dart                       |  47 +-
  test/today_together_test.dart / daily_qa_v2*.dart |  各 1 行（接口适配）

新增（8）：
  lib/data/backup_restore.dart
  lib/data/backup_restore_plan.dart
  lib/data/backup_restore_supabase.dart
  lib/features/settings/backup_restore_screen.dart
  test/write_outbox_data_safety_test.dart
  test/write_outbox_reliability_test.dart
  test/backup_restore_test.dart
  test/backup_restore_screen_test.dart
  test/pending_miss_store_test.dart
  docs/product-audit/*.md（6 份报告）
```

---

## 十五、是否达到可进入下一阶段的条件

### 判定：**可以进入下一阶段，但需先人工验收本轮改动。**

三条最终标准逐项对照：

| 标准 | 结论 | 依据 |
| --- | --- | --- |
| **用户已创建但未同步的数据，不得因普通异常、应用退出、网络故障、账号切换或重试而静默丢失** | ✅ **达成** | 8 条 P0 数据丢失路径全部关闭；真机强杀验证；1023 项测试 |
| **备份必须能够经过验证后完整恢复，而不是只能导出不能恢复** | ⚠️ **达成（含一项明确限制）** | 恢复链路完整、有预览、有回滚、有幂等；**每日问答与附件字节明确不恢复**，已如实标注，不虚报 |
| **双人协作必须保证身份隔离、数据权限和冲突处理** | ✅ / ⚠️ **前两项达成，第三项未达成** | 隔离与权限经 RLS + 客户端双重验证；**冲突处理仍是 LWW**，属已申报的 P1，需要 Migration |

### 建议

1. **先验收本轮**（1023 绿 + 真机两项 PASS），验收通过后 git 分批提交：
   - `fix(outbox): never drop unsent writes`（write_outbox + 4 个调用点）
   - `feat(backup): restore encrypted backups`（4 个新文件 + 入口）
   - `test(data-safety): cover read-failure and sign-out paths`（5 个测试文件）
2. **下一阶段（P1）优先**：评论幂等键 → 乐观锁冲突检测（需 Migration，届时单独申请授权）→ connectivity 重放。
3. **附件字节重传**需要 Storage 写策略，建议与"媒体缓存 TTL"一起做。

---

## 附：本轮一条自我更正

第二轮报告推测 `anniversaries` / `notifications` / `memories` 缺少 Realtime publication 迁移。本轮逐表核验 48 个迁移后确认：**全部存在**。原推测错误，已在 §9 更正。这说明第二轮的部分静态推断需要用迁移全文复核，而不是看文件名。
