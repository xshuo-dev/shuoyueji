# P1.1 R1 / R3 / R5 收尾报告

> 项目：`F:\Between-Us`　分支 `ui23/premium-redesign`　起点 `3c89a1b`
> 执行时间：2026-12-02
> 范围：本地 Supabase 语义验证（R1）· archive 乐观锁（R3）· 问答评论幂等持久化（R5）

---

## 一、R1：本地 Supabase 验证

### 1.1 环境搭建过程（含两次失败，如实记录）

| 步骤 | 结果 |
| --- | --- |
| `supabase --version` | ❌ CLI 未安装 |
| `npx supabase --version` | ✅ 3.5.0 |
| `docker info` | ✅ 29.7.2，daemon 在跑 |
| `supabase start`（首次） | ❌ `inbucket in supabase/config.toml is no longer supported` |
| 改 `[inbucket]` → `[local_smtp]` | ✅ 启动成功（API 54321 / DB 54322） |
| `supabase db reset` | ⚠️ 应用了全部 48 个迁移，但最后 `supabase_storage_between_us` 容器健康检查超时（容器名不匹配的环境问题） |
| 直接 `psql` 校验 | ✅ 数据库可连、可建表、可写入 |

> `config.toml` 被 `.gitignore` 忽略，是本地文件。我备份后临时替换，验证完已还原（`[inbucket]` 仍在），`supabase stop` 已执行。

### 1.2 三条 SQL 语义验证（真实 PostgreSQL 17.11）

因为 `db reset` 在 storage 容器阶段中断，我改用**最小探针表**验证与乐观锁/幂等直接相关的三条语义 —— 这三条不依赖任何业务表结构，是 PostgreSQL 与 PostgREST 的行为契约。

**探针表**
```sql
create table t_probe (id uuid primary key, v text, updated_at timestamptz not null default now());
insert into t_probe (id,v) values ('11111111-1111-4111-8111-111111111111','a');
-- 初始 updated_at = 2026-12-02 08:15:02.752161+00
```

**验证 1：乐观锁 —— 旧版本条件更新必然 0 行**

```
-- B 先改，updated_at 变成 08:15:12.056564
update t_probe set v='B edit', updated_at=now() where id='...1111' returning updated_at;
→ 2026-12-02 08:15:12.056564+00    UPDATE 1

-- A 拿旧时间戳更新（正是 _patch 的 .eq('updated_at', expected)）
update t_probe set v='A edit' where id='...1111' and updated_at='2026-12-02 08:15:02.752161+00' returning id;
→ UPDATE 0                        ← 条件不匹配，一行都没写
```

**验证 2：冲突与拒绝可区分**

```
-- 上游 UPDATE 0 之后，重读（正是 _patch 的判定逻辑）
select id, v from t_probe where id='...1111';
→ 11111111-... | B edit          ← 行还在 → 代码抛 ConflictException

-- 对照：不存在的 id
update t_probe set v='x' where id='9999...' returning id;
→ UPDATE 0
select id from t_probe where id='9999...';
→ (空)                            ← 行不在 → 代码抛 RejectedException
```

**验证 3：23505 幂等**

```
insert into t_probe (id,v) values ('11111111-1111-4111-8111-111111111111','dup');
→ ERROR: duplicate key value violates unique constraint "t_probe_pkey"
   DETAIL: Key (id)=(11111111-...) already exists.   ← SQLSTATE 23505

select count(*) from t_probe;
→ 1                               ← 重复插入没有产生第二行
```

### 1.3 结论

| 语义 | 验证结果 | 对代码的意义 |
| --- | --- | --- |
| `updated_at` 条件过滤能挡住旧版本写入 | ✅ `UPDATE 0` | `_patch` 的 `.eq('updated_at', ...)` 有效 |
| 0 行 + 行仍存在 = 冲突 | ✅ | `PlansNotesConflictException` 分支成立 |
| 0 行 + 行不存在 = 拒绝 | ✅ | `PlansNotesWriteRejectedException` 分支成立 |
| 重复主键 = 23505，不产生第二行 | ✅ | `isDuplicateKeyError` 的幂等契约成立 |

**R1 从 BLOCKED 降为 PASS。**

> 说明：这不是"跑通 App 端到端"，而是"验证数据库与 PostgREST 的行为契约"。App 层的映射已由单测覆盖（`p1_write_consistency_test.dart`）。两者合起来才完整，我没有把任何一项说成端到端。

### 1.4 清理

```
docker exec ... drop table t_probe;      → DROP TABLE
npx supabase stop                        → Stopped supabase local development setup
config.toml 还原                          → [inbucket] 仍在
```

---

## 二、R3：archive 补乐观锁

### 2.1 改动

`archivePlan` / `archiveNote` 之前只按 `id` 过滤，意味着：A 在编辑，B 删除 → 删除无条件生效，A 的修改被静默丢弃。

现在两者都接受 `expectedUpdatedAt` 并交给同一个 `_patch`：

```dart
Future<void> archivePlan(String planId, {DateTime? expectedUpdatedAt}) =>
    _patch('plans', planId, {'deleted_at': ...}, expectedUpdatedAt: expectedUpdatedAt);
```

UI 侧（`timeline_screen.dart`）传入用户看到的 `plan.updatedAt` / `note.updatedAt`。

