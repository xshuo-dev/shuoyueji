# 生产 Supabase 迁移审批包（东京 `jkkwbguoslsndjepcrlw`）

日期：2026-10-24 ｜ 状态：**已于 2026-10-24 23:50 执行完成（7/7 成功，台账 40/40）；2026-10-25 追加执行评论迁移（41/41）。执行/验证记录见 `PRODUCTION_RELEASE_20261024.md`；本包保留为审批依据与回滚方案。**

> **2026-10-24 23:55 更新**：用户明确授权后，本包所列 7 个待推送迁移已通过 `supabase db push --linked` 全部应用；数据库/Storage 已备份并完成恢复验证；历史数据行数 pre/post 一致。生产 RLS/Storage/Auth 未做额外修改；回滚方案仍有效。
> **2026-10-25 更新**：按用户新需求新增 `entry_comments` 评论表迁移（`20261025120000_v030_entry_comments.sql`），备份后单独推送成功；生产台账 41/41，既有数据 0 变化。

适用阶段：V016-B / V016-C 封面上线 ｜ 依据：交接包红线「生产迁移必须先提交影响分析、备份和回滚方案，获得明确批准后才能执行」

> 本文不含任何密钥、连接串、JWT 或口令。执行人需要自行从密码管理器取用凭据，不得粘贴到聊天或提交进 Git。

---

## 1. 待推送迁移（必须按顺序）

| 顺序 | 文件 | SHA-256 | 作用 |
|---|---|---|---|
| 1 | `supabase/migrations/20261023190000_couple_home_cover.sql` | `f6da64ded56b18909a1874606e3487bcf2ebd204c495a4bb593530c1f88821f2` | 新建 `couple_covers` 单封面表、`couple-covers` 私有 Storage bucket、相关 RLS 与 set/clear RPC |
| 2 | `supabase/migrations/20261024120000_couple_cover_album.sql` | `95f9c89f0294b62f074d0f61aa15d9c23333ed26cd61bfcf62e499d7dc8dc35d` | 新建 `couple_cover_photos` 相册表、索引、RLS、指针同步触发器、三个相册 RPC、Storage 读取策略，并从 `couple_covers` 回填首张照片 |

**依赖关系**：第 2 个迁移引用 `couple_covers` 与 `couple-covers` bucket，必须先执行第 1 个。两者不得单独推送第 2 个。

## 2. 生产当前状态（据交接包，执行前需只读复核）

交接包记录：`20261023190000_couple_home_cover.sql` 与 `20261024120000_couple_cover_album.sql` **均未推送**；线上没有 `couple_covers`、`couple_cover_photos` 表，也没有 `couple-covers` bucket。

执行前请先跑这三条只读查询并回填结果（不要执行任何写操作）：

```sql
-- A. 迁移历史
select version from supabase_migrations.schema_migrations
where version in ('20261023190000','20261024120000');

-- B. 对象是否存在
select to_regclass('public.couple_covers') as couple_covers,
       to_regclass('public.couple_cover_photos') as couple_cover_photos;

-- C. Storage 现状
select id, public, file_size_limit from storage.buckets where id = 'couple-covers';
select count(*) from storage.objects where bucket_id = 'couple-covers';
```

预期：A 无行；B 两列均为 null；C 无行、count=0。若与预期不符，**暂停并重新评估**，不要继续。

## 3. 影响分析

### 3.1 新增对象（只增不改，无已有表结构变更）

| 类型 | 对象 | 说明 |
|---|---|---|
| 表 | `public.couple_cover_photos` | 相册（1–12 张/情侣空间），含 `deleted_at` 软删除、`revision` 乐观锁、`client_request_id` 幂等键 |
| 索引 | `couple_cover_photos_active_path_key`、`couple_cover_photos_request_key`、`couple_cover_photos_space_active_idx` | 唯一路径、幂等、按空间排序 |
| 触发器 | `couple_cover_photos_sync_pointer` | 相册变化时把首张照片同步到 `couple_covers`，保持旧客户端可见 |
| 函数 | `sync_couple_cover_pointer()`、`add_cover_photo(text,uuid)`、`delete_cover_photo(uuid,bigint)`、`reorder_cover_photos(uuid,uuid[])`、`set_couple_cover(text)`、`clear_couple_cover(uuid)` | 全部 `security definer`，内部校验 `is_active_couple_member`、路径归属与对象存在性；三个相册 RPC 只授予 `authenticated` |
| RLS | `couple_cover_photos_read_active_members`（select）；Storage `couple_covers_read_current`、`couple_covers_delete_orphans` 等 | 仅活跃成员可读；Storage 允许读当前指针对象与本人目录 |
| 数据 | 从 `couple_covers` 回填到相册第 0 张 | 生产 `couple_covers` 为空时回填 0 行 |

