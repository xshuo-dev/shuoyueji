# P0-1 Outbox 修复 · 独立验收报告

> 项目：`F:\Between-Us`　应用 `com.peakvision.between_us` v0.8.0+8000
> 验收时间：2026-12-02
> 验收方式：**只读审查 + 隔离测试**。本轮未修改任何业务代码、测试代码、Migration、配置文件；未执行 `git reset/clean/stash/checkout/commit/push`；未触碰 14 项 UI 2.3.1 未提交改动；未连接或写入 Supabase 生产库；未生成正式发布 APK（仅构建 debug 包用于设备验证，构建产物在 `build/` 下，未纳入版本控制）。

---

## 0. 总判定

| 结论 | 内容 |
| --- | --- |
| **P0-1 是否建议正式验收通过** | **有条件通过（PASS WITH CONDITIONS）** |
| 理由 | 报告宣称的 5 项修复在代码与测试层全部成立，并在真实 Android 设备上验证了"强杀进程后 Outbox 完整恢复"。但独立验收过程中**发现 2 个此前未被覆盖的真实数据丢失路径**，二者都直接违反 P0-2 原则第 1 条，必须在 P0-1 正式关闭前修复。 |
| 具体条件 | 必须解决 §5 的 **DEF-1（读失败导致整队清空）** 与 **DEF-2（登出删除未同步文本且无提示）**；其余项可通过。 |

---

## 1. 逐项验收结果

| # | 验收项 | 结果 | 关键证据 |
| --- | --- | --- | --- |
| 1 | Outbox 持久化（真实介质 + 强杀恢复） | **PASS**（含 1 项限制） | §2 |
| 2 | 用户隔离 | **PASS（读/写隔离）** / **FAIL（登出销毁）** | §3 |
| 3 | 幂等与重复写入 | **PASS** | §4.1 |
| 4 | 永久失败恢复 | **PASS** | §4.2 |
| 5 | 队列容量与并发 | **PASS（容量）** / **FAIL（读失败路径）** | §4.3、§5 DEF-1 |
| 6 | 登出与删除 | **FAIL** | §5 DEF-2 |
| 7 | 存储异常不误报已保存 | **PASS** | §4.4 |

---

## 2. 持久化机制：明确结论

### 2.1 存储介质（代码 + 设备双重证据）

| 层 | 结论 | 证据 |
| --- | --- | --- |
| Dart 抽象 | `WriteOutboxStore`（`read`/`write` 两个字符串方法） | `lib/data/write_outbox.dart:170-176` |
| 生产实现 | `PrefsWriteOutboxStore` → `SharedPreferences.getInstance()` → `setString` / `getString` | `lib/data/write_outbox.dart:182-202` |
| 存储键 | `between_us.write_outbox.v1`（Dart 侧），落地为 `flutter.between_us.write_outbox.v1`（`shared_preferences` 自动加 `flutter.` 前缀） | `lib/data/write_outbox.dart:185`；`shared_preferences_legacy.dart:22` |
| Android 物理位置 | `/data/data/com.peakvision.between_us/shared_prefs/FlutterSharedPreferences.xml` | **设备实测**（见 §2.3） |
| 底层实现 | `LegacySharedPreferencesPlugin`（Java），`preferences.edit().putString(...).commit()` | `shared_preferences_android-2.4.23/.../LegacySharedPreferencesPlugin.java:87` |
| 写入时序 | `.commit()` **同步落盘**；Dart 侧 `Future<bool> setString` 在平台返回后才完成 | 同上 + `shared_preferences_legacy.dart:_setValue` 返回 `_store.setValue(...)` |
| 进程内缓存 | `SharedPreferences` 有 `_preferenceCache`，但首次读会走平台 `getAll` 从磁盘加载 | `shared_preferences_legacy.dart:107-129` |

**结论：Outbox 是真正的磁盘持久化，不是进程内队列。** 依据有三：
1. 代码路径是 `setString` → 平台 `commit()`（同步写 XML）；
2. 设备上文件实际存在且可读；
3. 强杀进程后条目仍在（§2.4）。

