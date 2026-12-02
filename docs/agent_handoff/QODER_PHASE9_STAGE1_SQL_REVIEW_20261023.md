# 烁悦纪 Phase 9 · 第一阶段结论：云端迁移 SQL 安全审查与备份状态

生成时间：2026-10-23（本机 Windows，Qoder agent）
云端项目：`jkkwbguoslsndjepcrlw`（between-us，Tokyo，PostgreSQL 17.11）
CLI：`npx.cmd --yes supabase@2.121.0`
**本阶段全部操作为只读**：没有执行任何 `db push`、`db reset`、`migration repair`、UPDATE、DELETE、DROP 或 Storage 删除。所有写入仅发生在本机磁盘上的取证文件里。

取证目录（仓库外，不会进 Git）：`F:\between-us-backups\20261023_cloud_pre_migration\`

---

## 1. CLI 登录状态与项目关联核验

| 检查 | 命令 | 实测结果 |
|---|---|---|
| 登录身份 | `supabase whoami` | USER ID `93f07fe3-80cb-40ed-b3ec-c80b15b50594`，USERNAME `xushuo1229`，EMAIL `2486651964@qq.com` |
| 项目关联 | `db push --linked --dry-run` | `Connecting to remote database...` 成功，`Would push these migrations:` 正好列出待审的 3 个文件 |
| 远程 SQL 通道 | `db query --linked -f <file>` | 连续 9 次查询全部返回，`Initialising login role...` 正常 |
| 迁移台账 | `supabase_migrations.schema_migrations` | 30 个版本，最新 `20260612120000`，三个待推版本 `pending_three_present = 0` |

**Windows 调用坑（已确认，会反复遇到）**：`db query --linked "<SQL 位置参数>"` 在本机必定失败，报乱码 `'C:\Program' 不是内部或外部命令`，且 `--debug` 无输出——这是 CLI 对含空格路径的引号处理缺陷，不是权限或网络问题。`-f <Windows 绝对路径文件>` 与 stdin 两种形式均正常。另：一个 `-f` 文件只能放**一条语句**，多条会撞 `cannot insert multiple commands into a prepared statement`。

---

## 2. 三个迁移逐文件审查

### 2.1 `20261021100000_note_images.sql` —— 重复执行，但语义上是空操作

云端物理状态逐项比对（全部来自 `pg_catalog` / `information_schema` 直查，见 `pre_migration_constraints.json`、`pre_migration_storage.txt`）：

| 文件里的语句 | 云端现状 | 重复执行后果 |
|---|---|---|
| `add column if not exists image_paths text[] not null default '{}'` | 已存在：`type=ARRAY, nullable=NO, default='{}'::text[]` | 仅 NOTICE，无变化 |
| `drop constraint if exists notes_body_check` + 重建 `char_length(btrim(body)) <= 4000` | 现定义 `CHECK ((char_length(btrim(body)) <= 4000))` **与目标逐字一致** | 删后重建，语义不变 |
| `drop constraint if exists notes_content_check` + 重建 `body 非空 OR 有图` | 现定义 `CHECK ((char_length(btrim(body)) > 0) OR (cardinality(image_paths) > 0))` **一致** | 同上 |
| `insert into storage.buckets ... on conflict do update` | bucket 已在：`public=false, limit=10485760, mime=image/jpeg,image/png,image/webp` | 写成同样的值，无变化 |
| 4 条 `note_images_*` 策略 drop + create | 4 条都在，定义与文件一致 | 等价重建 |

约束校验前置检查（决定 `add constraint` 会不会当场失败）：

```
notes_body_gt_4000        = 0
notes_empty_body_no_image = 0
plans_title_blank_or_long = 0
```

**结论：这个迁移的唯一实际作用是补齐迁移台账，不改动任何一行数据。** 唯一可观测代价是 `alter table ... add constraint` 需要 `notes` 上的 ACCESS EXCLUSIVE 锁并做一次全表校验——该表只有 4 行，毫秒级。

### 2.2 `20261023120000_show_plans_notes_tombstones.sql` —— 只放宽 SELECT 可见性

语句构成：2 × `DROP POLICY IF EXISTS` + 2 × `CREATE POLICY`（for select）。**没有任何 INSERT/UPDATE/DELETE 策略、GRANT、函数或数据语句。**

云端改前策略原文（`pre_migration_policies.txt`）：

```
plans_select_active_couple  USING ((deleted_at IS NULL) AND is_active_couple_member(couple_space_id))
notes_select_active_couple  USING ((deleted_at IS NULL) AND is_active_couple_member(couple_space_id))
```

改后只去掉 `deleted_at IS NULL`。写入策略完全不动，实测原文：

```
plans_update_active_couple        USING (is_active_profile AND deleted_at IS NULL AND created_by = auth.uid() AND is_active_couple_member)
                                  WITH CHECK (is_active_profile AND created_by = auth.uid() AND is_active_couple_member)
