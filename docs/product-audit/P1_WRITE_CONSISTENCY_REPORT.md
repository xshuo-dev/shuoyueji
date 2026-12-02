# P1 写入一致性修复报告

> 项目：`F:\Between-Us`　分支 `ui23/premium-redesign`　起点 `873c691`
> 执行时间：2026-12-02
> 范围：评论幂等键 + 乐观锁冲突检测

---

## 一、结论先行：两项都不需要 Migration

开工前我按你的要求先核验了"是否需要 Migration 授权"，结果是**不需要**：

| 需求 | 原本的假设 | 实际情况 |
| --- | --- | --- |
| 评论幂等键 | 需要加 `client_request_id` 列 + 唯一索引 | ❌ 不需要。`entry_comments.id` 是 `uuid primary key`，只要**客户端传入 id** 就天然幂等（冲突返回 `23505`） |
| 乐观锁冲突检测 | 需要加 `version` 列 | ❌ 不需要。`plans` / `notes` 已有 `updated_at timestamptz` 列，且都有 `set_updated_at` 触发器（`shared_foundation_v1.sql`） |

因此本轮**零 Schema 变更、零 Migration、零生产数据库操作**，全部是客户端修复。

> 这个核验值得单独记一笔：前几轮报告把这两项标为"需 Migration"，是**基于文件名而非迁移全文**的推断。实际读表定义后，两者都只差客户端代码。

---

## 二、缺陷一：评论无幂等键

### 2.1 根因

`SupabasePlansNotesRepository.createComment` 的 payload 不含 `id`：

```dart
final payload = {
  'couple_space_id': spaceId,
  'entry_type': entryType,
  'entry_id': entryId,
  'author_profile_id': authorId,
  'body': body.trim(),
};
await _client.from('entry_comments').insert(payload);
```

表定义里 `id uuid primary key default gen_random_uuid()`，所以**每次插入都生成新主键**。后果：

- 双击发送 → 两条评论
- 请求超时后重试 → 两条评论（服务端其实已落库）
- 弱网下自动重试 → 两条评论

每日问答评论早已用内存 `_retryIds` 规避，但 plan/note 评论这条路径**从未有保护**。

### 2.2 修复

```dart
Future<void> createComment({... String? id}) async {
  final payload = {
    'id': ?id,              // 客户端 UUID
    'couple_space_id': spaceId,
    ...
  };
  try {
    await _client.from('entry_comments').insert(payload);
  } on PostgrestException catch (error) {
    // Already landed: a replay is a no-op, never a duplicate row.
    if (isDuplicateKeyError(error)) return;
    rethrow;
  }
}
```

UI 侧（`timeline_screen.dart:295`）每次提交生成一个 UUID：

```dart
id: const Uuid().v4(),
```

**注意**：这个 UUID 在**发起请求前**生成，因此「双击」只需同一份 id 就只落一行；超时重试若由上层重新调用会拿到新 id（幂等性只保证同一次提交的重放安全，不阻止用户真的想发两条）。这是正确的语义边界。

---

## 三、缺陷二：LWW 静默覆盖

### 3.1 根因

`_patch` 只按 `id` 过滤：

```dart
final rows = await _client.from(table).update(patch).eq('id', id).select('id');
ensureRowWritten(rows, table: table, id: id);
```

两个问题叠加：

1. **没有版本条件** → 后写无条件覆盖先写（LWW）。A 在编辑旧版本时，B 的修改被无声抹掉。
2. **"无行匹配"的语义被误读** → PostgREST 对"过滤后无行"返回 `200 + []`。原代码把它统一解释成"记录已被更新"，于是：
   - RLS 拒绝 → "已被更新"
   - 真的冲突 → 也"已被更新"

用户看到同一句话，但实际发生了两件完全不同的事。

### 3.2 修复

`_patch` 增加 `expectedUpdatedAt`，并把"无行匹配"拆成两种：

```dart
final rows = await _client
    .from(table)
    .update(patch)
    .eq('id', id)
    .eq('updated_at', expectedUpdatedAt.toUtc().toIso8601String())
    .select('id');

if (rows.isNotEmpty) return;          // 写成功

// 没匹配到：是"没了"还是"被改了"？重读一次来区分。
final existing = await _client.from(table).select('id').eq('id', id).limit(1);
if (existing.isEmpty) {
  throw PlansNotesWriteRejectedException(table, id);   // 行已不存在 / 无写权限
}
throw PlansNotesConflictException(table, id);          // 行在，但版本变了 → 冲突
```

新增 `PlansNotesConflictException`，与 `PlansNotesWriteRejectedException` **类型级区分**。

### 3.3 状态机扩展

`PlansNotesWriteOutcome` 从四态扩到五态：