> **限制说明（必须记录）**：`LegacySharedPreferencesPlugin` 使用 `.commit()`，而 `SharedPreferencesPlugin.kt:81-92` 的 `data_store` 分支使用 DataStore，但设备上**不存在** `/data/data/.../files/datastore` 目录（实测 `ls` 返回 `No such file or directory`），说明实际生效的是 **legacy XML 后端**。这意味着：数据在 `shared_prefs/*.xml`，会被 Android 的 `ALLOW_CLEAR_USER_DATA`（设备实测该 flag 存在）与系统的"清除数据"一并清掉 —— 这是平台行为，非本修复缺陷，但需在文档中写明。

### 2.2 写入时机

| 时机 | 是否落盘 | 证据 |
| --- | --- | --- |
| 入队成功 | ✅ 立即 `commit()` | `write_outbox.dart:449-478`，`_writeUnlocked` 返回 false 则报 `storageFailed` |
| 每次重试后 | ✅ 逐条落盘 | `write_outbox.dart:640-642`（循环内 `await _writeUnlocked(current)`） |
| 出队（同步成功） | ✅ | 同上循环内 |
| 用户删除 | ✅ | `write_outbox.dart:482-489` |
| 登出清理 | ✅ | `write_outbox.dart:536-544` |

### 2.3 设备物理证据（原始命令与输出）

模拟器 `emulator-5554`（Android 15 / API 35），已安装 `com.peakvision.between_us` v0.8.0（debuggable）。

```
$ adb root
uid=0(root) gid=0(root) ...

$ adb shell ls -l /data/data/com.peakvision.between_us/shared_prefs/
-rw-rw---- 1 u0_a213 u0_a213  815 2026-11-27 03:30 FlutterSharedPreferences.xml
-rw-rw---- 1 u0_a213 u0_a213  130 2026-11-17 14:32 notification_plugin_cache.xml

$ adb shell ls -l /data/data/com.peakvision.between_us/files/datastore
ls: ...: No such file or directory        ← 证明未使用 DataStore 后端
```

### 2.4 强制终止 + 重启恢复实验（真实设备）

**实验步骤（全部在隔离测试数据上完成）**

1. 备份原始偏好文件到 `artifacts/prefs_backup_acceptance.xml`（815 字节）。
2. 构造一个含真实 Outbox 条目的偏好文件，写入**一条**记录：
   - `id = acceptance-plan-1`，`table = plans`
   - `payload.title = 验收测试计划文本`
   - `attempts = 4`，`last_error = SocketException`
   - `last_error_message = SocketException: Failed host lookup`
   - `status = pending`
3. `adb push` 到设备并 `chown/chmod` 到应用 uid。
4. 构建并安装含本次修复的 debug APK：`flutter build apk --debug --target-platform android-x64` → 成功。
5. `adb shell am force-stop com.peakvision.between_us`（模拟系统回收/用户强杀）。
6. 重新启动应用，等待 40s 后检查磁盘。

**结果**

```
# 注入后（注入即已落盘）
$ adb shell grep -c acceptance-plan-1 .../FlutterSharedPreferences.xml
1

# force-stop 之后，文件仍完整存在（md5 未变）
$ adb shell md5sum .../FlutterSharedPreferences.xml
6933b31740e5ebdd21d3b7442f4b64f2

# 应用重启并运行 40s 后，完整条目仍在磁盘上，字段一字未变：
$ adb shell cat .../FlutterSharedPreferences.xml
<string name="flutter.between_us.write_outbox.v1">[{"id":"acceptance-plan-1",
 "table":"plans","user_id":"user-a","space_id":"space-1",
 "payload":{"id":"acceptance-plan-1","title":"验收测试计划文本"},
 "created_at":"2026-12-02T06:00:00.000Z","attempts":4,
 "last_error":"SocketException",
 "last_error_message":"SocketException: Failed host lookup",
 "status":"pending","next_attempt_at":null}]</string>
```

**判定：PASS。**
- `attempts=4` 保留 → 重试次数不丢
- `last_error` / `last_error_message` 保留 → 失败原因不丢
- `status=pending` 保留 → 状态不丢
- 中文正文 `验收测试计划文本` 字节完整 → 用户文本不丢

