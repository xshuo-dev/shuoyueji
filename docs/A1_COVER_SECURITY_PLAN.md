# 情侣共享封面：待批准的最小安全方案

状态：仅方案，未执行任何本地或生产 Schema / Storage / RLS 变更。

## 当前审计结论

仓库具有 `notes.image_paths`、私有 `note-images` bucket 的迁移草案与签名 URL 读取代码，但没有情侣封面专属元数据字段、替换并发控制和封面授权路径。不能用随记图片字段替代共享封面。此次新增的首页封面只保存在内存中，重启清除；没有上传，不会同步到另一台设备。

2026-10-22 复核：封面字节仅存于 `AppController._localCoverBytes`（`lib/app/app_controller.dart`），切换账号/空间或退出时清空；选图、裁剪、预览均不发起网络请求。首页 Hero 角标、封面选择弹层与「我们」页预览均已明确标注「本机预览 · 尚未同步 / 重启后清除」，双人同步确认未实现。数据库与 Storage 中不存在封面字段或 bucket。待批准的共享方案即下文内容。

## 建议数据与权限

1. 新建 `couple_covers`，每个空间最多一行：`couple_space_id`、`object_path`、`updated_by`、`updated_at`、`version`。
2. 新建私有 bucket `couple-covers`，限制 JPEG/WebP/PNG、最大 8 MB。对象路径固定为 `spaceId/uploaderId/randomId.ext`，不含姓名等资料。
3. 已认证且仍属于该活动空间的成员可读取。仅上传者可向自己的路径创建对象，禁止覆盖旧路径。
4. 客户端不直接更新表。通过受控 RPC 检查 auth.uid、活动成员、对象存在于该 bucket、路径归属及期望 version 后原子替换指针；处理双方同时换封面时的冲突。
5. 新照片上传并确认指针提交前保留旧封面。失败时保留旧图。移除封面经确认后调用同类 RPC；异步清理孤立对象，避免先删图导致坏引用。
6. 读取使用短期签名 URL（建议 5–15 分钟），不记录 URL/token。客户端登出/退出空间时清缓存。签名 URL 在有效期内仍有效，必须在审批时接受这一撤权窗口，或改为鉴权代理读取。
7. Realtime 只广播封面元数据变化；重新签名并刷新。需验证两名成员、非成员、退出空间、删除账号、过期链接、离线重连、并发替换。

## SQL 草案（审查材料，不能直接当生产迁移执行）

```sql
create table public.couple_covers (
  couple_space_id uuid primary key references public.couple_spaces(id) on delete cascade,
  object_path text not null,
  updated_by uuid not null references public.profiles(id),
  updated_at timestamptz not null default now(),
  version bigint not null default 1 check (version > 0)
);
alter table public.couple_covers enable row level security;
revoke all on public.couple_covers from anon;
revoke insert, update, delete on public.couple_covers from authenticated;
grant select on public.couple_covers to authenticated;
create policy couple_covers_read_members on public.couple_covers
  for select to authenticated
  using (public.is_active_couple_member(couple_space_id));

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('couple-covers', 'couple-covers', false, 8388608,
  array['image/jpeg','image/webp','image/png']);
-- Storage INSERT: bucket_id = 'couple-covers'; folder[2] = auth.uid()::text;
-- folder[1] must equal an active member space UUID rendered as text.
-- Storage SELECT: same active member space check, ideally current object_path only.
-- No UPDATE policy. DELETE limited to orphan cleanup / controlled RPC.
-- Add set/remove RPC with SET search_path = '' and explicit auth + membership
-- checks, ownership/path validation, storage object check and optimistic version.
-- Fully qualify every object in SECURITY DEFINER functions and revoke PUBLIC execute.
```

上面尚未展开 RPC/Storage 策略，下一位开发者须完成并先在独立测试库做权限矩阵测试，再给用户审阅完整 SQL。不得 `supabase db push` 到生产。

## 影响与回滚

不更改原 notes、plans、calendar_events 与既有私有图片策略。增加独立表/bucket/RPC，应用用功能开关启用。回滚先关闭客户端共享封面入口并停写，恢复旧版本应用；保留表和私有对象以免误删用户照片。确认备份与引用后再撤销 RPC/策略、删除专用资源。不能在回滚中清空原有 bucket。

## 需要用户确认的事项

批准后才能执行云端迁移、创建私有 bucket 和相应 RLS/RPC；当前未获批准。封面双方可更换/删除、短期签名 URL 的撤权窗口，以及存储/清理保留期也需在完整迁移审查中确定。