### 3.2 对现有数据与客户端的影响

- 不改动 `profiles / couple_spaces / couple_memberships / calendar_events / plans / notes / anniversaries / cycle_records` 任何列。
- 旧客户端继续读 `couple_covers`；新客户端写入相册后触发器把首张同步到 `couple_covers`，旧版本封面不会消失。
- 迁移在单个事务内执行（文件以 `begin;` 开始），出错自动回滚；新表为空时无长锁。
- 回填只读 `couple_covers` 并插入新表，插入行数 = 现存 `couple_covers` 行数（预期为 0 到少量）。
- Storage bucket 为**私有**，不产生公开 URL；已有对象不受影响。

### 3.3 风险等级与窗口建议

- 风险：**低**（只新增对象，无破坏性 DDL、无数据删除）。
- 建议窗口：低峰期，单次执行预计 < 10 秒；执行期间无需停服，但建议观察 15 分钟。
- 不做的事：不修改生产 RLS 既有策略、不碰已有 Storage 对象、不删除任何行。

## 4. 备份方案（推送前必须完成并确认）

1. **平台备份确认**：在 Supabase 控制台确认项目已有当日备份 / PITR 覆盖当前时间点；记录备份时间戳（不要记录任何密钥）。
2. **逻辑备份（推荐，由执行人本地执行）**：
   ```bash
   # 连接串从密码管理器注入环境变量，勿写进命令历史或文档
   pg_dump "$PROD_DATABASE_URL" \
     --schema=public --no-owner --no-privileges --format=custom \
     --file=backup_between_us_public_$(date +%Y%m%d_%H%M).dump
   ```
3. **Storage 清单**：
   ```sql
   select bucket_id, name, (metadata->>'size')::bigint as size, created_at
   from storage.objects where bucket_id = 'couple-covers';
   ```
   导出为 CSV 留存；当前预期为空。
4. **基线计数**（执行前后各跑一次，写入变更单）：
   ```sql
   select
     (select count(*) from public.couple_spaces) as spaces,
     (select count(*) from public.profiles) as profiles,
     (select count(*) from public.calendar_events) as events,
     (select count(*) from public.plans) as plans,
     (select count(*) from public.notes) as notes,
     (select to_regclass('public.couple_covers')) as covers_table;
   ```
5. 备份文件与基线计数保存到执行人指定的安全位置；**不提交进仓库、不上传聊天**。

## 5. 回滚方案

### 5.1 迁移执行失败

两个迁移都以 `begin;` 包裹事务，失败时 Postgres 自动回滚，无需人工处理；确认 `schema_migrations` 未写入对应版本即可。

### 5.2 迁移成功后需要回退

优先使用「备份恢复」：在维护窗口内用第 4 节的 dump 恢复到新项目或原项目（二者都需用户确认，不在本包自动执行）。

如只需回退本次新增对象（且确认线上没有新客户端写入的相册数据），按逆序执行：

```sql
begin;

-- 2) 相册迁移逆序
drop trigger if exists couple_cover_photos_sync_pointer on public.couple_cover_photos;
drop function if exists public.add_cover_photo(text, uuid);
drop function if exists public.delete_cover_photo(uuid, bigint);
drop function if exists public.reorder_cover_photos(uuid, uuid[]);
drop policy if exists "couple_cover_photos_read_active_members" on public.couple_cover_photos;
drop table if exists public.couple_cover_photos;
drop function if exists public.sync_couple_cover_pointer();

-- 1) 单封面迁移逆序（仅在确认线上无封面数据时执行）
drop policy if exists "couple_covers_read_current" on storage.objects;
drop policy if exists "couple_covers_delete_orphans" on storage.objects;
drop table if exists public.couple_covers;
delete from storage.buckets where id = 'couple-covers';

commit;
```