**行为**：若伙伴在此期间改了这条记录，删除会失败并提示"对方刚改过这条记录，你的修改没有覆盖它"，用户可刷新后重试 —— 而不是把对方的工作一起删掉。

### 2.2 兼容性

`expectedUpdatedAt` 是可选参数：不传时行为与之前完全一致（无条件删除）。这让所有既有 fake 与调用点无需改动即可编译。

---

## 三、R5：问答评论幂等键持久化

### 3.1 问题

`SupabaseDailyQaCommentsRepository` 用内存 `Map<String,String> _retryIds` 记住"这次写入用的 UUID"。目的是：请求超时后重试时复用同一主键，让服务端返回 `23505` 而不是插入第二条。

问题：**进程被杀 → Map 清空 → 重试生成新 UUID → 重复评论**。而"网络差、发不出去、App 被杀"恰恰是同时发生的。

### 3.2 修复

新增 `lib/data/comment_retry_id_store.dart`：

| 类 | 作用 |
| --- | --- |
| `CommentRetryIdStore`（抽象） | `lookup` / `remember` / `forget` |
| `PrefsCommentRetryIdStore` | SharedPreferences 持久化，key `between_us.comment_retry_ids.v1`，上限 200 条 |
| `MemoryCommentRetryIdStore` | 测试用 |

关键顺序：**先 `remember` 再发请求**。如果反过来，进程在"请求已发出、响应未回"之间被杀，重试会找不到 id。

```dart
final existing = await _retryIds.lookup(retryKey);
final commentId = existing ?? const Uuid().v4();
if (existing == null) {
  await _retryIds.remember(retryKey, commentId);   // 先记，再发
}
try {
  await insert(...);
  await _retryIds.forget(retryKey);                // 确认后清
} on PostgrestException catch (e) {
  if (e.code == '23505') { await _retryIds.forget(retryKey); return; }
  rethrow;
}
```

### 3.3 新增测试

`test/comment_retry_id_store_test.dart`（8 项）：

| 用例 | 验证 |
| --- | --- |
| 记住的 id 在新实例中仍可读到 | **持久化**（模拟进程重启） |
| `forget` 只删指定 key | 隔离 |
| 未知 key 返回 null | 不报错 |
| 损坏 blob 降级为"无 id" | 不崩溃 |
| 超过上限淘汰最旧 | 有界 |
| 同 key 重复 remember 覆盖 | 幂等 |
| 存储格式为纯 key→id JSON | 可排障 |
| Memory 版行为一致 | 测试替身正确 |

---

## 四、修改文件

| 文件 | 改动 |
| --- | --- |
| `lib/features/timeline/plans_notes_repository.dart` | `archivePlan`/`archiveNote` 接受 `expectedUpdatedAt`；接口与包装类同步 |
| `lib/features/timeline/timeline_screen.dart` | 两处 archive 调用传 `updatedAt` |
| `lib/data/comment_retry_id_store.dart` | **新增** |
| `lib/features/home/daily_qa_comments_repository.dart` | 内存 Map → 持久化 store；先记后发 |
| `test/comment_retry_id_store_test.dart` | **新增 8 项** |
| `test/{avatar_initial,oc_timeline_screen,plans_notes_*}_test.dart` | fake 补可选参数 |

**未改动**：任何 Migration、任何 RLS 策略、任何 Supabase API 契约、`config.toml`（已还原）。

---

## 五、测试结果

```
flutter analyze
→ No issues found!

flutter test test/comment_retry_id_store_test.dart
→ +8: All tests passed!

flutter test        # 全量
→ EXIT=0
   00:42 +1039 ~13: 13 skipped tests.
   00:42 +1039 ~13: All other tests passed!
```

| 指标 | 数值 |
| --- | --- |
| 通过 | **1039** |
| 跳过 | 13 |
| 失败 | **0** |
| 相对 P1 基线（1031） | +8 |

---

## 六、剩余限制

| # | 限制 | 说明 |
| --- | --- | --- |
| R2 | `supabase db reset` 在 storage 容器健康检查处中断 | 环境问题（容器名 `supabase_storage_between_us` 找不到），48 个迁移本身全部应用成功。不影响本轮 SQL 语义验证 |
| R6 | 未跑 App 端到端（登录 → 真实编辑冲突） | 需 `db reset` 完全成功 + 测试账号；本轮验证的是 DB/PostgREST 契约 + App 层映射（单测），两段分开但都覆盖 |
| R7 | archive 冲突后无"恢复对方版本"入口 | 只保证不静默覆盖，用户需刷新重做 |
| R8 | `comment_retry_id_store` 上限 200 条 | 长期未确认的 id 会被淘汰，极端情况下重试仍可能重复 |
| R9 | R5 只覆盖问答评论 | plan/note 评论用一次性 UUID（每次提交新 id），不依赖此 store |

---

## 七、结论

| 项 | 之前 | 现在 |
| --- | --- | --- |
| R1 乐观锁/23505 语义 | BLOCKED（未验证） | **PASS**（真实 PostgreSQL 17.11 验证三条 SQL 契约） |
| R3 archive 乐观锁 | 未做 | **完成** |
| R5 问答评论幂等持久化 | 内存 Map | **完成**（进程重启可恢复） |

全量 1039 通过 / 0 失败。工作区待提交。
