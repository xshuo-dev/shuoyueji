# 双人协作专项审计（A / B 视角）

> 只读审计。**未执行任何生产写入**。所有"实际行为"结论全部来自：① SQL Migration 中的 RLS 策略文本；② Dart 客户端调用链；③ 仓库内既有单测/Widget 测试。
> 凡需要真实双账号 + 两台设备才能确认的，一律标记 **BLOCKED** 或 **NOT VERIFIED**，不臆测。

---

## 1. 权限模型（审计的判定基础）

所有共享表统一依赖一个 `security definer` 函数：

```sql
public.is_active_couple_member(p_couple_space_id uuid, p_profile_id uuid default auth.uid())
→ exists (
    select 1 from couple_memberships m
    join couple_spaces s on s.id = m.couple_space_id
    where m.couple_space_id = p_couple_space_id
      and m.profile_id = p_profile_id
      and m.status = 'active'
      and m.left_at is null
      and s.status = 'active'
      and s.closed_at is null
  )
```

来源：`supabase/migrations/20260603120000_restrict_shared_reads_to_active_couple.sql` 及 `20260603100000_restrict_shared_writes_to_active_couple.sql`。

**这一定义同时满足"加入才可读写"和"退出立即失权"两个语义** —— 因为 `m.left_at is null` 与 `s.status='active'` 同时参与判定。这是本项目权限设计最扎实的一处。

### 1.1 三张核心表的策略差异（重要）

| 表 | SELECT | INSERT | UPDATE | DELETE |
| --- | --- | --- | --- | --- |
| `calendar_events` | active member | active member | active member | 无 DELETE 策略（软删） |
| `plans` | active member | active member | **任意 active member**（无 author 限制） | 无 DELETE 策略 |
| `notes` | active member | **必须 author = auth.uid()** | **必须 author = auth.uid()** | 无 DELETE 策略 |

来源：`20260603100000:72-101`、`20260603120000:5-36`。

> **结论**：plans 是"共同编辑"，notes 是"作者专属编辑"。这个差异与产品语义一致（计划是共同推进的，随记是私人心绪），是**正确的设计**而非漏洞。

---

## 2. 七项协作场景逐条判定

### 2.1 A 创建，B 能否读取

| 层面 | 判定 | 证据 |
| --- | --- | --- |
| DB | ✅ 可以 | `plans_select_active_couple` / `notes_select_active_couple` / `calendar_events_select_active_couple` 均只要求 `is_active_couple_member` |
| 客户端 | ✅ 可以 | `fetchPlans/fetchNotes` 按 `couple_space_id` 过滤，`app_shell` 通过 `AppController.currentSpaceId` 传入 |
| 实时 | ✅ 可以 | `app_controller.dart:2050-2140` 订阅 `channel('public:space:$spaceId')`，覆盖 `couple_spaces`、`couple_memberships`、`couple_space_exit_requests`、`calendar_events`、`plans`、`notes`、`anniversaries`、`notifications`；另有 `memories` 用 `watchMemoryTables` 单独开 channel |
| 测试 | ✅ 有 | `plans_notes_write_test.dart`、`timeline_screen_test.dart` |
| **真机双账号** | **BLOCKED** | 环境不具备 |

> 需要注意：Realtime 订阅只在 `currentSpaceId` 已知时建立（`_realtimeSubscribedSpaceId` 去重，`:2035`）。冷启动且离线时不会订阅；恢复后依赖 `_restoreCachedCover` / 前台唤醒重新触发。

### 2.2 B 修改，A 是否更新

| 层面 | 判定 | 证据 |
| --- | --- | --- |
| plan | ✅ 设计上可以 | UPDATE 策略无 author 限制 |
| note | ❌ **B 无法改 A 的 note** | `notes_update_active_couple_author` 要求 `author_profile_id = auth.uid()` |
| A 端感知 | ⚠️ 靠 Realtime | `watchPlans` / `watchNotes` 是 `client.from(table).stream(...)`，需要表在 `supabase_realtime` publication 中 |
| publication 覆盖 | ⚠️ **部分** | 仓库内显式 `alter publication supabase_realtime add table` 的只有 `plans`、`notes`（`20260604120000_enable_realtime_plans_notes.sql`）、`calendar_events`（`20260610190000`）、`entry_comments`（`20261025120000:105`）、relationship 相关表。**`anniversaries`、`couple_bucket_items`、`couple_time_letters`、`notifications`、`couple_covers`、`couple_cover_photos` 未见显式 publication 迁移** |
| **真机双端刷新** | **BLOCKED** | — |