注意：
- `set_couple_cover` / `clear_couple_cover` 在单封面迁移里首次创建，回退时随 `couple_covers` 表一并删除；若线上存在依赖它们的旧客户端，需要先评估。
- Storage 对象不会被回滚 SQL 删除（bucket 删除前需确认无对象）；如已有对象，回滚前先备份并按用户指示处理。
- 回滚后应从 `schema_migrations` 删除对应版本记录（由 `supabase db push` 管理，不可手工删改与备份恢复冲突）。

## 6. 推送步骤（获批后执行）

```bash
# 1) 确认本地工作区干净、迁移文件哈希与本文一致
git status --short
sha256sum supabase/migrations/20261023190000_couple_home_cover.sql \
          supabase/migrations/20261024120000_couple_cover_album.sql

# 2) 按顺序推送（supabase CLI 会按时间戳执行）
supabase db push --linked

# 3) 复核
#    - schema_migrations 出现两个版本
#    - 表 / 索引 / 触发器 / RPC 存在
#    - 基线计数与执行前一致（除新增表）
```

`supabase db push` 之前再次确认项目 ref 为 `jkkwbguoslsndjepcrlw`（东京），**不要对本地栈误推送、也不要推错项目**。

## 7. 审批清单（需要用户逐项确认）

- [ ] 批准在东京生产执行上述两个迁移（按 1→2 顺序）。
- [ ] 确认已具备当日备份 / PITR，且备份时间点已记录。
- [ ] 指定执行时间窗口与执行人（本项目通常为本机操作者）。
- [ ] 确认回滚方案（§5）可接受，尤其是 Storage 对象处理方式。
- [ ] 确认是否需要提前通知另一位使用者（伴侣端）。
- [ ] 明确：**未获批准前不执行 `supabase db push`，不改生产数据库、RLS、Storage、Auth、Edge Functions。**

批准后，本轮可把执行结果（不含密钥）回填到 `DSH_HANDOFF_PROGRESS.md` 的发布门禁记录。

---

## 8. 全量迁移清单（2026-10-24 23:20 补全，40 个文件）

生产已知状态（据 `QODER_PHASE9_FINAL_DELIVERY_20261023.md`）：迁移台账 33 个版本，latest = `20261023120100`。本清单中标记“待推送”的 7 个文件**尚未推送生产**；其余 33 个据 Phase9 交付已应用。生产 REST 只读复核本次仍返回 401（缺有效 publishable/access 凭据），因此执行前仍需由持凭据者做一次只读台账复核。