> 说明：该条目 `user_id=user-a` 与设备当前登录账号无关，因此启动后的 `_flushQueuedWrites`（按 `userId` 过滤）不会尝试重放它，这正好让"仅恢复不消费"的观察成立。
> **未验证项**：应用在"真有未同步条目且处于登录态"时启动，`_flushQueuedWrites` 是否在启动路径上被调用 —— 见 §7 R1（标 BLOCKED）。

### 2.5 系统进程回收

- 通过 `am force-stop` 模拟，属于**最严格的进程终止**（比系统 LMK 回收更彻底）。
- 结果同 §2.4：文件完整。
- 结论：**PASS**。

### 2.6 设备状态还原

```
$ adb push artifacts/prefs_backup_acceptance.xml → /data/local/tmp/orig_prefs.xml
$ adb shell cp ... && chown/chmod ... && rm -f /data/local/tmp/*.xml
$ adb shell cat .../FlutterSharedPreferences.xml      ← 已回到 815 字节原始内容，无 write_outbox 键
$ grep -c write_outbox ...                             → 0
```
临时探针脚本与注入文件均已删除；`test/` 目录下只剩原有两个 Outbox 测试文件，无残留。

---

## 3. 用户隔离

### 3.1 读 / 写隔离 — PASS

| 机制 | 位置 | 效果 |
| --- | --- | --- |
| 入队绑定 `userId` + `spaceId` | `WriteOutboxEntry` 构造；`plans_notes_repository.dart:_queueInsert` 从 `auth.currentUser` 取 | 条目归属明确 |
| flush 按 `userId` + `spaceId` 过滤 | `write_outbox.dart:568-580` | B 的 flush 永远取不到 A 的条目 |
| 单测 | `flush reports only the requesting account and space`（`write_outbox_reliability_test.dart`） | **PASS** |
| 单测 | `concurrent enqueues of different ids all survive` | **PASS** |

隔离实验（隔离数据，非真实用户）：

```
DEFECT_B 前置状态：A 有 unsent-1、unsent-2；B 有 b-only
执行 clearForUser('user-a') 之后：
  A 剩余 = 0
  B 剩余 = ['b-only']
```

→ **B 的数据未被误删，A 的数据被删除**。这既证明"跨账号不误删"，也暴露了 §5 DEF-2。

### 3.2 "A 的数据不会同步到 B 的账号" — PASS

B 登录后 `_readUserId()` 返回 B 的 id，`flush` 的 `userId` 参数是 B，A 的条目被过滤，不会发出请求。代码层可证，且 §3.1 单测覆盖。

### 3.3 "A 再次登录后数据仍可恢复" — **FAIL**

因为 `clearForUser` 已把 A 的条目从磁盘永久删除（调用点 `app_controller.dart:2552`），A 再登录时队列里已经没有它的数据。这不是"读不到"，是"已经不存在"。

---

## 4. 幂等 / 永久失败 / 容量 / 存储异常

### 4.1 幂等与重复写入 — PASS

| 场景 | 结论 | 证据 |
| --- | --- | --- |
| 服务端已写入但客户端没收到响应，重试 | 不会重复 | 客户端 UUID 主键 + `23505` 视为成功；`_insertQueued` 先 `_rowLanded()` 查询（`plans_notes_repository.dart:392-401`） |
| 同一条连续重试 | 不会重复 | 队列以 `id` 为唯一键，`enqueue` 原地替换 |
| 两个同步触发同时发生 | 不会重复 | `_serialize()` 串行；实测 `two concurrent flushes cannot resurrect an already-sent row`：`inserts == 1` |
| 单测 | `a replay that gets 23505 removes the row exactly once` | **PASS** |

> **限制**：以上均为本地 `replay` 回调层面的验证。**未对真实 Supabase 端点验证 23505 语义**（禁止写生产库），标 **BLOCKED**（§7 R2）。

### 4.2 永久失败恢复 — PASS

