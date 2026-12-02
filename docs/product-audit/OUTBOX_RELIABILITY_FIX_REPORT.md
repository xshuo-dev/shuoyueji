# P0-1 Outbox 数据安全专项修复报告

> 项目：`F:\Between-Us`　版本 `0.8.0+8000`　基线 `16b632b`
> 执行时间：2026-12-02
> 本轮**只改本地代码与测试**：未修改任何 Migration、未连生产库、未改 Supabase API 契约、未触碰 UI 2.3.1 场景动画文件、未执行任何 git 写操作。

---

## 一、原始缺陷证据（修复前复核）

复核对象：`lib/data/write_outbox.dart`（修复前 329 行）。以下为**修复前真实代码位置**，非审计摘要转述。

### 1.1 缺陷 A —— 第 5 次失败后静默删除

修复前 `flush()` 第 302-311 行：

```dart
} catch (error) {
  final attempts = entry.attempts + 1;
  final index = current.indexWhere((existing) => existing.id == entry.id);
  if (index < 0) continue;
  if (attempts >= maxAttempts) {
    // Give up rather than retrying forever; the user still sees the
    // failure in the sync panel and can copy the content out by hand.
    current.removeAt(index);   // ← 静默删除用户文本
    dropped++;
  } else {
```

**证据结论**：`maxAttempts = 5`（`WriteOutbox` 构造函数默认值，第 167 行）。第 5 次失败触发 `current.removeAt(index)`，条目与其 `payload`（用户原文）一并从持久化中消失。注释本身承认"give up"，且唯一的补救方式是"让用户手动抄下来"，但 UI 从未提供这个入口。

### 1.2 缺陷 B —— 超 200 条静默淘汰最旧

修复前 `enqueue()` 第 225-233 行：

```dart
Future<void> enqueue(WriteOutboxEntry entry) async {
  final current = List<WriteOutboxEntry>.from(await entries());
  current.removeWhere((existing) => existing.id == entry.id);
  current.add(entry);
  while (current.length > maxEntries) {
    current.removeAt(0);      // ← 静默淘汰最旧的一条
  }
  await _save(current);
}
```

**证据结论**：`maxEntries = 200`（第 167 行）。第 201 条写入时，索引 0（最早入队、也是最可能包含最久未同步文本的那条）被直接丢弃，无日志、无计数、无用户提示。

### 1.3 缺陷 C —— UI 无法区分「本地已保存」与「彻底失败」

修复前 `plans_notes_repository.dart` 第 368-390 行 `_insertQueued`：

```dart
} catch (error) {
  if (!_isTransientFailure(error)) rethrow;
  if (await _rowLanded(table, id)) return;
  await _queueInsert(...);
  rethrow;                    // ← 入队成功后仍然抛异常
}
```

配合 `enum PlansNotesWriteOutcome { success, rejected, failed }`（三态），调用方 `timeline_screen.dart:2768` 的 `_outcomeOf()` 把所有非拒绝异常映射为 `failed`。

**证据结论**：
- 即使 `enqueue()` 成功把文本写进 SharedPreferences，UI 依然显示「创建失败，请重试」（`timeline_screen.dart:1620`）。
- 用户看到"失败"后会重试，而重试会以**同一 client UUID** 再次入队（`enqueue` 按 id 去重），文本不会丢，但用户永远不知道自己其实已经保存成功。
- 更糟：`enqueue()` 返回 `void`，即使队列已满或存储写入失败，`_insertQueued` 也无从得知，依旧 `rethrow`，UI 只会说"失败"——恰好蒙对了结果，但**没有任何机制保证**下一次还是对的。

### 1.4 缺陷 D —— 无并发保护

修复前全文**无任何互斥字段**。`flush()` 每次 `await entries()` 取快照，循环内 `await _save(current)` 整体覆盖。两个页面同时下拉刷新 → 两次 flush 交错 → 后 `_save` 覆盖前 `_save`，已成功出队的条目"复活"并重复发送。

### 1.5 缺陷 E —— 失败原因不可排障

修复前仅存 `lastError: error.runtimeType.toString()`（第 314 行），例如 `SocketException`，无法区分 DNS 失败 / 超时 / 证书错误 / RLS 拒绝。

### 1.6 缺陷 F —— 无退避

修复前失败后仅 `attempts+1`，无 `nextAttemptAt`。下一次 `fetchPlans` 立即重试，一个坏掉的空间会在每次下拉时全量冲击服务端。

---

## 二、修复文件与改动说明