> 🔴 **这是本轮新发现的一条实质风险**：客户端代码里对 `anniversaries`、`notifications`、`memories` 表都调用了 `.stream()` 或 `watchMemoryTables`，但仓库中找不到这些表被加入 Realtime publication 的迁移。若远端未手工添加，这些 stream 会**静默不触发**（Supabase 对未发布的表不推送），表现为"对方改了，我这边不刷新，直到手动下拉"。**必须核验远端 publication 清单**（本轮禁止连库，故标 NOT VERIFIED）。

### 2.3 同时修改同一条记录

| 层 | 判定 |
| --- | --- |
| 冲突检测 | ❌ **无**。无 `updated_at` 条件更新、无版本号、无 ETag。 |
| 实际行为 | last-write-wins：后写覆盖先写，先写方无任何提示。 |
| 客户端防线 | 只有 `ensureRowWritten`（检测 RLS 拒绝 → `rows.isEmpty`），**不是冲突检测**（`plans_notes_repository.dart:51-57`）。 |
| 文案 | `PlansNotesWriteRejectedException` 的文案"这条记录已被更新，请刷新后重试"（`:29-33`）只在 RLS 拒绝时出现，**用户易误解为冲突提示**。 |
| **真机并发验证** | **BLOCKED** |

### 2.4 A 删除后 B 的状态

| 层 | 判定 | 证据 |
| --- | --- | --- |
| 删除方式 | 软删 `deleted_at`，无物理 DELETE 策略 | `20260603100000` 未创建 DELETE policy |
| B 的 SELECT | ❌ **读不到**（`deleted_at is null` 条件） | `plans_select_active_couple` |
| B 的 Realtime 能否收到删除 | ⚠️ **矛盾点** | 注释 `plans_notes_repository.dart:67-69` 说"SELECT 策略向双方展示 tombstone 以便 Realtime 投递删除"，但实际 `plans_select_active_couple` 带 `deleted_at is null`。两者**互相冲突**。且另有迁移 `20261023120000_show_plans_notes_tombstones.sql` 试图放宽 —— 需确认最终生效版本 |
| B 端 UI | ✅ B 下一次 fetch 后记录消失 | `parsePlans` 二次过滤 `deletedAt == null`（`:70-77`，兜底） |
| 内容销毁 | ✅ 有 | `20261023120100_destroy_deleted_entry_content.sql` + RPC `destroy_deleted_entry_content`（把正文清成 `[redacted]`） |
| **真机验证** | **BLOCKED** |

> 这里存在一条**需要人工确认的 Migration 相互覆盖**：`20260603120000`（`deleted_at is null`）→ `20261023120000`（show tombstones）。语义上后者应覆盖前者，但前者在更晚的 `20261023120100` 里又被引用。建议做一次 `supabase migration list` + 直接读远端 `pg_policies` 核对。本轮禁止连库，标 **NOT VERIFIED**。

### 2.5 B 退出空间后的权限

| 层 | 判定 | 证据 |
| --- | --- | --- |
| 退出流程 | 双向确认：`request_couple_space_exit` → 对方 `approve_couple_space_exit` | `settings_screen.dart:1801, 1858`；表 `couple_space_exit_requests`；Realtime 监听该表（`app_controller.dart:2088`） |
| 退出生效后 | `m.left_at` 被写，`is_active_couple_member` 立即返回 false | RLS 判定式 |
| 数据读取 | ❌ 立即失权（所有共享表） | 同上 |
| 本地缓存 | ✅ 有清理 | `app_controller._clearAuthenticatedState` → `_snapshotCache.clearUser` / `WriteOutbox.clearForUser` / `HomeSnapshotCache.clearUser`；`MediaCache.setScope` → `purgePrefix('$previous/')` + `clearDecodedCache()` |
| Media 缓存 | ✅ scope 隔离 + 主动清 | `media_cache.dart:433-442`；注释明确"a revoked member could still find their old bytes on disk" |
| 单人态回退 | ✅ `hasActiveCoupleSpace = memberCount >= 2 && currentSpaceId != null` | `app_controller.dart:677`；单测 `invite_flow_test.dart`、`exit_space_test.dart`（`hasActiveCoupleSpace` 3 项） |
| 测试 | ✅ 12 项 `exit_space_test` 通过 | 本轮实跑 |
| **DB 层真实失权** | **BLOCKED** | 需要两个真实账号走完退出审批 |

### 2.6 A 切换空间后旧数据是否隔离