| 状态 | 含义 | 文案（中文） |
| --- | --- | --- |
| `success` | 服务端确认 | — |
| `rejected` | 行不存在或无权限 | 这条记录已被更新，请刷新后重试 |
| **`conflicted`** | **对方刚改过，本次未写入** | **对方刚改过这条记录，你的修改没有覆盖它。下拉刷新后再改一次** |
| `queuedLocally` | 已存本地待同步 | 已保存到本地，联网后会自动同步 |
| `failed` | 什么都没存 | 调用方传入的 fallback |

`timeline_screen.dart` 的 `_outcomeOf` 相应映射 `PlansNotesConflictException → conflicted`。

### 3.4 调用点接入

| 位置 | 传入 |
| --- | --- |
| `_savePlan`（编辑分支） | `expectedUpdatedAt: plan.updatedAt` |
| `_setPlanStatus` | `expectedUpdatedAt: plan.updatedAt` |
| `_updateNoteBody` | `expectedUpdatedAt: note.updatedAt` |

这三处的 `plan` / `note` 都是用户打开编辑器时读到的记录，`updatedAt` 正是"我看到的版本"。伙伴在此期间改动 → `updated_at` 变化 → 条件不匹配 → 冲突。

---

## 四、修改文件

| 文件 | 改动 |
| --- | --- |
| `lib/features/timeline/plans_notes_repository.dart` | `PlansNotesConflictException`；五态枚举；`_patch` 乐观锁 + 重读判定；`createComment` 接收 `id` + `23505` 视为成功；接口与包装类签名同步 |
| `lib/features/timeline/timeline_screen.dart` | 评论传 `Uuid().v4()`；三处更新传 `expectedUpdatedAt`；`_outcomeOf` 映射冲突 |
| `test/avatar_initial_test.dart` 等 5 个 | fake 补可选参数（纯接口适配） |
| `test/p1_write_consistency_test.dart` | 新增 8 项 |

**未改动**：任何 `supabase/migrations/*.sql`、任何 RLS 策略、任何 Supabase API 契约。

---

## 五、新增测试

`test/p1_write_consistency_test.dart`（8 项）：

| 组 | 用例 |
| --- | --- |
| 评论幂等 | `23505` 被识别为"已落库"；`42501` 不被误判；不同 id 是不同评论 |
| 乐观锁 | 冲突异常与拒绝异常类型可区分；冲突有专属文案（含"对方"）；拒绝文案不含"对方"；五态文案互不相同 |
| 既有契约 | `ensureRowWritten` 空结果抛拒绝、有结果正常返回 |

**关键断言**：冲突文案必须包含「对方」且**不等于**普通失败文案 —— 这条直接锁住"不能把冲突伪装成普通失败"。

---

## 六、真实测试结果

```
flutter analyze
→ No issues found! (19.5s)

flutter test test/p1_write_consistency_test.dart
→ +8: All tests passed!

flutter test        # 全量
→ EXIT=0
   00:42 +1031 ~13: 13 skipped tests.
   00:42 +1031 ~13: All other tests passed!
```

| 指标 | 数值 |
| --- | --- |
| 通过 | **1031** |
| 跳过 | 13（仓库既有 skip） |
| 失败 | **0** |
| 相对 P0-5 基线（1023） | +8 |

---

## 七、剩余限制

| # | 限制 | 影响 | 说明 |
| --- | --- | --- | --- |
| R1 | **未连真实 Supabase 验证** | 乐观锁的 `updated_at` 条件过滤、23505 语义均为代码层正确 | **BLOCKED**：需本地 `supabase start` + 真实账号，属连库操作 |
| R2 | 评论幂等只在"同一次提交重放"范围内 | 用户真的连点两次且都生成了新 UUID，仍可能两条 | 符合产品语义（两次有意发送 = 两条评论） |
| R3 | `archivePlan` / `archiveNote` 未加乐观锁 | 删除不加版本条件，两端同时"改+删"可能删掉对方刚改的版本 | 软删语义下影响有限，可列为 P2 |
| R4 | 冲突后无"合并/对比"UI | 用户只能刷新后重做 | 当前只保证"不静默覆盖"，不保证"可合并" |
| R5 | 每日问答评论仍是内存级 `_retryIds` | 进程重启后失效 | 可后续改为持久化（复用 outbox 存储） |

---

## 八、下一步建议

1. **本地 Supabase 实例**（`supabase start && supabase db reset`）跑一次真实乐观锁与 23505 验证，解除 R1 —— 这需要你授权连本地实例（不碰生产）。
2. `archivePlan` / `archiveNote` 补 `expectedUpdatedAt`（R3）。
3. 每日问答评论的 `_retryIds` 持久化（R5）。

**本轮改动未提交、未推送，等待审查。**