| 文件 | 类型 | 改动 |
| --- | --- | --- |
| `lib/data/write_outbox.dart` | **重写** | 状态机、死信、容量拒绝、串行锁、退避、失败原因、入队结果枚举 |
| `lib/features/timeline/plans_notes_repository.dart` | 修改 | 四态写入结果 + 两个异常类型；`_insertQueued` 依据 enqueue 结果区分"已入队/未持久化"；flush 日志字段更新 |
| `lib/features/timeline/timeline_screen.dart` | 修改 | `_outcomeOf` 映射新异常；计划编辑器在 `queuedLocally` 时关窗并提示"已保存到本地"；随记提交在已入队时**保留图片路径**（此前会误删孤儿字节） |
| `lib/features/timeline/write_note_dialog.dart` | 修改 | 随记在 `queuedLocally` 时清草稿、关窗、提示已保存本地 |
| `lib/features/settings/sync_health.dart` | 修改 | 新增 `permanentFailures` / `syncingWrites` 两个计数与两行状态；headline 优先播报"重试已停止，内容仍在本机" |
| `lib/features/settings/sync_health_screen.dart` | 修改 | 从 outbox 读取永久失败数与正在同步数；手动重试**先 resetAllPermanentFailures**，使死信也可被用户救回 |
| `test/write_outbox_test.dart` | 修改 | 两条旧断言改为新语义（容量拒绝、永久失败保留） |
| `test/write_outbox_reliability_test.dart` | **新增** | 25 项专项测试 |

**未改动**：任何 `supabase/migrations/*.sql`、任何 `lib/shared/scenes/*`、`lib/shared/widgets/ambient_effect.dart`、`gradle.properties`、`CLAUDE.md`。

---

## 三、队列状态机

```mermaid
stateDiagram-v2
    [*] --> Pending: enqueue() 成功<br/>(enqueued / replaced)
    [*] --> Rejected: 队列已满<br/>(queueFull)
    [*] --> Rejected: 存储写入失败<br/>(storageFailed)

    Pending --> Syncing: flush() 取到该条
    Syncing --> [*]: replay 成功 或 23505<br/>（服务端已确认）
    Syncing --> Pending: 失败且 attempts < maxAttempts<br/>（写 nextAttemptAt 退避）
    Syncing --> PermanentFailure: 失败且 attempts >= maxAttempts<br/>（保留 payload + 原因）

    Pending --> Pending: 处于退避冷却期<br/>（自动 flush 跳过，不消耗尝试）
    PermanentFailure --> Pending: 用户手动重试<br/>resetAttempts() / resetAllPermanentFailures()
    PermanentFailure --> [*]: 用户显式删除<br/>deleteEntry()
    Pending --> [*]: 用户显式删除 / 登出 clearForUser()

    note right of Rejected
        文本从未进入队列，
        调用方必须告知"未保存"
    end note
    note right of PermanentFailure
        文本仍在 SharedPreferences，
        仅停止自动重试
    end note
```

### 3.1 五态与 UI 文案的对应

| 队列状态 | 用户可见状态 | 真实落点 | UI 文案（中文） |
| --- | --- | --- | --- |
| 服务端 201 / 23505 | **已保存到服务器** | Supabase 行 | 正常关窗，无提示 |
| `Pending`（含退避） | **已保存到本地，等待同步** | SharedPreferences | 「已保存到本地，联网后会自动同步」 |
| `Syncing`（`isSyncing(id)`） | **正在同步** | — | 同步健康面板 "正在同步" 计数 |
| `Pending` 且 `attempts >= 3` | **同步失败，需要重试** | SharedPreferences | 面板 "多次失败（会自动重试）" |
| `PermanentFailure` | **永久失败，需要用户处理** | SharedPreferences | 面板 "需要你处理" + headline「自动重试已停止，内容仍保存在本机」 |
| `queueFull` / `storageFailed` | **未保存** | 无处 | 沿用 zhFallback「创建失败，请重试」 |

> 关键约束：`queuedLocally` 文案**只在 `enqueue()` 返回 `enqueued`/`replaced` 时出现**，而该返回值在 `_writeUnlocked` 真正写入成功后才产生。存储失败时返回 `storageFailed`，UI 走 `failed` 分支。**没有任何路径会在未持久化时显示"已保存到本地"。**

---

## 四、容量控制策略

| 场景 | 修复前 | 修复后 |
| --- | --- | --- |
| 队列已达 `maxEntries`（200） | `removeAt(0)` 静默淘汰最旧 | 返回 `queueFull`，**不写入、不淘汰**，调用方提示用户 |
| 同 id 重复入队 | 先 remove 再 add | 原地替换（`replaced`），总数不变 |
| 存储写入失败 | 吞掉异常，调用方以为成功 | 返回 `storageFailed`，**不宣称已保存** |
| 超过上限后继续尝试 | 每次淘汰一条最旧 | 每次都拒绝，队列稳定在 200 条，旧文本全部保留 |

