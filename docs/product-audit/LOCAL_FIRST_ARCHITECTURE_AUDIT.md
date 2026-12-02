# 本地优先架构专项审计

> 只读审计。基线 `16b632b`。所有结论均标注源码位置；无测试证据者标记 **NOT VERIFIED**。

---

## 1. 事实前提：这个项目"本地优先"到什么程度？

**结论：不是本地优先（local-first），是"在线优先 + 失败补偿（fail-then-queue）"。**

证据链：

1. `pubspec.yaml` 与全仓检索均**无** sqflite / drift / isar / hive / objectbox —— **没有本地关系库**。
2. 所有写路径第一步都是网络：`plans_notes_repository.dart:368-390`
   ```dart
   Future<void> _insertQueued({...}) async {
     try {
       await _client.from(table).insert(payload);   // ← 先打网络
     } on PostgrestException catch (error) {
       if (isDuplicateKeyError(error)) return;
       rethrow;                                     // ← 拒绝：直接抛给 UI
     } catch (error) {
       if (!_isTransientFailure(error)) rethrow;
       if (await _rowLanded(table, id)) return;     // ← 再查一次
       await _queueInsert(...);                     // ← 才入队
       rethrow;                                     // ← 仍然抛给 UI
     }
   }
   ```
3. 因此离线时用户体验是**"发布失败"**，不是**"已保存，联网后同步"**。UI 无法区分二者（没有 `pending` 状态的本地记录列表）。

> 这与"本地优先"的标准定义（写入本地持久层 → 立即一致性读 → 后台收敛）**存在结构性差距**。当前实现更接近 "offline-tolerant write queue"。

---

## 2. 目标链路 vs 实际链路

### 2.1 需求描述的链路

```
用户操作 → 本地写入 → Outbox 入队 → 网络请求 → Supabase 写入
        → 服务端确认 → 本地状态更新 → Realtime 同步
```

### 2.2 实际链路（plans / notes 的 create）

```mermaid
flowchart TD
    A["用户点「发布」"] --> B["Repository.createPlan / createNote"]
    B --> C["Supabase INSERT（客户端 UUID 主键）"]
    C -->|成功| D["返回 void，UI 依赖 Realtime/重新拉取刷新"]
    C -->|23505 唯一冲突| E["视为成功"]
    C -->|其他 PostgrestException| F["rethrow → UI 报「已被更新，请刷新」"]
    C -->|传输异常| G["_rowLanded 查一次"]
    G -->|行已存在| E
    G -->|查不到 / 仍离线| H["WriteOutbox.enqueue"]
    H --> I["rethrow → UI 报「发布失败」"]
    I --> J["用户下次进入/下拉列表"]
    J --> K["_flushQueuedWrites → 逐条 replay"]
    K -->|成功或 23505| L["出队"]
    K -->|失败| M["attempts+1"]
    M -->|>=5| N["出队并丢弃（静默）"]
    D --> O["Realtime: watchPlans / watchNotes 广播"]
```

**关键差异**：链路里**没有"本地写入"环节**。`LocalSnapshotCache` 只在网络成功后的首页快照里出现，且是 `unawaited`（写失败也不影响流程）。真正"用户数据先落到哪"的答案是：**先落网络，再落 SharedPreferences（仅在成功时）**。

### 2.3 其他写路径（不经 Outbox）

| 操作 | 离线时的结果 | 代码 |
| --- | --- | --- |
| 编辑 plan / note | 立即失败（`_patch` 无重试） | `:458-469` |
| 归档（软删）plan / note | 立即失败 | `:351-358` |
| 发表评论（plan/note） | 立即失败，且无幂等键 | `:535-558` |
| 每日问答回答 | 立即失败 | `light_interactions` `submitAnswer` |
| Bucket List 增删改 | 立即失败 | `memories_repository` |
| 时光信箱写信 | 立即失败（RPC） | `create_time_letter` |
| 封面换图 | **有队列**（`CoverUploadQueue`，字节也持久化） | `cover_album_controller` |
| 心情 / 想念 | 立即失败 | `set_couple_mood` / `send_couple_miss` |