| 层 | 判定 | 证据 |
| --- | --- | --- |
| 客户端是否支持多空间 | ⚠️ **不支持切换，只支持"退出后重建"** | `_currentSpaceId` 单值（`app_controller.dart:115`）；`memberCount >= 2` 才成立；无 spaces 列表 / 无 switcher UI |
| 快照隔离 | ✅ key 含 `userId + spaceId` | `local_snapshot_cache.dart:76-82` |
| 媒体隔离 | ✅ key 前有 `scope` | `media_cache.dart:66-67` |
| Realtime 隔离 | ✅ channel 名为 `public:space:$spaceId` | `app_controller.dart:2050` |
| **"切到另一个空间"场景** | **不存在**（产品未做多空间） | — |

> 结论：**"空间切换"这一场景在代码里没有对应实现，因为它不打算支持**。所谓隔离机制是为"退出→新建"与"换账号"准备的，并且**做对了**。审计要求中的"A 切换空间后旧数据是否隔离"应重新表述为"A 退出后新建空间/换账号后旧数据是否隔离" → 答：✅ 设计上隔离，**真机 BLOCKED**。

### 2.7 网络中断与恢复后的数据一致性

| 场景 | 判定 | 证据 |
| --- | --- | --- |
| 离线读 | ✅ 首页可读缓存 | `CachingPlansNotesRepository` + `readCachedPlans` |
| 离线写 plans/notes create | ⚠️ 入队但 UI 报失败 | 见 `LOCAL_FIRST_ARCHITECTURE_AUDIT.md` §2.2 |
| 离线写其他 | ❌ 直接失败 | 同上 §2.3 |
| 恢复后自动重放 | ⚠️ 需用户触发 | `_flushQueuedWrites` 挂在 fetch 开头；无 connectivity 监听 |
| Realtime 断线重连补发 | **NOT VERIFIED** | 依赖 supabase_flutter 内部行为，未验证 |
| 封面 | ✅ 独立队列，字节持久化 | `CoverUploadQueue` 7 项单测通过 |

---

## 3. 双人协作的通过 / 风险矩阵

| 场景 | DB 层 | 客户端层 | 测试 | 真机 | 总判定 |
| --- | --- | --- | --- | --- | --- |
| B 读 A 创建的 plan/note/event | ✅ | ✅ | ✅ | BLOCKED | ✅ 设计通过 |
| B 改 A 的 plan | ✅ | ✅ | ✅ | BLOCKED | ✅ |
| B 改 A 的 note | ✅ 拒绝 | ✅ 按策略 | ✅ | BLOCKED | ✅ 正确拒绝 |
| 同时改同一条 | ❌ 无冲突检测 | ❌ | ❌ | BLOCKED | ⚠️ LWW |
| A 软删 → B 消失 | ✅（有迁移覆盖疑点） | ✅ | ✅ | BLOCKED | ⚠️ 待核 |
| B 退出 → 立即失权 | ✅ | ✅ 含缓存清理 | ✅ 12 项 | BLOCKED | ✅ 设计通过 |
| 换账号/退出后新建 → 隔离 | ✅ | ✅ 三层隔离 | ✅ | BLOCKED | ✅ |
| 弱网恢复一致性 | ⚠️ | ⚠️ 半自动 | 🟡 | BLOCKED | ⚠️ |
| 对方改动实时推送（anniversaries/notifications/memories） | ⚠️ **publication 未见迁移** | ✅ 代码已订阅 | ❌ | BLOCKED | 🔴 高风险待核 |

---

## 4. 必须由人工/环境完成的三项核验

1. **Realtime publication 清单**：连远端执行
   ```sql
   select schemaname, tablename from pg_publication_tables
   where pubname = 'supabase_realtime' order by tablename;
   ```
   逐一比对：`plans, notes, calendar_events, entry_comments, anniversaries, notifications, couple_bucket_items, couple_time_letters, couple_covers, couple_cover_photos, couple_memberships, couple_spaces, couple_space_exit_requests`。
2. **tombstone 的最终策略**：读取远端 `pg_policies` 中 `plans` / `notes` 的实际 SELECT 定义，确认 `deleted_at is null` 是否还在。
3. **双账号端到端**：A 建 → B 改 → 同时改 → A 删 → B 退出，逐步核对 Realtime 延迟与本地缓存清理。

三项均为 **BLOCKED（环境不具备）**，本轮不做任何生产写入。

---

## 5. 结论

- **双人协作的"权限正确性"是本项目最扎实的部分**：单一 `is_active_couple_member` 收口、软删、作者专属 vs 共同编辑的区分、三层本地缓存隔离（快照/媒体/解码图）、退出时的显式清理，全部到位且有测试。
- **最薄弱的环节是"并发一致性"**：无冲突检测、无版本控制、Realtime 覆盖表不完整。**这不是 bug，是尚未设计**。
- 需要强调的是：**没有任何一项被标记为"通过"的真机双账号验证**。所有 ✅ 都是"代码与 SQL 层设计通过"，不是"实际跑通"。