notes_update_active_couple_author  USING/WITH CHECK 同构，author_profile_id = auth.uid()
（plans / notes 上均不存在任何 DELETE 策略）
```

为什么必须这么改（根因，不是猜测）：仓库自己 2026-06-06 的迁移 `supabase/migrations/20260606133009_fix_calendar_events_soft_delete_rls.sql:3-6` 已把机制写成注释——

> `UPDATE with RLS also checks that the updated row remains visible through a SELECT policy. Soft deletion sets deleted_at, so the prior SELECT policy ('deleted_at is null') made owner soft delete fail even when the UPDATE policy itself matched.`

即：PostgreSQL 会把 SELECT 策略的 USING 当作 UPDATE 新行的 WITH CHECK。所以给 `deleted_at` 打戳必定 `42501`，整条语句回滚。本机 Docker 栈 + 双模拟器已双向实测：改前点删除报 42501，改后删除成功且对方实时收到。

副作用边界：墓碑行重新对「同一空间的活跃伴侣」可读。所有读路径都带 `deleted_at` 过滤，其中客户端 `parsePlans` / `parseNotes` 的 `deletedAt == null`（提交 `bb9c73d`）是最后一道防线。

⚠️ **该文件没有 `begin;` / `commit;`**（同类迁移 `20260606133009` 是显式写了的）。如果 `DROP POLICY` 成功而 `CREATE POLICY` 因任何原因没跑完，`plans` 或 `notes` 会**一条 SELECT 策略都不剩**，`relrowsecurity=true` 且无策略 = 所有已登录用户读这两表返回空，App 计划笔记页直接空白。见 §7 缓解方案。

### 2.3 `20261023120100_destroy_deleted_entry_content.sql` —— 唯一含不可逆动作的文件

语句构成：

| 语句 | 性质 |
|---|---|
| `create or replace function public.destroy_deleted_entry_content()` | 新增函数，INVOKER（非 SECURITY DEFINER），只在触发器上下文可用 |
| 2 × `DROP TRIGGER IF EXISTS` + 2 × `CREATE TRIGGER ... BEFORE UPDATE FOR EACH ROW` | 新增行级触发器 |
| **`update public.plans set title='[redacted]', body=null where deleted_at is not null ...`** | **不可逆覆写生产行** |
| **`update public.notes set body='[redacted]', image_paths='{}' where deleted_at is not null ...`** | **不可逆覆写生产行，并清空图片引用** |

实测命中范围（只读取，`snapshot_plans.jsonl` / `snapshot_notes.jsonl`）：**2 条 plans + 3 条 notes = 5 行**，全部 `deleted_at = 2026-10-21 05:32:27`。逐行内容（十六进制无损取证，控制台直读会把非 ASCII 变成 `?`，所以走了 hex 往返）：

| 表 | id 前缀 | 将被覆写掉的内容 | 图片引用 | 作者 |
|---|---|---|---|---|
| plans | `09d23ea0` | `PAIR-E-WROTE` / `visible to F?` | — | 徐烁 |
| plans | `cae989c1` | `PAIR-F-WROTE` / `pushed to E live` | — | 占子悦 |
| notes | `f338ceb6` | `E photo note 2 pics` | 2 个路径 | 徐烁 |
| notes | `d5bca955` | `SECOND image note` | 2 个路径 | 徐烁 |
| notes | `d0ecb277` | （空正文，只有图） | 1 个路径 | 徐烁 |

**判断：这 5 行全部是 2026-10-21 跨账号冒烟测试留下的数据，不是你和饺子公主的真实文字。** 但它们位于真实情侣空间（`space_name` 为 NULL 那个空间），作者是两个真实账号，所以仍按「生产数据」对待并做了还原取证。SMOKE SPACE 的 4 条计划都是活行，不在命中范围内。

Storage 侧影响实测为零。专用差集查询 `WOULD_ORPHAN`（被墓碑引用、不被任何活行引用、且文件仍在桶里）**返回 0 行**：

- 桶 `note-images` 里只有 1 个对象：`.../98873341-.../8b6f2938-.../0.jpg`，`exists_in_notes=true`，被那条**活**随记引用；
- 墓碑引用的 5 个 `.png` 路径在桶里**早已被删除**。

所以「清空 `image_paths` 会孤儿化文件」这条本仓库注释里写的告警，在本次云端数据上不会发生。

触发器冲突审查：`protect_immutable_fields`（定义已取回，`pre_migration_functions.json`）在 `plans` 分支只校验 `id / couple_space_id / created_by / created_at`，`notes` 分支只校验 `id / couple_space_id / author_profile_id / created_at`。**不涉及 title / body / image_paths / deleted_at，与新触发器无冲突。** 两个 BEFORE UPDATE 触发器同阶时按名字母序执行，`destroy_deleted_entry_content` 先于 `plans_protect_immutable_fields`（后者带表名前缀），顺序也不构成问题。

装好之后的长期行为：每一次删除都在打 `deleted_at` 的同一条语句里把正文换成 `[redacted]`，因此伴侣收到的 Realtime UPDATE 事件已不含原文（这正是设计目的）；`[redacted]` 不会在任何 UI 出现，因为读路径一律过滤墓碑。

---

## 3. 迁移顺序与依赖

- `db push --linked --dry-run` 实测输出（`db_push_dry_run.txt`）：

  ```
  Would push these migrations:
   • 20261021100000_note_images.sql
   • 20261023120000_show_plans_notes_tombstones.sql
   • 20261023120100_destroy_deleted_entry_content.sql
  ```

  顺序即版本号升序，与依赖方向一致。
- 依赖核对：三个文件都只依赖 `public.is_active_couple_member(uuid)`（云端存在，advisors 输出可见其签名）和平台内置的 `storage.foldername`。`20261023120100` 的回填 UPDATE 不依赖 `20261023120000`，反向则不成立——顺序不可颠倒。
- 台账 vs 文件分叉核对：远端 30 个版本**全部**能在本地 `supabase/migrations/` 找到对应文件；本地比远端多出的恰好是这 3 个。
  `comm -13` 方向（远端有、本地无）= 空 ⇒ **无分叉，不需要 `--include-all`，更不需要 `migration repair`。**

一个必须提前说清的执行约束：`db push` 一次推全部 pending，CLI 没有「只推其中一个文件」的参数。三条要么一起推，要么都不推（失败时 CLI 会中止后续文件，且不记录失败版本）。

---

## 4. RLS、Storage、权限与函数定义审查

| 项 | 实测 |
|---|---|
| `plans` / `notes` 的 RLS | `relrowsecurity=true`，`relforcerowsecurity=false`（表 owner 绕过），`relreplident='d'` |
| 表级 GRANTS | `postgres` / `anon` / `authenticated` / `service_role` 四个角色在两张表上都持有 **INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER** 全套 |
| `note-images` bucket | `public=false`，上限 10 MB，只允许 jpeg/png/webp |
| `note-images` 策略 | 读=同空间活跃成员；写/改=必须是「自己文件夹」`(foldername(name))[2] = auth.uid()` 且同空间活跃；删=自己的文件夹 |
| SECURITY DEFINER 面 | advisors 报 4 个可被 `anon` 执行、20 个可被 `authenticated` 执行（既有状态） |
| 新函数权限面 | `destroy_deleted_entry_content()` 是 INVOKER、不返回数据、脱离触发器上下文直接调用会因 `tg_table_name` 报错；不新增提权路径，但会新加一条 `function_search_path_mutable` WARN |

🔴 **本次审查中挖出的既有隐患（不是这三个迁移引入的，本次也不动它）**：`anon` 和 `authenticated` 都持有 `plans`/`notes` 的表级 **TRUNCATE**。PostgreSQL 里 **TRUNCATE 不受 RLS 约束**。PostgREST 不暴露 TRUNCATE，所以从 App 侧打不到；但只要发生「数据库直连凭证泄漏」这类事件，TRUNCATE 能一步清空两张表且绕过所有行级策略。建议单独立一条收紧迁移（`revoke truncate, delete on public.plans, public.notes from anon, authenticated;` 并复核 DELETE 是否真需要给 anon），**本次 push 不包含它**。

---

## 5. 云端备份能力核验结果

| 检查 | 命令 | 实测 |
|---|---|---|
| 托管物理备份 | `supabase backups list --experimental --project-ref jkkwbguoslsndjepcrlw` | 表头存在，**数据行为 0 条**；`WALG=true`、**`PITR=false`**、`EARLIEST TIMESTAMP=0`、`LATEST TIMESTAMP=0` |
| PITR 时间点恢复 | `backups restore` 前置条件 | PITR 未开启 ⇒ **没有任何可回滚时间戳** |
| 预览分支（可当克隆恢复点） | `supabase branches list --project-ref ...` | 0 条分支 |

**结论：这个免费项目上不存在任何 Supabase 托管的可回滚恢复点。`20261023120100` 覆写掉的正文，平台侧找不回来。**

因此我自建了恢复点，全部在仓库外目录 `F:\between-us-backups\20261023_cloud_pre_migration\`：

| 文件 | 大小 | 内容 | 用途 |
|---|---|---|---|
| `schema_pre_migration.sql` | 99,706 B | 云端全库结构快照，27 条 `CREATE POLICY`、含 `CREATE OR REPLACE TRIGGER` 与函数定义。SHA-256 `379f62641af8ed4ea3cb14bd0dfef7588444b6987d9132a398cef5c8af6e3424` | 结构与策略还原基准 |
| `snapshot_plans.jsonl` | 2,915 B | `public.plans` 全部 8 行（含真实正文），hex 无损往返解码 | 行级还原基准 |
| `snapshot_notes.jsonl` | 2,394 B | `public.notes` 全部 4 行（含正文与 image_paths） | 行级还原基准 |
| `rollback_content_20261023120100.sql` | 2,820 B | 只针对那 5 行的**可直接执行**还原脚本，值用 `convert_from(decode(<hex>,'hex'),'UTF8')` 保证字节一致。SHA-256 `9557e767ca96edb5761edcd82662e864b697964543a3092dd18dfda857a4ed4c` | 撤销唯一不可逆步骤 |
| `pre_migration_policies.txt` / `_triggers.txt` / `_storage.txt` / `_functions.json` / `_grants_ledger.json` / `_constraints.json` | 共 ~13 KB | 改前策略、触发器、bucket+对象、函数源码、GRANTS 与台账、约束原文 | 逐条对照 |
| `pre_migration_security_advisors.txt` | 30,801 B | 改前安全 advisor 基线（30 条，全为既有项） | 改后对比 |
| `db_push_dry_run.txt` | 316 B | CLI 自己确认的待推清单 | 顺序凭据 |

**必须说清的边界（这不是全量备份）**：`supabase db dump` 默认只导结构；我的行快照只覆盖本次迁移真正触碰的 `plans` / `notes` 两张表。**`auth` schema（含 `auth.users`、凭证、邮件 OTP 挑战）、其他所有业务表、`storage.objects` 元数据行、以及桶里的实际文件对象都不在恢复范围内。** 要做全量需要数据库密码与 PITR，二者当前都不可用。另：`db dump --dry-run` 会把 CLI 临时 `cli_login_postgres` 角色的口令打到控制台，我没有把它落盘，也刻意不再使用该参数（正式 dump 走 `--file`，文件里无凭证，已扫描确认）。

---

## 6. 对现有账号、情侣空间、随记和计划数据的影响

云端现状盘点：2 个情侣空间 / 4 个 profile / 4 个 auth 用户 / `plans` 8 行（6 活 + 2 墓碑）/ `notes` 4 行（1 活 + 3 墓碑）/ 1 个桶内对象。

| 数据 | 是否被这三个迁移修改 |
|---|---|
| **真实活内容**：6 条计划 + 1 条带图随记 | **不改一个字节**。两条回填 UPDATE 都带 `where deleted_at is not null`；触发器只在 `old.deleted_at is null AND new.deleted_at is not null` 那一瞬间生效 |
| 5 行测试墓碑（2 计划 + 3 随记） | 会被覆写为 `[redacted]` / `image_paths='{}'`，已有还原脚本 |
| auth 账号、配对关系、邀请码 | 不在文件里，零影响 |
| 日历事件、纪念日、周期记录、profile | 不在文件里，零影响 |
| Storage 文件 | 零影响（见 §2.3 的 `WOULD_ORPHAN = 0`） |
| `OFFLINE-TEST-QD04` | 三个文件都不涉及它；按要求继续保留，不清理 |

---

## 7. 是否满足部署条件 + 失败处理方案

### 服务兼容性影响（部署前后的行为差异）

1. **部署前**：云端删除操作 100% 静默失败（42501 回滚，PostgREST 对 RLS 过滤后匹配 0 行的 UPDATE 仍返回 HTTP 200 + `[]`），App 上表现为「点了删除、界面短暂变化、刷新后仍在」。
2. **部署后**：删除成功，且对方设备实时收到 UPDATE 事件；事件里的正文已是 `[redacted]`。
3. **唯一的部署顺序硬约束**：放宽 SELECT 后，客户端的 `deletedAt == null` 过滤成为「墓碑不外泄到界面」的最后防线。**必须使用包含提交 `bb9c73d` 的 APK**；若某台手机还装着更老的包，它会把墓碑行拉下来。当前 `dist\` 里两个 APK 都已含该过滤，此约束只在「有人拿旧包重连云端」时才成立。
4. 事件体积、字段集合、REST 返回结构均不变；`[redacted]` 没有任何 UI 渲染路径。

### 失败处理方案

| 失败场景 | 处置 | 我不做的事 |
|---|---|---|
| push 中途失败，`plans`/`notes` 只剩 DROP 没有 CREATE（表无 SELECT 策略，两页读空） | 立刻用 `pre_migration_policies.txt` 里的原文写一条 revert 迁移，把改前两条策略按原名重建，再 push | 不会靠 `db reset`、`migration repair` 或改数据绕过 |
| `add constraint` 因某行违反而失败 | 已实测违反行数 0，概率极低；真发生则**不**修改数据，改为记录失败行 id 并向你报告 | 不会为了让约束通过而改动任何行 |
| 三个成功但之后发现行为不对 | 提交 `20261023120200_revert...` 逆迁移：把两条 SELECT 策略改回带 `deleted_at IS NULL` 的原定义 + `drop trigger`/`drop function`；若已产生新的 `[redacted]` 行，用 `rollback_content_20261023120100.sql` 还原那 5 行 | 不会直接改云端而不留迁移文件 |
| 云端删了但台账没记上（漂移） | 用 `comm` 对照 `remote_ledger_versions.txt` 与 `local_migration_versions.txt` 定位差异并报告 | **不会执行 `migration repair`**（明确禁止项，需另行授权） |

### 部署条件判定

- 迁移顺序与依赖：✅ 满足（CLI dry-run 与依赖方向一致，无台账分叉）
- RLS / 写入权限：✅ 满足（只读可见性放宽，不触碰任何写策略、GRANT 不变）
- Storage：✅ 满足（bucket 与 4 条策略已等价存在，`WOULD_ORPHAN = 0`）
- 约束可满足性：✅ 满足（违反行数 0）
- 客户端兼容：✅ 满足（`dist\` 两个 APK 均含 `deletedAt` 过滤）
- 备份/恢复：⚠️ **有条件满足**——平台侧无任何恢复点；自建恢复点精确覆盖唯一不可逆的那 5 行，但**不是全量备份**
- 建议先做的一个加固：⚠️ `20261023120000` 与 `20261023120100` 缺 `begin;/commit;`，见下方第 2 项待批

---

# 第二阶段：待你批准的变更清单

以下每一项都要你明确点头我才动手；在你回复之前，我不会执行任何一次 `db push`，也不会改动任何数据、策略、模板或函数。

**① 执行云端迁移（核心，不可分拆为单文件）**
- 动作：`npx.cmd --yes supabase@2.121.0 db push --linked`
- 一次应用全部 3 个 pending 迁移：`20261021100000`（空操作，补台账）→ `20261023120000`（plans/notes 的 SELECT 策略去掉 `deleted_at IS NULL`）→ `20261023120100`（新增内容销毁触发器 + **覆写 5 行既有墓碑的 title/body/image_paths**）
- 影响行数：数据变更只命中 5 行测试墓碑；活内容 0 行
- 不可逆程度：那 5 行的原文覆写后平台侧找不回；我已备好逐行还原脚本
- 失败可回退：逆迁移 + §7 方案

**② push 之前给两个新迁移补显式事务（建议，改 2 个文件，各加 `begin;` / `commit;`）**
- 理由：与仓库既有 `20260606133009` 的写法保持一致；消除「DROP POLICY 成功、CREATE POLICY 没跑完」导致表上无任何 SELECT 策略、计划/随记页读空的窗口
- 代价：`20261023120000`/`20261023120100` 已在本机 Docker 栈应用过，改文件后本地台账记录的版本与文件内容有微小出入（CLI 不校验哈希，无实际影响）

**③ 迁移后的云端验证（只读 + 用现有冒烟账号，不产生新数据）**
- `migration list --linked` 三条均为 applied；`pg_policies` 复核新 USING；`pg_trigger` 复核两个触发器；PostgREST 冒烟：真实账号在云端删一条**我自己新建的**测试行，验证 42501 消失、对方实时收到 DELETE
- ⚠️ 这一项会写入少量新测试数据（删除后留墓碑）。按你的总控指令，测试记录**只建不删**并写进交付报告；若你要求完全不产生新数据，我改为只查策略不点删除，跨设备实时删除在云端标「未测试」

**④ 本阶段暂不做、但已记入待办**
- 收紧 `plans`/`notes` 上的 `TRUNCATE`/`DELETE` 表级授权（需新迁移，另行评审）
- 云端 `calendar_events_select_partner_soft_deleted` **只存在于云端、仓库里没有任何迁移文件**（全仓 grep 无匹配，属真实漂移）。后续要不要补一条迁移把它固化，请你定
- Edge Functions 部署、邮件 OTP 模板、真机双机实测、release 正式签名——按指令，这些要我先给变更清单再动手

---

## 遗留测试数据（按要求保留，不清理）

| 位置 | 数据 | 状态 |
|---|---|---|
| 云端 `plans` | `PAIR-E-WROTE`、`PAIR-F-WROTE` | 墓碑，`deleted_at=2026-10-21 05:32:27`；若批准 ①，将被覆写为 `[redacted]`，原文已取证 |
| 云端 `notes` | `E photo note 2 pics`、`SECOND image note`、1 条空正文带图 | 同上 |
| 云端 SMOKE SPACE | 4 条活计划、2 条纪念日 | 不动 |
| 本地 + 云端 | `OFFLINE-TEST-QD04` | 按总控指令 §六 保留，不删除 |

---

# 第三阶段：云端执行与验证实录（2026-10-23，已获四项批准）

批准结果（交互问答，四项全选推荐项）：① 三条一起推；② push 前先补 `begin;/commit;`；③ 允许新建并删除一条测试行做功能实测；④ TRUNCATE 授权收紧与 calendar 漂移**只记录、本轮不动**。

## 1. 事务加固（批准项 ② 已先做）

两个新迁移在 push **之前**改完：`20261023120000` 与 `20261023120100` 各加 `begin;` / `commit;`，写法与仓库既有 `20260606133009_fix_calendar_events_soft_delete_rls.sql` 一致。后者把 trigger 建立与两条回填 UPDATE 放进同一事务——要么「销毁函数装好并生效」，要么「一行都不动」。

## 2. db push 结果

命令 `npx.cmd --yes supabase@2.121.0 db push --linked`，输出留档 `F:\between-us-backups\20261023_cloud_pre_migration\db_push_applied_20261023.txt`。三条全部应用成功，无报错、无回滚。

## 3. 数据库层复核（只读查询，`post_migration_state.txt` + `post_verify_final.txt`）

| 检查项 | 结果 |
|---|---|
| 迁移台账 | 33 个版本，latest `20261023120100`，三条 pending 全部转为 applied |
| `plans`/`notes` SELECT 策略 USING | `is_active_couple_member(couple_space_id)`，`deleted_at IS NULL` 已去除 |
| 写策略 | 仍只有 2 INSERT + 2 UPDATE，**DELETE 策略数 0**，总策略数 27（迁移前后一致，未增未减） |
| 新函数/触发器 | `destroy_deleted_entry_content()` 存在；`plans`、`notes` 各挂一个 BEFORE UPDATE 触发器 |
| 既有 5 行墓碑 | 全部 `title/body = [redacted]`，`body_is_null=true`（plans），`image_paths` 长度 0（notes）；title 的 MD5 `f180d707d51902f27246d9e368145585` = `[redacted]` 的 MD5 |
| 活数据 | `plans` 活行 6 → 6，`notes` 活行 1 → 1，那条活随记仍带 1 张图；**没有任何活行被覆写** |
| Storage | `note-images` bucket 仍 `public=false`，对象数 1，4 条策略未变 |

## 4. REST 功能实测（批准项 ③，逐条原始响应见 `rest_verify_20261023.txt`）

用两个真实冒烟账号在**真实情侣空间** `e1ac9a2c…` 上跑：

1. `POST /rest/v1/plans` → **201**，测试行 `P9-CLOUD-DELETE-TEST` 建好（id `6f227896-711f-4b08-a145-3bb59e966faf`）。
2. **决定性一步**：`PATCH /rest/v1/plans?id=eq.…` 盖 `deleted_at` → **200 并返回表示后的行**。迁移前这条语句必然 `42501` 整条回滚。返回体里 `title` 已是 `[redacted]`、`body` 已 `null`，说明触发器在同一条语句内就销毁了内容。
3. 对方（她）用 `authenticated` 读同一行 → **200，墓碑可见且已脱敏**：`{"title":"[redacted]","body":null,"deleted_at":"2026-10-23T06:43:29+00:00"}`。这正是 Realtime 能投递删除事件的前提。
4. 再删一次 → **200 + `[]`**，匹配 0 行。证明 UPDATE 策略仍要求 `deleted_at IS NULL`，**写入面没有被放宽**（这条是「只动 SELECT 可见性」承诺的反证检查）。
5. 活数据未受影响：她侧仍读到本空间 2 条活计划 + 1 条带图随记，正文与图片路径完好。

**通道披露**：本机直连 `*.supabase.co` 的 HTTPS 在 SNI 阶段被 RST（两个 Cloudflare IP 都试过），而 `api.supabase.com` 可达——所以 `db push` 能走通、REST 探测最初全返回 `http=000`。上面 5 步全部通过 `--socks5-hostname 127.0.0.1:10808`（**你自己本机上已在监听的代理**）完成。我没有修改任何系统或浏览器代理设置，没有新增环境变量，没有安装软件。

## 5. 本轮新增的遗留测试数据（按 §六 保留，不删除）

| 位置 | 数据 | 状态 |
|---|---|---|
| 云端 `plans` | id `6f227896-711f-4b08-a145-3bb59e966faf`，原标题 `P9-CLOUD-DELETE-TEST` | 本次实测新建并已软删，现为 `[redacted]` 墓碑；原文只有一句验证说明，不含任何真实记录，故未进 `rollback_content_20261023120100.sql`（那份只管迁移前既有 5 行） |

## 6. 仍未做（需要新的授权清单）

- 两个 Edge Function（`delete-account`、`send-recovery-email-otp`）尚未部署到云端。
- 云端邮件 OTP 模板仍是 `{{ .ConfirmationURL }}` 链接形式 → **App 内注册收不到 6 位数字码**，注册路径在云端仍不可用（现有账号靠密码登录）。
- 跨设备 Realtime（两台设备零操作收删除）在云端仍标 **未测试**：REST 层已证明墓碑对对方可读，即事件投递的服务端前提成立，但没有用真实 APK 观测到回调。
- 云端 release APK 未在匹配 ARM64 真机验证；release 签名仍是 `android/app/build.gradle.kts:33` 的 debug 签名冒充。