| 验证点 | 结果 | 证据 |
| --- | --- | --- |
| 达到 `maxAttempts` 转入 `permanentFailure` | ✅ | `write_outbox.dart:614-622` |
| 原始文本保留 | ✅ | 条目仅在 `replay` 成功时 `removeWhere`；永久失败分支只 `copyWith` |
| 业务 ID 保留 | ✅ | `id` 字段不变 |
| 错误原因保留 | ✅ | `lastError` + `lastErrorMessage`（截断 200 字符，`_describe`） |
| 创建时间保留 | ✅ | `createdAt` 不变 |
| 用户可手动重试 | ✅ | `resetAttempts()` / `resetAllPermanentFailures()`；同步面板 `_retry()` 先 reset 再 flush（`sync_health_screen.dart:104-115`） |
| 重试成功后状态正确更新 | ✅ | 成功分支 `removeWhere` → 条目消失，`report.replayed=1` |
| 重试失败时仍保留 | ✅ | 再次进入 `permanentFailure`，payload 不动 |
| 单测 | `five failures move the row to permanentFailure and keep it`、`a permanently failed row can be retried manually and then sent`、`a permanent failure is skipped by automatic flush` | **PASS** |

### 4.3 队列容量与并发 — 容量 PASS，读取路径 FAIL

**边界实测（隔离探针，运行后已删除）**

```
flutter test artifacts/outbox_boundary_probe_test.dart
→ boundary 199/200/201: PASS
   - 第 199 条 → enqueued, count=199
   - 第 200 条 → enqueued, count=200
   - 第 201 条 → queueFull, count 仍 200
   - ids.first == 'p0'（最旧文本仍在）
   - entries.first.payload['title'] == 'text 0'（内容完整）
```

| 验证点 | 结果 |
| --- | --- |
| 199 / 200 / 201 边界 | ✅ 精确符合设计 |
| 满队列拒绝新写入 | ✅ 返回 `queueFull` |
| 旧数据不被自动淘汰 | ✅ `p0` 与 `text 0` 完好 |
| 并发创建/删除/同步无数据竞争 | ✅ `_serialize()` 单链；两个并发 flush 只有一次 insert |

**但读取路径存在数据丢失 —— 见 §5 DEF-1。**

### 4.4 存储异常不误报已保存 — PASS

| 场景 | 结果 | 证据 |
| --- | --- | --- |
| 写入抛出异常 | 返回 `storageFailed`，不返回 `enqueued` | `write_outbox.dart:467-476`；单测 `an unwritable store reports storageFailed, not enqueued` |
| UI 侧 | `storageFailed` → `PlansNotesWriteNotPersistedException` → `failed` → 沿用"保存失败"文案 | `plans_notes_repository.dart:427-436`；单测 `a not-persisted create still says it failed` |
| "已保存到本地"文案的出现前提 | 仅当 `enqueue` 返回 `enqueued`/`replaced`（即 `_writeUnlocked` 真的写成功） | `plans_notes_repository.dart:424-430` |

---

## 5. 独立验收新发现的缺陷（本轮新增）

### DEF-1｜读失败会导致整队被清空 — **严重，违反原则 1**

**代码**：`lib/data/write_outbox.dart:356-366`

```dart
Future<List<WriteOutboxEntry>> _readUnlocked() async {
  String? raw;
  try {
    raw = await _store.read();
  } catch (error) {
    debugPrint('[outbox] read failed: ${error.runtimeType}');
    return const <WriteOutboxEntry>[];   // ← 读失败伪装成"空队列"
  }
  ...
```

**为什么致命**：`_readUnlocked` 的返回值被 `enqueue` 当作"当前队列全貌"再整体覆盖写回。

```dart
// write_outbox.dart:449-478
Future<WriteOutboxEnqueueResult> enqueue(WriteOutboxEntry entry) {
  return _serialize(() async {
    final current = List<WriteOutboxEntry>.from(await _readUnlocked()); // 读失败 → []
    ...
    current.add(entry);
    final saved = await _writeUnlocked(current);   // 只写了新条目 → 旧条目全没了
```

**复现（隔离探针，非真实用户数据）**

```
DEFECT_A result=WriteOutboxEnqueueResult.enqueued
         before=[keep-1, keep-2]
         after=[new-1]
```