> 所以本地容错只覆盖 **3 类**：plans/notes 的 create、封面上传、编辑草稿。

---

## 3. 专项检查逐项判定

| 检查项 | 判定 | 证据 / 说明 |
| --- | --- | --- |
| **是否存在重复写入** | ⚠️ 部分存在 | plans/notes create 有客户端 UUID + `23505`=成功，**不会重复**。但 `createComment`（plan/note 路径）无 id → 重复提交产生重复行（`:544-557`）。每日问答评论用**内存** `_retryIds`，进程重启后失效 → 仍可能重复（`daily_qa_comments_repository.dart:74`）。 |
| **是否存在数据丢失** | ❌ **存在** | ① Outbox 第 5 次失败直接 `removeAt` 丢弃（`write_outbox.dart:306-311`），只在 `debugPrint` 留痕；② Outbox 容量 200，超出从头部 `removeAt(0)` 静默丢弃（`:229-231`）；③ 离线时评论/QA/Bucket/信箱写操作直接丢失（无队列）。 |
| **是否存在重复重试** | ⚠️ 可能 | `flush()` **无互斥锁**，没有 `_flushing` 标志（全文无此字段）。两个页面同时下拉刷新会并发执行两次 `flush`，各自基于快照 `current` 计算并 `_save`，后者覆盖前者 → 已成功出队的条目可能"复活"。**代码层可证，运行时未复现（NOT VERIFIED）**。 |
| **是否有幂等键** | ✅ 部分 | plans / notes / 每日问答评论：有（客户端 UUID）。plan/note 评论：**无**。编辑/删除：**天然幂等**（PATCH 同值无害）。 |
| **是否有冲突检测** | ❌ **无** | 全仓检索无 `updated_at` 条件更新、无 `If-Match`、无版本号比较。多人同时改同一条 → 后写覆盖先写（last-write-wins）。仅有 `PlansNotesWriteRejectedException` 用于检测 **RLS 拒绝**（`rows.isEmpty`），不是冲突检测（`:37-57`）。 |
| **是否有永久失败状态** | ⚠️ 有但会消失 | "永久失败"的表达是 `attempts >= 3` 在同步面板显示为 failed（`sync_health_screen.dart:87`），但到 `>= 5` 条目就被删除 → **用户从"失败"看到"正常"，数据已没了**。没有死信队列。 |
| **App 被强制关闭后能否恢复** | ✅ 部分 | Outbox 用 SharedPreferences 持久化，`entries()` 每次重解析（`:183-209`）；坏 JSON 自愈清空。封面队列有独立文件存储（`FileCoverUploadQueueStore`）。**判定：队列能恢复，但队列里原本就只覆盖 3 类操作。** |
| **多设备并发修改如何处理** | ❌ **NOT VERIFIED 且设计缺失** | 无版本向量、无 LWW 时间戳字段参与判定、无 CRDT。理论行为是"后到达的 UPDATE 覆盖"，但**未在两端真机验证**（环境不具备）。Realtime 只负责把最终状态推给另一端，不参与冲突裁定。 |
| **网络恢复后是否自动重放** | ⚠️ 半自动 | 只在"用户重新进入列表 / 下拉刷新 / 点同步面板重试"时触发（`_flushQueuedWrites` 位于 `fetchPlans/fetchNotes` 开头）。**没有 connectivity 监听驱动的自动 flush**（全仓无 connectivity_plus 依赖）。用户不碰列表，队列就一直躺着。 |

---

## 4. 完整链路图（含真实分支与缺口）

