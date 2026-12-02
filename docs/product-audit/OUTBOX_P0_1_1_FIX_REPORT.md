# P0-1.1 Outbox 二次修复报告

> 项目：`F:\Between-Us`　版本 `0.8.0+8000`　基线 `16b632b`
> 依据：[OUTBOX_P0_1_ACCEPTANCE_REPORT.md](OUTBOX_P0_1_ACCEPTANCE_REPORT.md)（P0-1 独立验收 FAIL）
> 执行时间：2026-12-02
> 本轮只修 **DEF-1** 与 **DEF-2**。未改 Migration、未改 Supabase 契约、未扩大 Outbox 业务范围、未触碰 UI 2.3.1 文件、未执行任何 git 写操作、未构建 release APK。

---

## 一、两个缺陷的根因与修复

### DEF-1｜读取异常被转换为空队列，导致已有数据被覆盖

#### 根因

修复前 `_readUnlocked()`（`write_outbox.dart:356-366`）把三类完全不同的情况折叠成同一个返回值 `[]`：

```dart
try {
  raw = await _store.read();
} catch (error) {
  debugPrint('[outbox] read failed: ${error.runtimeType}');
  return const <WriteOutboxEntry>[];   // ← 读失败 ≡ 空队列
}
```

而**全部六个**读改写方法都以 `await _readUnlocked()` 开头，然后把结果整体写回：

| 方法 | 修复前的破坏性写法 | 后果 |
| --- | --- | --- |
| `enqueue` | `current = [...await _readUnlocked()]; current.add(entry); _writeUnlocked(current)` | 读失败 → 磁盘只剩新条目 |
| `flush` | 同上，循环内 `await _writeUnlocked(current)` | 读失败 → 磁盘被清空 |
| `deleteEntry` | `removeWhere` 后 `_writeUnlocked` | 读失败 → 无差别删空 |
| `resetAttempts` | 同模式 | 读失败 → 队列被单条覆盖 |
| `resetAllPermanentFailures` | 同模式 | 同 |
| `clearForUser` | 同模式 | 读失败 → 全清 |

独立验收已复现：`before=[keep-1, keep-2]` → 一次读失败 + 一次 `enqueue` → `after=[new-1]`，且返回 `enqueued`（成功）。

#### 修复

1. **三态区分**：新增 `_load()` 返回 `List<WriteOutboxEntry>?` —— `null` 表示读/解析失败，`[]` 表示确实为空。两者不再混淆。
2. **新增可识别异常**：`WriteOutboxReadException`。`entries()` 在读取失败时抛出它，永不返回空列表。
3. **新增非抛出读取**：`tryEntries()` 返回 `null` 表示不可读，供 UI 面板使用。
4. **统一的读改写入口** `_mutate()`：

```dart
Future<T> _mutate<T>({
  required Future<T> Function(List<WriteOutboxEntry> current) body,
  required T onReadFailure,
}) {
  return _serialize(() async {
    final current = await _load();
    if (current == null) return onReadFailure;   // 根本不执行 body
    return body(List<WriteOutboxEntry>.from(current));
  });
}
```

读失败时 **`body` 不会被调用**，因此不存在"写盘"这个动作。

5. **六个方法的读失败返回值**：

| 方法 | 读失败时 | 语义 |
| --- | --- | --- |
| `enqueue` | `storageFailed` | 明确告知"没保存"，调用方提示用户 |
| `flush` | `WriteOutboxFlushReport(readFailed: true)` | 本轮不重放、不写盘 |
| `deleteEntry` | no-op（不写） | 不误删 |
| `resetAttempts` | `false` | 未重新武装 |
| `resetAllPermanentFailures` | `0` | 未改动任何条目 |
| `discardAllForUser` | `false` | 拒绝在不可读时执行破坏性操作 |

6. **损坏数据优先保留**：JSON 解析失败 / 非 List / 部分条目损坏时，先经 `WriteOutboxQuarantineStore.quarantine()` 把**原始字节**存到 `between_us.write_outbox.corrupt.v1.<ts>`，再返回 `null`。**主队列的字节不被改动**（修复前会写入 `[]`）。
   - 每个不同的 blob 只隔离一次（`_quarantinedFingerprints` 去重），避免反复读取把存储写满。
   - 部分损坏时**保留可解析的行**并隔离原始 blob，不丢有效数据。

7. **写入失败不再被忽略**：`flush` 中每次 `_writeUnlocked(current)` 的返回值现在被检查，累计进 `WriteOutboxFlushReport.persistFailed`（DEF-3，顺带修掉）。

### DEF-2｜登出删除尚未同步的 Outbox 数据

#### 根因

`app_controller.dart:2552`（修复前）：

```dart
unawaited(WriteOutbox.shared.clearForUser(cachedUserId));  // 登出即删
```

调用链：`signOut()` → `_syncSession(null)` → `_applySessionSnapshot(userId: null)` → `_clearAuthenticatedState()`。

而 `clearForUser` 的实现是对该 userId 的条目执行 `removeWhere` + 写回，属**永久删除**。登出确认框（修复前）只说"清理登录状态、昵称和偏好"，未提待同步内容。