磁盘上原本有 2 条待同步文本（`keep-1`、`keep-2`），一次瞬时的读失败 + 一次新入队后，磁盘上只剩 `new-1`。**两条用户文本被永久删除，且函数返回 `enqueued`（成功）。**

**触发条件（现实中会发生）**：
- Android 低存储 / 存储 I/O 瞬时错误；
- `SharedPreferences.getInstance()` 首次初始化失败（插件未就绪）；
- 系统正在做数据迁移或备份。

**同样的模式存在于所有"读-改-写"操作**：`enqueue` / `deleteEntry` / `resetAttempts` / `resetAllPermanentFailures` / `clearForUser` / `flush`。任一读失败都会让后续写把磁盘内容替换成残缺集合。

**判定：FAIL。** 这是 P0-1 目标（"禁止静默删除用户尚未同步的数据"）的直接违反，且比原缺陷更隐蔽 —— 原缺陷至少需要 5 次失败，这条只需一次读错误。

### DEF-2｜登出会永久删除该账号的未同步文本，且无任何提示 — **严重，违反原则 1 与原则 7**

**代码**：`lib/app/app_controller.dart:2542-2557`

```dart
void _clearAuthenticatedState() {
  final cachedUserId = _selfProfileId;
  ...
  if (cachedUserId != null) {
    ...
    // Queued offline writes and composer drafts belong to one account:
    // never let the next sign-in replay or restore them.
    unawaited(WriteOutbox.shared.clearForUser(cachedUserId));   // ← 直接删
```

调用链：`signOut()` → `_syncSession(null)` → `_applySessionSnapshot(userId: null)` → `_clearAuthenticatedState()` → `clearForUser`。

**UI 侧**：`settings_more_screen.dart:300-310` 的确认对话框原文是"退出后会清理当前账号的本地登录状态、昵称和偏好" —— **没有任何一句提到待同步内容会被删除**。

**复现**

```
DEFECT_B after-signout-A=0 remaining=[b-only]
```

A 的 2 条未同步文本在登出后从磁盘上消失。

**为什么这是问题（而非"设计如此"）**：
- P0-2 原则 7 规定："用户明确删除数据时，才允许按业务规则删除对应队列记录。" 用户点"退出登录"的意图是**结束会话**，不是**丢弃没发出去的文字**。
- P0-2 原则 1 规定："禁止静默删除用户尚未同步的数据。" 这里既是静默（对话框没提），也是删除。
- 更糟：登出常发生在"网络不好、发不出去、想换个账号试试"的场景 —— 正是队列里最可能有内容的时刻。

**注**：原审计报告 §5.1 把 `clearForUser` 描述为"用于登出安全"，我当时判断为"设计决策"。**独立验收推翻了这个判断**：包隔离（不能让 B 重放 A 的行）与数据保留（不能删 A 的文本）并不冲突，正确做法是**保留并按 userId 隔离存储**，`flush` 已按 userId 过滤，根本不需要删除。

**判定：FAIL。**

### DEF-3（次要）｜flush 落盘失败被忽略

`write_outbox.dart:640-642`：`await _writeUnlocked(current)` 的返回值被丢弃。若磁盘满，出队结果不会持久化，进程重启后已成功发送的条目会"复活"并重复发送（服务端幂等键可兜底，但会产生多余请求与错误提示）。

**判定：LOW。** 建议但非阻塞。

---

## 6. 复现命令与原始结果汇总

| 命令 | 结果 |
| --- | --- |
| `flutter analyze`（6 个修复文件） | `No issues found!` |
| `flutter test test/write_outbox_test.dart test/write_outbox_reliability_test.dart` | `+38: All tests passed!` |
| `flutter test`（全量） | `969 passed / 13 skipped / 0 failed`（exit 0） |
| `adb shell ls .../shared_prefs/` | 显示 `FlutterSharedPreferences.xml` 存在；`files/datastore` 不存在 |
| `adb shell am force-stop` + 重启 + `cat` | Outbox 条目完整恢复（§2.4） |
| `flutter test artifacts/outbox_boundary_probe_test.dart` | 边界 199/200/201 `PASS` |
| `flutter test artifacts/outbox_defect_probe_test.dart` | `DEFECT_A after=[new-1]`（丢 2 条）、`DEFECT_B after-signout-A=0` |