| 迁移文件 | 字节 | SHA-256 | 状态 | 作用摘要 |
|---|---:|---|---|---|
| `20260527221500_shared_foundation_v1.sql` | 26151 | `f0ac82b7d99ee420fe8cb1f3c03fa17c96af4cc1cd3d3eeeabe72e88098f381d` | 已在生产（据 Phase9） | 1. Extensions & types |
| `20260528120000_fix_create_couple_invite.sql` | 1881 | `86249637daadbf752d6201984fdb47f13582e4b9e2b1ebbffbab35790a36708e` | 已在生产（据 Phase9） | Revoke existing active invites instead of rejecting when one already exists. |
| `20260528130500_fix_create_couple_invite_expires_at_ambiguity.sql` | 1842 | `79ba77002163d84dddc1858e1119b570c3c78ce50a5084716de0837d205c8acb` | 已在生产（据 Phase9） | Qualify table columns inside create_couple_invite to avoid ambiguity with |
| `20260528143000_allow_accept_invite_from_placeholder_space.sql` | 3785 | `b7340d360cc0a69e001403dbdc7743812dfbf0dd85907d95dd46126882609bc7` | 已在生产（据 Phase9） | Allow a user to accept an invite when they only belong to an auto-created |
| `20260528184235_cleanup_stale_unverified_auth_users.sql` | 5117 | `1f714dd4ab243a95bd42f31880671a992155bab752006f76fbc3daba560a24e3` | 已在生产（据 Phase9） | begin; |
| `20260529012859_fix_cleanup_preview_return_types.sql` | 4564 | `2a570cd6f907c8749d7984d6cf95f5ab1d399cff6bfc410af5b63fae2cae20d8` | 已在生产（据 Phase9） | begin; |
| `20260529021030_unify_profile_display_name_placeholder.sql` | 924 | `d7f6974e26b19846ab15b672cafc0152e9cc0ee1f2a854ee8b95930d3c81ea6e` | 已在生产（据 Phase9） | begin; |
| `20260601034935_add_profile_gender_birthday.sql` | 563 | `c0c6e350854f395544d6413be888b33f6afca03a946ee90560b3b1753c3f3c98` | 已在生产（据 Phase9） | begin; |
| `20260603100000_restrict_shared_writes_to_active_couple.sql` | 3705 | `1e6038b6703afd8c26c0e51321afa0afcc3e4c351ff17de49777af28658276d0` | 已在生产（据 Phase9） | 1. New helper function: only active couple spaces with 2 members can write share |
| `20260603120000_restrict_shared_reads_to_active_couple.sql` | 1075 | `eb6f7d0bbc8016ea5beae83aee83f6a5f8e9c11842e23683e50dde8b4695113a` | 已在生产（据 Phase9） | Tighten SELECT policies: only active couple space members can read shared busine |
| `20260604100000_add_profiles_select_couple_partner.sql` | 3537 | `d10509285220345fa999ebbde098a7d8b632a60f6704c6fa6dc2f51d1fcfa8c0` | 已在生产（据 Phase9） | ───────────────────────────────────────────────────────────────────── |
| `20260604120000_enable_realtime_plans_notes.sql` | 345 | `bc8384c823e1eb57f83269f0f8414fbe0d26c53aa4f1bf9e470f72fa3300b3e1` | 已在生产（据 Phase9） | Enable Supabase Realtime for plans and notes tables. |
| `20260604140000_add_couple_space_exit_requests.sql` | 9425 | `8f0c36145bf59048c3d2f88662dab42da0da58ec1275ccc5978012bd8c10f89d` | 已在生产（据 Phase9） | Couple space exit requests. |
| `20260605100000_add_anniversaries_table.sql` | 4164 | `f4be19f0169b88ebe72ca8997b2b2f0a8b806adf94ba3b5a6a517d4c2dc1059d` | 已在生产（据 Phase9） | 1. 新建纪念日表 |
| `20260605124603_fix_create_couple_space_overload.sql` | 696 | `3a4218dccc38993ea195dd690be2bef64a8c1889e821e684826b85a8897ac10e` | 已在生产（据 Phase9） | The anniversaries migration replaced create_couple_space(text, date) with |
| `20260606110847_add_cycle_records.sql` | 3066 | `39fca76f3bf57778afa325f171e60dbde476ff639764362f264d01d7b23ef810` | 已在生产（据 Phase9） | begin; |
| `20260606113650_fix_cycle_records_rls_acceptance.sql` | 5501 | `c28e3349b5aff85697fcd620ddd67aa5f59248f44d4a82741c6dba9e9e9103d3` | 已在生产（据 Phase9） | begin; |
| `20260606120350_enforce_cycle_record_ranges_and_soft_delete.sql` | 2200 | `eb49bb823016c3390a5969b6069a6022c2a3112d092ec5a121ebcd2beaab9ffb` | 已在生产（据 Phase9） | begin; |
| `20260606133009_fix_calendar_events_soft_delete_rls.sql` | 637 | `c7a41448e70a6ae210f5ec2284f79d42756d2642cc6d67348645235711947c46` | 已在生产（据 Phase9） | UPDATE with RLS also checks that the updated row remains visible through a |
| `20260606143204_fix_cycle_records_soft_delete_rls.sql` | 260 | `3b54ee6662e7b4357ed501c1056d546bee8a1d00cc265644c10810e54c0cf2f9` | 已在生产（据 Phase9） | begin; |
| `20260609064043_add_account_deletion_server_flow.sql` | 4778 | `5383cacbcdd85050f88bc6c7f63956af9f107afb2aa70fc3af41c1a858d01e3e` | 已在生产（据 Phase9） | begin; |
| `20260609090000_block_deleted_profiles_access.sql` | 22589 | `489a72e3bafb022776824800aac78c8c21daeedb22302e943aeca08b6507aaee` | 已在生产（据 Phase9） | begin; |
| `20260609152812_add_recovery_email_v1.sql` | 10335 | `35432626e86263ecdbcf3ee7725572cc7869d55509f6154be32655b414863495` | 已在生产（据 Phase9） | begin; |
| `20260609173000_enable_realtime_relationship_state.sql` | 1134 | `d578793d0e2a0b836de22a06d4a038304ef1f46ed215a55d20ef9d318ee66e52` | 已在生产（据 Phase9） | begin; |
| `20260609180500_allow_relationship_lifecycle_realtime.sql` | 1964 | `6148ff111a06a211c188f9850519f268b60107de23aabb3d7de7ec4de5dbc2c5` | 已在生产（据 Phase9） | begin; |
| `20260610013051_add_recovery_email_otp_delivery.sql` | 6676 | `c5506914fde8089efeb080284176d4fbf7abc0cfc647fdf7710e19c4b67d8b7d` | 已在生产（据 Phase9） | begin; |
| `20260610190000_enable_realtime_calendar_events.sql` | 712 | `461bffd3245be38d4e7d16a4a4af8c9ed9ea0dba131db75f50d706d8b665b4a8` | 已在生产（据 Phase9） | Enable Supabase Realtime for calendar_events table. |
| `20260611140708_persist_active_invite_code.sql` | 4903 | `d5bd3b2dcedf2a01c215d114dc62b820ba7812c259ef8fa21e226078f8b1bb17` | 已在生产（据 Phase9） | begin; |
| `20260612051655_add_profiles_has_password.sql` | 1713 | `67dfde6ff7e370355edacadd23c6d473775b01ac4a86d44658117b72880d65e6` | 已在生产（据 Phase9） | begin; |
| `20260612120000_space_recovery_and_cleanup.sql` | 10329 | `3b1cabb6228f57e397a05d363891f89e49b9a53cc08b81747cc298def3551ad4` | 已在生产（据 Phase9） | ================================================================ |
| `20261021100000_note_images.sql` | 2336 | `c7fca8c91b1395fe7216834b34b2713df14cca10b428a5b6a1bb0cf56c1dc9e4` | 已在生产（据 Phase9） | Note images: allow up to 9 private photos attached to each note. |
| `20261023120000_show_plans_notes_tombstones.sql` | 1297 | `a7e95dee500262b679765ec7146d8781b30eaeb8f50faab5fdf07ff1804f9637` | 已在生产（据 Phase9） | Plans and notes are removed by stamping `deleted_at`, but both tables' SELECT |
| `20261023120100_destroy_deleted_entry_content.sql` | 2500 | `7fa38cb62b54507a2cf66df2e743502dfac0cbc1709cb69bff135d2a95e5c7e3` | 已在生产（据 Phase9） | Companion to 20261023120000. Widening SELECT to cover tombstones would leave a |
| `20261023190000_couple_home_cover.sql` | 6753 | `f6da64ded56b18909a1874606e3487bcf2ebd204c495a4bb593530c1f88821f2` | **待推送** | One shared home cover per couple space. |
| `20261024120000_couple_cover_album.sql` | 15410 | `95f9c89f0294b62f074d0f61aa15d9c23333ed26cd61bfcf62e499d7dc8dc35d` | **待推送** | Shared cover photo album (1-12 photos) per couple space. |
| `20261024150000_v017_light_interactions.sql` | 28283 | `7156723dddfb7f790e7eb5809d871b4f887ed9c65e65513ad23f27e32d926729` | **待推送** | v0.1.7 light interactions (V017-A): |
| `20261024160000_v020_shared_memories.sql` | 25823 | `21f381cee847bd5d63551bc8ba243b9dad534062c426fcc1ccdfaf5d341dddaf` | **待推送** | v0.2.0 shared memories (V020-A): |
| `20261024170000_v020_timeline_detail.sql` | 5406 | `60a3a6dd7787805c47e1c7e22b3cbd9cb18c4f3ad6aac8a44365a5ffba34667c` | **待推送** | v0.2.0 follow-up: the timeline needs the original content to open a detail |
| `20261024180000_v030_longterm.sql` | 16525 | `9ae102b76a606f3158042df8a2fdc1b5660531c2b9c30e385854c568bc3e06ee` | **待推送** | v0.3.0 long-term experience (V030-A): |
| `20261024233000_fix_annual_report_inclusive_days.sql` | 7807 | `39b27d81ebea428132a9f5ca594a88e72242cd0219034f00c23501ca089930a9` | **待推送** | Fix annual-report day count to be inclusive, matching the home card |