独立验收复现：A 的 2 条未同步文本在登出后消失。

#### 修复

1. **登出不再触碰 Outbox**：删除 `_clearAuthenticatedState` 中的 `clearForUser` 调用。登出只清会话、资料缓存、快照缓存、媒体缓存。
2. **隔离不依赖删除**：`flush` 本就按 `userId` + `spaceId` 过滤（`write_outbox.dart:flush` 的 `inScope` 过滤），B 的会话取不到 A 的条目。原有隔离机制**完整保留**。
3. **显式删除与登出分离**：
   - `discardAllForUser(userId)` — 新增，明确的破坏性操作，仅在账户注销时调用。
   - `clearForUser` — 标记 `@Deprecated`，内部转调 `discardAllForUser`，防止旧调用点静默触发删除。
4. **账户注销仍清理**：`deleteAccount()` 在服务端删除成功后，用**注销前捕获的** `_selfProfileId` 调用 `discardAllForUser`。理由：账户已不存在，重放只会永久失败。
5. **登出提示**：确认框改为 `FutureBuilder`，先立即弹窗，待同步条数异步填入：
   - 有条目：`"这台设备上还有 N 条尚未同步的内容，会保留在本机；下次用同一账号登录后会继续同步。"`
   - 无条目：沿用原文案。
   - 读取失败/超时：退回原文案，**绝不阻塞弹窗**。

---

## 二、六个读改写方法逐项核查

| # | 方法 | 是否读 `_load()` | 读失败是否执行写 | 读失败返回值 | 结论 |
| --- | --- | --- | --- | --- | --- |
| 1 | `enqueue` | ✅ | ❌ 不写 | `storageFailed` | PASS |
| 2 | `flush` | ✅ | ❌ 不写 | `readFailed: true` | PASS |
| 3 | `deleteEntry` | ✅ | ❌ 不写 | no-op | PASS |
| 4 | `resetAttempts` | ✅ | ❌ 不写 | `false` | PASS |
| 5 | `resetAllPermanentFailures` | ✅ | ❌ 不写 | `0` | PASS |
| 6 | `discardAllForUser` | ✅ | ❌ 不写 | `false` | PASS |

补充核查：

| 方法 | 说明 |
| --- | --- |
| `clearAll` | 唯一的无条件写（`_writeUnlocked(const [])`）。**无业务调用点**，仅作显式"丢弃全部"入口 |
| `pendingCount` / `permanentFailureCount` / `permanentFailures` | 只读，读失败时按 0 / 空处理（UI 计数，不写盘，安全） |
| `_quarantine` | 只写隔离键，不写主键 |

---

## 三、登出前后数据保留证据

### 3.1 单元测试证据

`test/write_outbox_data_safety_test.dart` → `DEF-2 · sign-out keeps unsent data`

```
✓ entries survive a plain sign-out (no destructive call)
   seed 2 条 → 断言 blob 字节未变、pendingCount(user-a)==2
✓ the original account recovers its rows after signing back in
   A 入队 → B 登录并 flush → 新实例 A 登录 → flush 发出 a-1
✓ an explicit discard is separate and still works
✓ an error during sign-out cannot delete the outbox
   读失败状态下调用 discard/clearForUser → blob 字节未变
```

### 3.2 代码证据

```dart
// lib/app/app_controller.dart:2542-2557（修复后）
void _clearAuthenticatedState() {
  final cachedUserId = _selfProfileId;
  ...
  if (cachedUserId != null) {
    unawaited(_snapshotCache.clearUser(cachedUserId));
    // Signing out ends the session; it must NOT discard unsent text ...
    unawaited(HomeSnapshotCache.shared.clearUser(cachedUserId));
    unawaited(ComposerDraftStore.shared.clearForUser(cachedUserId));
    // NOTE: no WriteOutbox call
```

顺带去掉了原本重复 4 次的 `HomeSnapshotCache.shared.clearUser`（HEAD 中即存在）。

### 3.3 登出对话框

`settings_more_screen.dart`：`FutureBuilder<int>` + `initialData: 0`，先弹窗、后填数。已由 `widget_test.dart` 的 `sign out returns authenticated users to the email OTP gate` 覆盖（此前该测试因阻塞失败，修复后通过）。

---

## 四、A/B 用户隔离测试结果

| 验证点 | 结果 | 证据 |
| --- | --- | --- |
| A 有待同步数据时登出，数据仍在 | PASS | `entries survive a plain sign-out` |
| B 登录后不能读取 A 的数据 | PASS | `flush` 按 `userId` 过滤；`another account cannot read or flush the first account rows` |
| B 的 flush 不会同步 A 的数据 | PASS | 同上，`sent == ['b-1']` |
| A 再次登录可恢复并处理 | PASS | `the original account recovers its rows after signing back in`（新实例） |
| 用户主动删除仍有效 | PASS | `deleteEntry removes exactly one row`、`an explicit discard is separate and still works` |
| 登出中异常也不误删 | PASS | `an error during sign-out cannot delete the outbox` |