```mermaid
sequenceDiagram
    autonumber
    participant U as 用户
    participant S as Screen
    participant R as CachingPlansNotesRepository
    participant N as SupabasePlansNotesRepository
    participant DB as Supabase Postgres
    participant O as WriteOutbox(SharedPrefs)
    participant C as LocalSnapshotCache(SharedPrefs)
    participant RT as Realtime Channel

    U->>S: 点「发布」
    S->>R: createPlan(id=UUID, ...)
    R->>N: 透传
    N->>DB: INSERT plans (id 已带)
    alt 成功
        DB-->>N: 201
        N-->>S: void
        S->>S: 依赖 watchPlans 或再次 fetch
    else 23505
        DB-->>N: 23505
        N-->>S: 视为成功
    else 传输异常
        N->>DB: SELECT id WHERE id=?
        alt 行已落库
            N-->>S: 视为成功
        else 查不到
            N->>O: enqueue(payload, attempts=0)
            N-->>S: throw（UI 显示失败）
        end
    end

    Note over U,C: —— 下次进入列表 ——
    U->>S: 进入/下拉
    S->>C: readCachedPlans(offset=0) 先画缓存
    S->>R: fetchPlans(offset=0)
    R->>N: fetchPlans
    N->>O: _flushQueuedWrites(spaceId)
    loop 每条 pending
        O->>DB: INSERT payload
        alt 成功 / 23505
            O->>O: 出队
        else 失败
            O->>O: attempts+1；>=5 则丢弃
        end
    end
    N->>DB: SELECT plans ORDER BY created_at
    DB-->>N: rows
    N-->>R: page
    R->>C: unawaited(write({rows, hasMore}))
    R-->>S: page
    RT-->>S: watchPlans 广播（另一端改动）
```

---

## 5. 结构性风险清单（按严重度）

| # | 风险 | 触发条件 | 后果 | 代码 |
| --- | --- | --- | --- | --- |
| L1 | **Outbox 静默丢弃** | 连续 5 次重试失败，或队列超 200 条 | 用户文本永久消失，UI 无提示 | `write_outbox.dart:229-231, 306-311` |
| L2 | **无冲突检测（LWW）** | 两端同时编辑同一条 plan/note | 一方改动被无声覆盖 | 全仓无版本字段比较 |
| L3 | **flush 并发覆盖** | 同时两次下拉刷新 | 已成功条目复活/重复发送 | 无互斥字段 |
| L4 | **离线覆盖面极小** | 离线写评论 / QA / Bucket / 信箱 / 心情 | 直接失败，什么都没留 | 见 §2.3 |
| L5 | **"失败"措辞误导** | 离线点发布 | 提示"已被更新，请刷新"，与真实原因（离线）不符 | `plans_notes_repository.dart:29-33` |
| L6 | **无连通性驱动重放** | 网络恢复但用户不操作 | 队列长期滞留 | 无 connectivity 监听 |
| L7 | **评论无幂等键** | 超时重试 / 双击发表 | 重复评论 | `:544-557` |
| L8 | **无死信 / 可观测** | Outbox 丢弃 | 无人知道丢了什么 | 仅 `debugPrint` |

---

## 6. 结论

1. **"本地优先"目前是营销级说法，不是架构事实。** 真要本地优先，缺的不是 outbox，而是**本地持久化层 + pending 态渲染 + 冲突策略**三件套。
2. 现有 outbox 的实现质量**在它自己声明的范围内是合格的**（幂等键正确、23505 处理正确、崩溃可恢复、单测 12 项全绿），问题在于**范围声明被产品叙事放大了**。
3. 最小可信改进路径（不建议现在动手，属下一阶段）：
   - 把 outbox 的"丢弃"改成"死信 + 用户可见导出"（消除 L1）；
   - 给 `_flushQueuedWrites` 加互斥（消除 L3，半天工作量）；
   - 给 plan/note 评论补客户端 UUID（消除 L7，与既有模式一致）；
   - 编辑冲突加 `updated_at` 条件更新（消除 L2，需 Migration）。

---

## 7. 明确标为 NOT VERIFIED 的项

- 多设备真实并发编辑的最终状态（需要两台设备 + 两个账号）
- flush 并发覆盖是否在实际时序中发生（需注入延迟复现）
- SharedPreferences 在 Android 低存储下的写入失败率（影响 outbox/快照可靠性）
- Supabase Realtime 在弱网下的重连后补发是否完整（客户端依赖库行为，未验证）