探针文件已在完成后删除，`test/` 仅剩 `write_outbox_test.dart` 与 `write_outbox_reliability_test.dart`。

---

## 7. 尚存风险

| # | 风险 | 影响 | 状态 |
| --- | --- | --- | --- |
| R1 | 真实登录态下的启动 flush 未验证 | 已知条目在冷启动后是否自动重放，未实测 | **BLOCKED**（需真实测试账号 + Supabase 实例） |
| R2 | 真实 Supabase 的 23505 语义未验证 | 幂等在本地回调层成立，端到端未验证 | **BLOCKED**（禁止写生产库） |
| R3 | DEF-1 读失败清队 | 一次瞬时读错误即可永久删除全部待同步文本 | **FAIL，必须修** |
| R4 | DEF-2 登出删数据 | 用户在"发不出去→退出登录"时丢失全部待同步文本，对话框未提示 | **FAIL，必须修** |
| R5 | 存储后端是 legacy XML 而非 DataStore | `ALLOW_CLEAR_USER_DATA` 有效，系统"清除数据"会连带清空队列 | 平台限制，需文档说明 |
| R6 | 队列只覆盖 plans/notes create | 评论/QA/Bucket/信箱离线写仍直接失败 | 已知范围限制（非本批范围） |
| R7 | `flutter.` 前缀与 Dart key 的映射未在代码注释中说明 | 排障时直接找 `between_us.write_outbox.v1` 会找不到 | 文档问题 |
| R8 | 无 connectivity 监听 | 网络恢复后若用户不操作列表，队列不自动清空 | 已知范围限制 |

---

## 8. 结论与建议

### 8.1 已成立的部分

P0-1 修复的 5 条核心目标中，**4 条在代码、单测与真实设备三层证据下成立**：

1. ✅ 重试耗尽不再删除（→ `permanentFailure`，payload/ID/原因/时间全保留）
2. ✅ 队列满不淘汰旧数据（199/200/201 实测精确）
3. ✅ 五态反馈，且"已保存到本地"只在真正落盘后出现
4. ✅ 幂等（UUID + 23505）与并发串行化（实测仅 1 次 insert）
5. ✅ 真实磁盘持久化（`FlutterSharedPreferences.xml` + `commit()`），强杀进程后完整恢复

### 8.2 不能通过的部分

两条**新发现的静默删除路径**必须修复后才能关闭 P0-1：

- **DEF-1**：`_readUnlocked` 捕获异常后返回空列表，导致所有"读-改-写"操作把磁盘内容整体覆盖。这是对 P0-2 原则 1 的直接违反。
  - 修复方向（供参考，本轮不实施）：区分"确实空"与"读失败"，读失败时让 `enqueue` 返回 `storageFailed` 而不是覆盖写；或引入"读失败即中止本次写"的短路。
- **DEF-2**：`clearForUser` 在登出时永久删除未同步文本，且对话框未告知。
  - 修复方向：登出时保留队列（`flush` 已按 userId 过滤，无需删除以保隔离）；若确实要清，必须在对话框明确列出待同步条数并取得二次确认。

### 8.3 最终建议

> **P0-1 不通过完整验收，需在修复 DEF-1 / DEF-2 后重新验收。**
> 报告中的 969 通过是真实的，但测试集**从未覆盖"读失败"与"登出时队列非空"这两个分支**，因此通过率不能证明数据安全。

---

## 9. 验收范围声明

- 本轮**未修改任何代码**（`git diff` 与本轮开始时一致：7 个文件、+652/−139，全部是 P0-1 修复本身的改动）。
- 设备上的注入数据已还原为原始 815 字节偏好文件；注入文件与探针脚本已删除。
- 未执行 P0-2（加密备份导入与恢复），未提交 Git，未推送远端。
- 未生成 release APK；仅生成 debug APK 用于设备验证，位于 `build/app/outputs/flutter-apk/app-debug.apk`（`build/` 未纳入版本控制）。