**待推送 7 个（必须按时间戳顺序）**：

1. `20261023190000_couple_home_cover.sql` — `couple_covers` 单封面表、`couple-covers` 私有 bucket、RLS、set/clear RPC。
2. `20261024120000_couple_cover_album.sql` — `couple_cover_photos` 相册表、指针同步触发器、相册 RPC、Storage 读取策略，并回填首张照片。
3. `20261024150000_v017_light_interactions.sql` — 想你了 / 今日心情 / 每日问答：`couple_misses`、`couple_moods`、`couple_daily_questions`、`couple_daily_answers`、`couple_question_bank` 及 RPC/RLS/Realtime。
4. `20261024160000_v020_shared_memories.sql` — 时光信箱、共同回忆/时间轴、100 件事：`couple_time_letters`、`couple_bucket_items`、RPC、RLS、Realtime。
5. `20261024170000_v020_timeline_detail.sql` — 时间轴详情读取原始内容所需的函数/权限调整。
6. `20261024180000_v030_longterm.sql` — 年度报告、节日惊喜、回忆导出：`get_annual_report`、`get_upcoming_festivals`、`export_memory_bundle` 等。
7. `20261024233000_fix_annual_report_inclusive_days.sql` — 仅 `create or replace` 年度报告函数（起始日按包含当天计算）。