---

## 五、新增测试清单

新增文件 `test/write_outbox_data_safety_test.dart`（20 项）：

**DEF-1 组（读失败）**
1. `enqueue does not overwrite the queue when the read fails`
2. `flush aborts without writing when the read fails`
3. `deleteEntry does not delete anything when the read fails`
4. `resetAttempts reports failure and keeps the queue`
5. `resetAllPermanentFailures reports 0 and keeps the queue`
6. `discardAllForUser refuses to act on an unreadable queue`
7. `entries() throws instead of returning an empty list`
8. `tryEntries returns null (not empty) on read failure`
9. `the queue is intact on the next successful read`

**DEF-1 组（损坏数据）**
10. `unparseable JSON keeps the raw bytes and reports failure`
11. `a non-list payload keeps the raw bytes`
12. `partial corruption salvages valid rows and preserves the blob`
13. `a genuinely empty store reads as an empty queue, not a failure`

**DEF-1 组（写入失败）**
14. `failing store yields storageFailed and nothing is claimed`
15. `flush surfaces a persist failure instead of swallowing it`

**DEF-2 组（登出与隔离）**
16. `entries survive a plain sign-out (no destructive call)`
17. `another account cannot read or flush the first account rows`
18. `the original account recovers its rows after signing back in`
19. `an explicit discard is separate and still works`
20. `an error during sign-out cannot delete the outbox`

改造的旧测试（语义随修复更新，非放宽）：
- `write_outbox_test.dart`：`a corrupted blob is discarded` → `a corrupted blob is preserved and reported, never cleared`
- `write_outbox_reliability_test.dart`：`a corrupted blob is reset instead of wedging the app` → `a corrupted blob is preserved instead of wedging the app`

---

## 六、实际测试命令与结果

```
flutter analyze lib/data/write_outbox.dart lib/features/settings \
                lib/features/timeline lib/app/app_controller.dart
→ No issues found!  (exit 0)

flutter test test/write_outbox_test.dart \
             test/write_outbox_reliability_test.dart \
             test/write_outbox_data_safety_test.dart
→ +58: All tests passed!  (exit 0)

flutter test test/sync_health_test.dart test/plans_notes_write_test.dart \
             test/plans_notes_local_first_test.dart \
             test/plans_notes_idempotency_test.dart \
             test/timeline_screen_test.dart test/exit_space_test.dart \
             test/invite_flow_test.dart
→ +74: All tests passed!  (exit 0)

flutter test        # 全量
→ EXIT=0
   00:48 +989 ~13: 13 skipped tests.
   00:48 +989 ~13: All other tests passed!
```

| 项目 | 数值 |
| --- | --- |
| 通过 | **989** |
| 跳过 | 13（仓库既有的设备/真机 skip 标记） |
| 失败 | **0** |
| 退出码 | **0** |

对比 P0-1 基线（969 通过），本批新增 20 项，总数 989。

---

## 七、剩余风险

| # | 风险 | 影响 | 状态 |
| --- | --- | --- | --- |
| R1 | 真实登录态下冷启动 flush 未实测 | 条目是否自动重放未在真机验证 | **BLOCKED**（需真实测试账号 + Supabase 实例） |
| R2 | 真实 Supabase 的 23505 语义未端到端验证 | 幂等在本地回调层成立 | **BLOCKED**（禁止写生产库） |
| R3 | 隔离仍依赖客户端过滤 | 若服务端 RLS 失效，B 的请求仍可能命中 A 的行；但 `flush` 不会取出 A 的 payload，故不会主动发送 | 依赖既有 RLS（服务端已收口） |
| R4 | 部分损坏时有效行会随下一次写入落盘 | 原始 blob 已隔离，但主键在首次后续写入时被替换为"仅有效行" | 可接受（数据已备份）；如需严格只读需产品决策 |
| R5 | 隔离键无上限清理 | 隔离副本随损坏次数增长（已按 blob 指纹去重） | 低；建议后续加"仅保留最近 N 份" |
| R6 | 队列只覆盖 plans/notes create | 评论/QA/Bucket/信箱离线写仍直接失败 | 已知范围限制（非本批范围） |
| R7 | 无 connectivity 监听 | 网络恢复后需用户操作或手动重试 | 已知范围限制 |

---

## 八、变更清单

```
lib/data/write_outbox.dart                     | 771 ++++++---  (三态读取、_mutate、隔离、persistFailed)
lib/app/app_controller.dart                    |  18 +-      (登出不删；注销才删)
lib/features/settings/settings_more_screen.dart|  47 +-      (登出提示待同步条数)
lib/features/settings/sync_health.dart         |  63 +-      (queueUnreadable、永不以 0 冒充未知)
lib/features/settings/sync_health_screen.dart  |  35 +-      (tryEntries、不可读时显示 —)
test/write_outbox_test.dart                    |  47 +-      (损坏数据语义更新)
test/write_outbox_reliability_test.dart        |  (同步更新损坏数据断言)
test/write_outbox_data_safety_test.dart        |  新增 20 项
```

**未提交，等待独立验收。**