**为什么不做"淘汰最旧"之外的自动降级**：任何自动淘汰都等价于"未经用户同意删除别人的文本"。用户此时仍在编辑器里持有原文（`_saving = false`，对话框不关闭），可以自行复制。这是**安全的失败**，优于**静默的数据丢失**。

---

## 五、重试与幂等机制

### 5.1 幂等键

| 层 | 幂等依据 | 位置 |
| --- | --- | --- |
| 客户端 | `WriteOutboxEntry.id` = 业务行主键（UUID） | 入队时由 `createPlan(id:)` / `createNote(id:)` 传入 |
| 入队 | `enqueue` 按 `id` 原地替换，不会产生两条同 id 记录 | `write_outbox.dart` `enqueue()` |
| 重放 | payload 携带同一 `id`；服务端 `23505` 视为成功 | `_insertQueued` 的 replay 回调 |
| 重试 | 同一 `id` 重发 N 次只可能落一行 | 主键约束 |

### 5.2 退避

`_backoffFor(attempts)`：`baseBackoff(30s) × 2^(attempts-1)`，封顶 `maxBackoff(30min)`。

| attempts | 等待 |
| --- | --- |
| 1 | 30 s |
| 2 | 60 s |
| 3 | 120 s |
| 4 | 240 s |
| 5+ | 永久失败（不再自动重试） |

处于冷却期的条目在 `flush()` 中被计入 `skipped`，**不消耗尝试次数、不发请求**。这直接满足"不允许无限制重试造成请求风暴"。

### 5.3 串行化

所有操作（`entries` / `enqueue` / `deleteEntry` / `flush` / `reset*` / `clear*`）都经 `_serialize()` 走单条 `_tail` Future 链：

```dart
Future<T> _serialize<T>(Future<T> Function() action) {
  final result = _tail.then((_) => action());
  _tail = result.then<void>((_) {}, onError: (Object _) {});
  return result;
}
```

测试 `two concurrent flushes cannot resurrect an already-sent row` 证明：两个并发 `flush` 只有第一个看到该行，`inserts == 1`。

### 5.4 逐条持久化

`flush()` 循环内每次尝试后立即 `await _writeUnlocked(current)`，因此 App 在 flush 中途被杀，attempts / 失败原因 / 已成功出队的结果都不会丢。

---

## 六、新增测试与真实测试结果

### 6.1 新增文件

`test/write_outbox_reliability_test.dart` —— 25 项，覆盖 P0-4 全部十条要求：

| P0-4 要求 | 对应测试 |
| --- | --- |
| 第 1 次请求失败 | `the first failed attempt keeps the row with a reason and a cooldown` |
| 连续 5 次请求失败 | `five failures move the row to permanentFailure and keep it` |
| 超过队列容量 | `a full queue refuses the new write instead of evicting old text` |
| App 强制退出后恢复 | `a queued write survives a process restart (fresh instance)` |
| 网络恢复后重新同步 | `network recovery replays only ready entries and keeps the rest` |
| 同一记录重复提交 | `a replay that gets 23505 removes the row exactly once` + `re-enqueuing the same id replaces, and keeps one row` |
| 两条记录并发更新 | `two concurrent flushes cannot resurrect an already-sent row` + `concurrent enqueues of different ids all survive` |
| 永久失败记录手动重试 | `a permanently failed row can be retried manually and then sent` |
| 用户主动删除记录 | `deleteEntry removes exactly one row` |
| 本地队列数据完整性 | `attempts, reason and created time round-trip through json`、`a malformed entry is skipped`、`a corrupted blob is reset`、`a legacy blob without a status loads as pending` |

另加：退避曲线、作用域隔离、`storageFailed`、写入结果文案契约、同步健康新行共 6 项。

### 6.2 真实执行结果

```
flutter analyze（6 个改动文件）
→ No issues found! (32.1s)

flutter test test/write_outbox_reliability_test.dart test/write_outbox_test.dart
→ +38: All tests passed!

flutter test test/sync_health_test.dart test/plans_notes_write_test.dart \
             test/plans_notes_local_first_test.dart test/plans_notes_idempotency_test.dart \
             test/timeline_screen_test.dart test/write_outbox_test.dart \
             test/write_outbox_reliability_test.dart
→ +87: All tests passed!

flutter test            # 全量，exit code 0
→ 00:47 +969 ~13: All other tests passed!
   969 passed / 13 skipped / 0 failed
```