## 9. 差异摘要（生产 33 → 本地 40）

- 新增表（7 个待推送迁移共）：`couple_covers`、`couple_cover_photos`、`couple_misses`、`couple_moods`、`couple_daily_questions`、`couple_daily_answers`、`couple_question_bank`、`couple_time_letters`、`couple_bucket_items`。
- 新增/替换函数：封面 set/clear、相册 add/delete/reorder/sync、`send_couple_miss`、`mark_couple_misses_seen`、`set_couple_mood`、`withdraw_couple_mood`、`pick_daily_question`、`get_daily_question`、`submit_daily_answer`、`daily_answers_unlocked`、时光信箱 create/open/list/summary/update/delete、100 件事 create/update/delete/progress、`get_memory_timeline`、`get_annual_report`、`get_upcoming_festivals`、`export_memory_bundle` 等。
- Storage：新增 `couple-covers` 私有 bucket + 读取策略；既有 `note-images` 不变（仍 `public=false`）。
- 数据影响：新表均为新对象；`20261024120000` 有从 `couple_covers` 回填首张照片的写入；`20261023190000` 为封面表初始化。**不对既有 plans/notes/anniversaries/calendar 数据做重写。**
- 回填与触发器：相册指针同步触发器只影响新表；年度报告修复仅替换函数体，不改数据。

## 10. RLS 审计（本地，40 迁移全量应用后）

| 表 | RLS 启用 | 策略数 |
|---|---|---|
| `account_deletion_requests` | 是 | 0 |
| `anniversaries` | 是 | 4 |
| `calendar_events` | 是 | 3 |
| `couple_bucket_items` | 是 | 1 |
| `couple_cover_photos` | 是 | 1 |
| `couple_covers` | 是 | 1 |
| `couple_daily_answers` | 是 | 1 |
| `couple_daily_questions` | 是 | 1 |
| `couple_invites` | 是 | 1 |
| `couple_memberships` | 是 | 1 |
| `couple_misses` | 是 | 1 |
| `couple_moods` | 是 | 1 |
| `couple_question_bank` | 是 | 1 |
| `couple_space_exit_requests` | 是 | 1 |
| `couple_spaces` | 是 | 2 |
| `couple_time_letters` | 是 | 1 |
| `cycle_records` | 是 | 5 |
| `notes` | 是 | 3 |
| `plans` | 是 | 3 |
| `profiles` | 是 | 2 |

审计结论：
- 全部 20 张业务表均启用 RLS；`account_deletion_requests` 为 0 条客户端策略，设计为由服务端/Edge Function 使用 service role 处理（客户端不可读写）。
- 待推送的新表 RLS 均在各自迁移中启用，并按 active couple membership 收敛；每日问答解锁由 security definer RPC 判定双端已作答，不依赖客户端隐藏答案。
- 生产执行前必须用只读 SQL 复核：上述表 `relrowsecurity = true`、策略数与本地一致、无 `USING (true)` 的宽策略、Storage bucket 仍 private。
- 只读复核模板（由持凭据者执行，禁止写）：

```sql
select c.relname, c.relrowsecurity, count(p.policyname)
from pg_class c
join pg_namespace n on n.oid = c.relnamespace
left join pg_policies p on p.schemaname = 'public' and p.tablename = c.relname
where n.nspname = 'public' and c.relkind = 'r'
group by 1, 2 order by 1;

select id, public from storage.buckets order by id;
select version from supabase_migrations.schema_migrations order by version desc limit 10;
```