> 全量 969 项通过、0 失败。13 项跳过为仓库既有的 `skip` 标记（设备/真机类），与本轮改动无关。UI 2.3.1 的 `ambient_goldens_test` 与场景动画测试均包含在此次全量运行中且未受影响。

### 6.3 修复前后行为对照（同一测试的两种结果）

| 测试 | 修复前 | 修复后 |
| --- | --- | --- |
| 第 5 次失败 | `expect(entries, isEmpty)` ← 文本消失 | `expect(entries, hasLength(1))`，`status == permanentFailure` |
| 第 201 条 | `expect(ids, ['b','c'])` ← 'a' 被淘汰 | `expect(result, queueFull)`，`ids == ['a','b']` |
| 入队成功后的 UI | 抛原生异常 → `failed` → "创建失败" | 抛 `WriteQueuedException` → `queuedLocally` → "已保存到本地" |

---

## 七、数据丢失风险评估（修复后）

| 路径 | 是否可能丢失用户文本 | 说明 |
| --- | --- | --- |
| 重试达上限 | ❌ 不会 | 转为 `permanentFailure`，payload 保留 |
| 队列满 | ❌ 不会 | 拒绝新写入；旧文本不受影响；调用方提示未保存 |
| 存储写入失败 | ⚠️ 仅当前这条 | 返回 `storageFailed`，UI 明确告知未保存；用户仍在编辑器中持有原文 |
| 并发 flush | ❌ 不会 | 串行锁；测试覆盖 |
| App 强杀 | ❌ 不会 | 每次尝试后即时持久化；`entries()` 冷启动重解析 |
| 登出 | ✅ 会（按设计） | `clearForUser` 属业务规则，非缺陷；`_clearAuthenticatedState` 中显式调用 |
| 用户删除 | ✅ 会（按设计） | 仅 `deleteEntry` / `remove` 一条显式路径 |
| SharedPreferences 被系统清理 | ⚠️ 可能 | Android 低存储下系统可能清 app data，超出应用可控范围（见 §8） |
| 数据格式升级损坏 | ❌ 不会 | 旧 blob 无 `status` 时按 `pending` 载入，测试覆盖 |
| 评论 / QA / Bucket / 信箱离线写 | ⚠️ **仍会** | **本轮不在范围内**（Outbox 只服务 plans/notes create）。见 §8 R2 |

**残余风险等级：从「用户文本可能被静默删除」降为「用户文本不会被静默删除，但覆盖范围仍有限」。**

---

## 八、剩余限制（明确不解决的部分）

1. **覆盖面仍窄**：Outbox 只覆盖 `plans` / `notes` 的 create。`entry_comments`、每日问答、`couple_bucket_items`、`couple_time_letters`、`couple_moods` 离线写仍直接失败。这是原设计的边界，本轮未扩张（扩张会成倍放大旧缺陷，必须先修机制再扩面）。
2. **编辑 / 删除不入队**：`updatePlan` / `archivePlan` 等仍无离线队列，需要冲突检测配合，属下一阶段。
3. **无本地关系库**：仍依赖 SharedPreferences 单 key JSON。200 条文本量级没问题，但若扩到评论/QA，需换 sqflite/drift。
4. **无 connectivity 监听驱动**：flush 仍挂在 `fetchPlans/fetchNotes` 开头与同步面板手动重试。网络恢复后若用户不操作列表，队列不自动清空。
5. **SharedPreferences 系统级清理**：Android 低存储时系统可能清除 app data，应用无法防护。这是平台限制，不是缺陷。
6. **死信导出未做**：`permanentFailure` 目前只在面板显示数量与原因，尚无一键导出为 txt 的按钮（需要新 UI，超出本轮"不改未验收 UI"的边界）。
7. **未做真机验证**：所有结论来自单测与静态分析。真机 `SharedPreferences` 在低存储下的行为、真实断网重连链路仍为 **NOT VERIFIED**。

---

## 九、变更清单（供验收 diff）

```
lib/data/write_outbox.dart                             | 重写（329 → 约 590 行）
lib/features/timeline/plans_notes_repository.dart      | +88 -18
lib/features/timeline/timeline_screen.dart             | +30 -8
lib/features/timeline/write_note_dialog.dart           | +17 -0
lib/features/settings/sync_health.dart                 | +24 -4
lib/features/settings/sync_health_screen.dart          | +19 -2
test/write_outbox_test.dart                            | +30 -11
test/write_outbox_reliability_test.dart                | 新增（25 项）
```

**未提交，等待独立验收。**