## 11. 备份与 Storage 备份

本地已有备份/密钥证据（未复制进仓库）：
- `F:\between-us-backups\20261023_cloud_pre_migration`（Phase9 迁移前云端备份目录，存在）
- `F:\between-us-backups\20261021_A1_handoff`、`20261023_icon_replacement` 等历史快照
- Release keystore：`F:\between-us-keystore\between-us-release.jks`（SHA-256 `41b5b382…17e3`，私钥未入库）

生产推送前必须完成（当前**未执行**，因缺生产凭据/审批）：
1. 数据库备份：`supabase db dump --linked -f before-v016-<date>-schema.sql`，并导出 data dump；记录 SHA-256 与时间点。
2. Storage 备份：列出 `couple-covers`、`note-images` 对象并下载到 `F:\between-us-backups\<date>_storage\`；记录对象数/字节数与哈希。
3. Auth/config 快照：记录项目配置差异（不改配置）；确认无 SMTP/Auth 变更需求。
4. 记录备份文件哈希、备份人、时间窗，写入本包审批记录。

## 12. 风险与回滚

风险：
- 待推送迁移为**纯新增对象 + 新函数**，主要风险是 RLS 策略遗漏、Storage bucket 权限、函数 `security definer` 的 `search_path` 配置错误，而非既有数据改写。
- `20261024120000` 有回填写入；`20261024233000` 只替换函数体。
- 生产 REST 当前 401，不能据此断言 schema；必须以生产台账和只读 SQL 复核为准。

回滚策略（优先恢复，不盲目 drop）：
1. **首选**：用推送前完整数据库 dump 恢复到新项目或原项目（需用户确认维护窗口；Storage 对象不在 SQL dump 内，单独按备份恢复）。
2. 仅需撤本批新增对象且确认无客户端写入时：按 7 个迁移逆序删除新增表/函数/策略/触发器；`couple-covers` bucket 仅在确认无对象后删除。
3. 年度报告修复回滚：恢复上一版函数定义（plain `current_date - min(date)`）。
4. 任何回滚前先导出新表数据与 Storage 对象；删除 Storage bucket 前必须确认无对象。
5. 回滚后由 `supabase db push`/迁移台账管理，不手工删改 `schema_migrations`。

## 13. 推送步骤（获批后，仍需生产凭据）

```bash
# 1) 本地门禁：工作区干净、逐个核对 §8 哈希
git status --short
sha256sum supabase/migrations/*.sql

# 2) 确认项目 ref（东京）与生产台账（只读）
supabase migration list --linked

# 3) 完成 §11 备份并记录哈希

# 4) 按时间戳顺序推送
supabase db push --linked

# 5) 只读复核：§10 的 RLS 矩阵、Storage bucket private、新 RPC 可调用
#    不在生产上跑自动化测试账号写入；由用户/授权人做真实设备与账号 smoke
```

## 14. 审批清单（更新：覆盖 7 个待推送迁移）

- [ ] 确认生产台账为 33 个版本（latest `20261023120100`）且与 Phase9 交付一致。
- [ ] 逐项批准 §8 中 7 个待推送迁移，按时间戳顺序执行。
- [ ] 确认已具备推送前数据库 dump + Storage 备份，且哈希/时间点已记录。
- [ ] 接受 §10 RLS 审计结论与生产只读复核计划。
- [ ] 接受 §12 回滚方案（含 Storage 对象处理）。
- [ ] 指定执行窗口、执行人，并确认伴侣端通知。
- [ ] 明确：未获批准前不执行 `supabase db push`，不改生产数据库/RLS/Storage/Auth/Edge Functions。

## 15. 当前门禁状态（2026-10-24 23:20）

- 本包已补全 40 个迁移的清单/哈希、待推送差异、RLS 审计、备份与回滚方案。
- 本地 40 个迁移已应用；**生产 7 个待推送迁移未执行**，生产库/RLS/Storage/Auth 均未修改。
- 生产只读 REST 探测：使用历史云端 APK 内的 publishable key 仍返回 401；无法完成生产 schema 复核 → 需用户提供有效生产 publishable key 或 `SUPABASE_ACCESS_TOKEN`/DB 凭据，或由持凭据者代为执行只读复核。
- 状态：**PRODUCTION BLOCKED（等待审批 + 生产凭据）**。
