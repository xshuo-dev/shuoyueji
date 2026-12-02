# Between-Us 图片链路性能审计（只读）

- 审计对象：`F:\Between-Us`（Flutter 0.3.7+4017，`supabase_flutter ^2.10.3`，私有桶 + 签名 URL）
- 审计方式：全仓 grep 定位用法 + 逐文件阅读渲染/下载/上传链路；**未修改任何源码**（仓库中已有的 48 个未提交改动保持原样），本文件是本次审计唯一的写入。
- 依赖清单核对（`F:\Between-Us\pubspec.yaml:30-44`）：无 `cached_network_image`、无 `flutter_cache_manager`、无 `rxdart`、无 `octo_image`、无 `flutter_svg`。因此本文所有方案都按「零新依赖可落地」设计；并发信号量需手写（约 30 行）。

---

## 0. 结论速览

全仓 `Image.network(` 只有 **4 处**，`cacheWidth` / `cacheHeight` / `precacheImage` / `CachedNetworkImage` / `getPublicUrl` 的出现次数是 **0**。真正的重灾区是 **随记（notes）图片链路**：它既没有磁盘缓存，也没有签名 URL 缓存，也没有并发上限，也没有解码尺寸控制；与之对照，封面（home cover / cover album）链路有内存缓存、原子写磁盘缓存、owner 作用域防串号、离线快照——**同一仓库里存在「成熟图片缓存」和「裸奔图片加载」两套并行实现**。

| # | 问题 | 关键证据 | 影响 | 级别 |
|---|---|---|---|---|
| 1 | 54dp / ~110dp 缩略图解码 1600px 原图，四处 `Image.network` 全都没有 `cacheWidth` | `lib/features/home/home_screen.dart:2416`、`lib/features/timeline/note_image_gallery.dart:153`、`lib/features/memories/memory_media.dart:149`、`lib/features/timeline/note_image_gallery.dart:299` | 解码像素面积多 **约 100–200 倍**，首屏掉帧、内存峰值高、低端机易 OOM | **P0** |
| 2 | 每张图一次 `createSignedUrl`，`Future.wait` 无并发上限；notes 页 eager `Column` 一次性挂载全部 20 条随记 → 最坏 180 个并发网络请求 | `lib/data/note_image_storage.dart:43-51` + `lib/features/timeline/timeline_screen.dart:1073` + `lib/shared/widgets/page_visual_language.dart:116` | 冷启动瀑布式请求、Supabase 429/超时、耗电 | **P0** |
| 3 | 签名 URL 零缓存，每次挂载重签；重签后 URL 的 query 变化 → Flutter `ImageCache`（以 URL 为 key）必然 miss，同一张图重复下载；URL 过期（24h / 1h）后无自动重签 | `note_image_gallery.dart:52`、`memory_media.dart:21,31-35`、`note_image_storage.dart:10` | 重复流量、弱网白屏、破图 | **P0** |
| 4 | 随记图片无磁盘缓存、无离线兜底（封面链路有） | `note_image_gallery.dart:52-67` vs `lib/data/cover_album_cache.dart:131-340` | 离线/弱网完全不可用 | P1 |
| 5 | 签名有效期不一致：note-images 24h，couple-covers 1h | `note_image_storage.dart:10` vs `memory_media.dart:21` | 相册页 1 小时后破图 | P1 |
| 6 | 相册单图上传漏 `maxHeight` | `lib/features/memories/bucket_photo_service.dart:31-35` | 竖拍长图过大 | P2 |
| 7 | 待上传行每次 build 新建 Future → 重复磁盘读 | `lib/features/home/cover_album_sheet.dart:443-445` | 相册面板抖动 | P2 |
| 8 | 相册 12 张图串行下载 | `lib/features/home/cover_album_controller.dart:144-147` | 首屏时长线性叠加 | P2 |

---

## 1. 问题①：谁直接用 `Image.network` 加载 Storage 原图？有没有 cacheWidth / 缓存 / 占位 / 重试？

全仓 4 处，逐处取证：

### 1.1 `lib/features/timeline/note_image_gallery.dart:153`（随记九宫格）— 最主要的热点

```dart
// note_image_gallery.dart:151-176
child: ClipRRect(
  borderRadius: BorderRadius.circular(12),
  child: Image.network(
    url,
    fit: BoxFit.cover,
    loadingBuilder: (context, child, progress) { ... }, // 18x18 CircularProgressIndicator
    errorBuilder: (context, error, stackTrace) => ColoredBox(... Icons.broken_image_outlined),
  ),
),
```

- **无 `cacheWidth` / `cacheHeight`**：网格条目实际显示宽度见 `note_image_gallery.dart:119-131`（`GridView.builder`，`crossAxisCount: noteImageGridColumns(count)`，`lib/features/timeline/note_media.dart:18-22` 规定 1 张 1 列、≤4 张 2 列、其余 3 列；单图另有 `maxWidth: 240` 的 `ConstrainedBox`，`note_image_gallery.dart:109-117`）。也就是说展示尺寸在 **~100dp（3 列）到 240dp（单图）** 量级，而上传侧允许到 1600px（见第 4 节），解码是一整幅原图。
- **有占位**（`loadingBuilder`，`note_image_gallery.dart:156-168`）。
- **错误态只是破图图标**（`:169-175`），没有单图重试；唯一的「重试」是整块 gallery 级 `_ImageLoadError(onRetry: _load)`（`note_image_gallery.dart:203-245`，按钮复用 `strings.authRetryLabel`），且它只在你手工点击时才发起。
- **无磁盘缓存**：进程重启后一切重来。

### 1.2 `lib/features/timeline/note_image_gallery.dart:299`（全屏查看器）

```dart
// note_image_gallery.dart:299-313
Image.network(
  widget.imageUrls[index],
  fit: BoxFit.contain,
  loadingBuilder: ..., // 白色 spinner
  errorBuilder: ...,   // Icons.broken_image 48
)
```

- 查看器全分辨率解码是**合理的**（用户要看细节），但这里没有 `cacheWidth` 上限、也没有 `InteractiveViewer` 的 `maxScale` 之外的尺寸约束，缩放到 4x 后 Flutter 仍按原始位图渲染；连拍浏览时 ImageCache 里留存的是整幅 1600px 解码缓存（每张 ~10 MB）。
- 无预加载（`precacheImage` 全仓 0 处），滑动到下一张才开始下载。

### 1.3 `lib/features/home/home_screen.dart:2416`（首页「最近」行 54dp 缩略图）

```dart
// home_screen.dart:2412-2422
child: SizedBox(
  width: 54,
  height: 54,
  child: entry.imageUrl != null
      ? Image.network(
          entry.imageUrl!,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => _RecentIcon(entry: entry, isDark: isDark),
        )
      : _RecentIcon(...),
),
```

- **54dp 缩略图 + 无 cacheWidth**：按 3x 屏幕计算只需 162px，实际解码 1600px，像素面积 **≈ 97 倍**浪费。
- **无 `loadingBuilder`**：加载期间该 54dp 位置是空白，随后「跳」出图片，是首页可感知的闪烁来源。
- 只有 `errorBuilder` 兜底（回落到图标），没有重试。
- URL 来源：`home_screen.dart:300-312`，`_firstImagePath(notes)` → `const NoteImageStorage().createSignedUrls(paths)`（`:305`），失败仅 `debugPrint('[Home] note image sign failed: $error')`；即首页每次进入都会为这条 54dp 缩略图**各发一次签名请求 + 一次原图下载**。

### 1.4 `lib/features/memories/memory_media.dart:149`（回忆横向缩略条）

```dart
// memory_media.dart:143-165
ListView.separated(
  scrollDirection: Axis.horizontal,
  itemCount: urls.length,
  itemBuilder: (context, index) => Image.network(
    urls[index],
    width: widget.height * 0.86,   // 默认 height 96 → 82.56dp
    height: widget.height,          // 96dp
    fit: BoxFit.cover,
    errorBuilder: ...,              // broken_image_outlined
  ),
),
```

- 展示 82.56×96dp，**无 cacheWidth**。
- **无 `loadingBuilder`**：单图加载期是空白，只有整条 strip 的首屏 spinner（`memory_media.dart:109-123`）。
- 无重试。

### 1.5 反面参照：`Image.memory` 侧

`lib/features/home/cover_carousel.dart:208`、`:242`、`lib/features/home/cover_album_sheet.dart:484`、`lib/features/home/cover_photo_picker.dart:131`、`lib/features/home/home_screen.dart:628`、`:1634`、`lib/features/settings/settings_screen.dart:470` 都走 `Image.memory`。这些同样**没有 `cacheWidth`**，但 bytes 已经由控制器/缓存限制在封面上传尺寸（1920 上限，见第 4 节），风险等级低于 `Image.network` 四处。其中 `cover_album_sheet.dart:462-494` 的 `_Thumb` 只有 56×42dp，是 `Image.memory` 侧最值得加 `cacheWidth` 的一处。

### 1.6 小结（问题①回答）

- 4 处 `Image.network` **全部**直连 Storage 原图，**全部**没有 `cacheWidth` / `cacheHeight`。
- 内存缓存：只有 Flutter 默认 `ImageCache`（100 MiB / 1000 条），且因 URL 每次重签而频繁失效（第 2 节）。
- 磁盘缓存：**`Image.network` 这条链路完全没有**。缓存只存在于封面链路（`cover_album_cache.dart` / `home_cover_cache.dart`），随记图片一张都没进磁盘。
- 占位：`note_image_gallery.dart:156-168` 有；`memory_media.dart:149`、`home_screen.dart:2416` 无。
- 错误重试：**全仓没有任何自动重试**。只有 `note_image_gallery.dart:203-245` 的整块手动重试。

---

## 2. 问题②：签名 URL 的生命周期

### 2.1 每次挂载都重新签名

```dart
// lib/features/timeline/note_image_gallery.dart:23-34
@override
void initState() { super.initState(); _load(); }

@override
void didUpdateWidget(covariant NoteImageGallery oldWidget) {
  super.didUpdateWidget(oldWidget);
  if (!listEquals(oldWidget.imagePaths, widget.imagePaths)) _load();
}
```

```dart
// note_image_gallery.dart:52-54
final urls = await const NoteImageStorage().createSignedUrls(widget.imagePaths);
```

- `didUpdateWidget` 用 `listEquals` 比较**路径列表内容**，内容不变就不重签——这一点是**正确且值得保留**的优化（`note_image_gallery.dart:29-34`）。
- 但 `initState` 无条件 `_load()`：**每次页面重建（切换 tab 回来、路由 pop 回来、热重启、页面重建 key 变化）都重新签名**。而签名结果不落任何地方（没有 `Map<String, SignedUrl>` 之类），因此「打开随记页 → 去首页 → 回随记页」= 又一轮 N 次签名请求。
- `lib/features/memories/memory_media.dart:71-82` 同构（`initState` → `_load`，`didUpdateWidget` 比较 paths + bucket）。

### 2.2 有效期管理：常量硬编码，且两套值不一致

| 用途 | 常量 | 位置 |
|---|---|---|
| note-images（随记） | `signedUrlExpirySeconds = 86400`（24h） | `lib/data/note_image_storage.dart:10` |
| couple-covers（回忆/相册） | `_expirySeconds = 3600`（1h） | `lib/features/memories/memory_media.dart:21` |

```dart
// lib/data/note_image_storage.dart:43-51
Future<List<String>> createSignedUrls(List<String> objectPaths) async {
  final results = await Future.wait(
    objectPaths.map((path) => _client.storage
        .from(bucket)
        .createSignedUrl(path, signedUrlExpirySeconds)),
  );
  return results;
}
```

```dart
// lib/features/memories/memory_media.dart:31-39
if (bucket == MemoryMediaBucket.noteImages) {
  return const NoteImageStorage().createSignedUrls(paths);          // 24h
}
final signed = await Supabase.instance.client.storage
    .from('couple-covers')
    .createSignedUrls(paths, _expirySeconds);                        // 1h
return signed.map((s) => s.signedUrl ?? '').where((u) => u.isNotEmpty).toList();
```

问题在于：
1. **同一个 resolver 内有效期不一致**（86400 vs 3600）。回忆页展示 1 小时后，滚动/重建拿到的 URL 已过期，`Image.network` 直接落到 `errorBuilder` 破图（`memory_media.dart:154-162`），而**代码里没有任何地方把 3600 与 UI 生命周期对齐**。
2. **没有「URL 是否还有效」的判断**：`_urls` 只存字符串，不存 `expiresAt`。所以无法做到「快过期就后台重签」，也无法做到「未过期就复用」。
3. **过期后无自动重签**：`Image.network` 对 400/403 只会调用 `errorBuilder`。`note_image_gallery.dart:169-175`、`:308-312`、`memory_media.dart:154-162`、`home_screen.dart:2419-2420` 四处都只是显示破图，**没有任何一处捕获错误、识别「URL 过期」并重新签名 + 重试**。

### 2.3 最被低估的后果：重签 = ImageCache 必然 miss

Flutter 的 `NetworkImage` 以 **图片 URL 字符串**作为内存缓存 key。Supabase 签名 URL 形如
`.../object/sign/note-images/<path>?token=<JWT>`，JWT 内含签发时间，所以**每次重签 URL 都变**。

结果：同一张图，这次挂载解码进 ImageCache 的是 `url_A`，下次挂载请求的是 `url_B`——
→ `ImageCache` 100% miss → **重新走一遍 HTTP 下载 + 解码**。
上传统一写入的 `cacheControl: '31536000'`（`note_image_storage.dart:37`、`lib/data/cover_album_repository.dart:89`、`lib/data/home_cover_repository.dart:78`）本意是让 CDN/HTTP 层长期缓存，但签名 URL 的 query 会参与缓存键判定，**不能指望它兜住重复下载**。这正是 `cached_network_image` 这类库要解决的问题，而本项目没有引入。

结论（问题②）：**签名 URL 生命周期完全无管理**——不缓存、不记 `expiresAt`、不预刷新、过期无重试；且它以「URL 变 → ImageCache 失效」的方式**放大了所有重复下载**。

---

## 3. 问题③：列表/网格的并发下载数、并发上限、可见项、滚动重复请求

### 3.1 并发上限：不存在

- 签名阶段：`note_image_storage.dart:43-51` 用 `Future.wait` 把 **N 个 `createSignedUrl` 一次性全部发出**，没有信号量、没有分片。
- 下载阶段：每个 `Image.network` 各自发起 HTTP，Flutter 不做全局下载限流（只限制解码缓存大小）。
- 因此「一个 gallery 有几张图 = 几个并发签名 + 几个并发下载」，而 gallery 的数量又不受控（见 3.2）。

### 3.2 关键放大：notes 页把 20 条随记全部 eager build

```dart
// lib/features/timeline/timeline_screen.dart:860-867
final body = PageAtmosphere(
  padding: const EdgeInsets.fromLTRB(18, 6, 18, 32),
  ...
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
```

```dart
// lib/shared/widgets/page_visual_language.dart:116
ListView(padding: padding, children: [child]),
```

```dart
// lib/features/timeline/timeline_screen.dart:1073（_buildNotesSection 内）
..._notes.map((note) => ... _NoteCard(note: NoteItemCopy(... imagePaths: note.imagePaths) ...)),
```

```dart
// lib/features/timeline/timeline_screen.dart:1911-1928（_NoteCard 内）
if (note.imagePaths.isNotEmpty) ... NoteImageGallery(imagePaths: note.imagePaths),
```

链条是：
`_pageSize = 20`（`timeline_screen.dart:58`，`_loadNotes` 取 20 条，`:385-432`）
→ `PageAtmosphere` 内是 **`ListView(children: [...])`（非 lazy）**，唯一 child 是一整棵 `Column`
→ `Column` 里 `_notes.map(...)` **eager 展开全部 20 条**（不是 lazy 列表）
→ 每条笔记挂一个 `NoteImageGallery`，各自在 `initState` 调 `createSignedUrls`
→ **首屏同时发起 20 个 gallery 的签名，单条最多 9 张（`note_media.dart:1` `maxNoteImages = 9`）**

**最坏并发 = 20 × 9 = 180 次 `createSignedUrl` + 180 次原图下载同时起飞**，且这 180 个 widget 中能看到的最多 3~6 条笔记。

### 3.3 可见项裁剪：完全没有

- 没有 `VisibilityDetector`、没有 `ListView.builder` 的懒构建、没有 `cacheExtent` 控制、没有 `precacheImage`。
- `GridView.builder(shrinkWrap: true, physics: NeverScrollableScrollPhysics())`（`note_image_gallery.dart:119-131`）虽然是 builder 形态，但 `shrinkWrap` + 不可滚动意味着**它必须在首帧就测量并构建出全部子项**，等于没有分页收益。

### 3.4 滚动时是否重复请求？

- **同一个 gallery 内滚动不重复请求**：URL 存在 `_urls` state 里，`didUpdateWidget` 的 `listEquals` 也拦住了重签（`note_image_gallery.dart:29-34`）。这一层是干净的。
- **但「离开页面再回来」必然全量重签**（见 2.1）。
- `Realtime` 更新导致的 `setState` 重建：`_NoteCard` 重建 → `NoteImageGallery` 的 `imagePaths` 若是**新 list 且内容相同**，`listEquals` 为 true → 不重签 ✅；若笔记内容变化（`imagePaths` 变了）→ 该 gallery 重签（合理）。
- 另有一处真实的重复 IO：`cover_album_sheet.dart:443-445` 的 `_PendingRow` **每次 build 都新建 `album.pendingBytes(task)`**，与 `cover_carousel.dart:38`、`:125-130` 用 `Map<String, Future<Uint8List?>>` 去重的正确做法不一致，滚动/重建就会重复读磁盘。

### 3.5 内存量级估算

- 上传侧上限 1600×1600（`lib/features/timeline/write_note_dialog.dart:59-62`）。
- 单张 1600×1600 RGBA 解码 ≈ 1600×1600×4 = **10.24 MB**。
- Flutter 默认 `ImageCache` 上限 100 MiB / 1000 条 → 约 **10 张 1600px 图就把缓存打满**，之后进入「解码 → 淘汰 → 再解码」的抖动。
- 首屏 180 个请求中即使只有 20 张成功解码进入缓存，也已经 **~200 MB** 的瞬时占用候选（实际会被 ImageCache 上限截断，代价是持续重解码 = 掉帧）。
- 对比：如果按 3 列网格（~110dp@3x=330px）解码，单张约 **0.44 MB**，缩小 **≈23 倍**；对待 54dp 缩略图（162px）则约 **0.1 MB**，缩小 **≈97 倍**。

---

## 4. 问题④：上传链路是否压缩？

结论：**有压缩，但压缩全部发生在 `image_picker` 的入参上，服务层零处理**。

| 入口 | 参数 | 位置 |
|---|---|---|
| 随记多图 | `pickMultiImage(maxWidth: 1600, maxHeight: 1600, imageQuality: 85)` | `lib/features/timeline/write_note_dialog.dart:59-62` |
| 相册单图（回忆页「加入相册」） | `pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 85)` — **漏 `maxHeight`** | `lib/features/memories/bucket_photo_service.dart:31-35` |
| 封面单图 | `pickImage(maxWidth: 1920, maxHeight: 1920, imageQuality: 90, requestFullMetadata: false)` + `cropCoverBytes` 端上裁 4:3 | `lib/features/home/cover_photo_picker.dart:12-18` |
| 封面多图 | `pickMultiImage(同参数, limit: limit)` | `lib/features/home/cover_photo_picker.dart:42-48` |

服务层（上传实现）**不再压缩、不再校验尺寸**：

```dart
// lib/data/note_image_storage.dart:14-41（摘要）
final bytes = await file.readAsBytes();
await _client.storage.from(bucket).uploadBinary(
  objectPath, bytes,
  fileOptions: FileOptions(contentType: ..., cacheControl: '31536000'),
);
```

`lib/data/cover_album_repository.dart:82-91`、`lib/data/home_cover_repository.dart:71-80` 同样是裸 bytes + `cacheControl: '31536000'`。

风险点：
- **`maxHeight` 漏写在 `bucket_photo_service.dart:31-35`**：`image_picker` 的 `maxWidth`/`maxHeight` 是独立生效的，只给 `maxWidth: 1600` 时，一张 1200×4000 的竖长图会保持 4000 高度（`maxWidth` 不触发），单边可达 4000px → 解码 ≈ **64 MB**。
- `imageQuality` 在 Android 上仅对 JPEG 生效（iOS 侧对 HEIC 转码行为不同），PNG/无透明通道的图可能完全不重编码。服务层没有兜底的 re-encode，等于把最终尺寸完全外包给插件。
- 通过 `imageQuality: 85` 的压缩率通常在 60%–80%，1600px 的 JPEG 大致 300–600 KB；180 张并发下载就是 **50–100 MB 流量**，这正是第 3 节并发问题的代价放大。

---

## 5. 问题⑤：既有 `cover_album_cache` / `home_cover_cache` 的实现方式，以及能否抽通用图片缓存服务

### 5.1 现状对比

| 维度 | `cover_album_cache.dart`（340 行） | `home_cover_cache.dart`（433 行） |
|---|---|---|
| 抽象接口 | `CoverAlbumCache`（`:28-62`）：`readPhoto` / `writePhoto` / `retainPhotos` / `writeAlbumContext` / `readAlbumContext` / `purgeSpace` / `purgeAll` | `HomeCoverCache`（`:29-62`）：`read` / `readLatest` / `write` / `purgeSpace` / `writeContext` / `readContext` / `clearContext` / `retainSpace` / `purgeAll` |
| 内存实现 | `MemoryCoverAlbumCache`（`:64-129`）`Map<String, Map<String, Uint8List>>` | `MemoryHomeCoverCache`（`:341-433`）`Map<String, Uint8List>` |
| 磁盘目录 | `getApplicationSupportDirectory()/cover_albums`（`:138-141`），space 子目录（`:172-175`） | `getApplicationSupportDirectory()/home_covers`（`:73-76`） |
| 原子写 | temp + rename（`:157-170`，注释明确「Realtime 读者不能看到半张图」） | temp + rename（`:92-104`） |
| 完整性校验 | `isCompleteCoverImage(bytes)`（`:191`） | `isCompleteCoverImage`（`:149`） |
| 淘汰策略 | `retainPhotos` 删不在 keep 集的 `*.img`（`:222-247`） | `_pruneOlderVersions` 只保留当前 version（`:182-221`）—— **全仓唯一真正的版本化淘汰** |
| 兜底读取 | `readAlbumContext` 取上下文 | `readLatest` 扫目录取最大 version（`:157-179`） |
| 归属守卫 | `album_context.json` 带 `owner_id`/`space_id`（`:250-315`） | `cover_context.json` 带 owner（`:248-292`） |
| 清理 | `purgeSpace` / `purgeAll` 递归删除 | `purgeSpace` / `purgeAll`（`:323-338`） |
| **共同缺口** | 无内存 LRU、无总字节上限、无 TTL、**无签名 URL 缓存**、**无解码尺寸（cacheWidth）概念**、两文件重复约 120 行 | 同左 |

补充上下文：
- 两者都只服务「封面」这一条链路，且封面走的是 `storage.from(bucket).download(path)`（`cover_album_repository.dart:163-169`、`home_cover_repository.dart:129-135`）——**鉴权下载，不经过签名 URL**，所以它们「恰好」绕开了签名 URL 失效问题；这也解释了为什么封面链路稳、随记链路脆。
- 仓库已有的抽象范式参照：`lib/data/local_snapshot_cache.dart:48-70`（`abstract class LocalSnapshotCache` + `SharedPreferencesSnapshotCache` + `MemorySnapshotCache`，`clearSpace`/`clearUser` 作用域清理）。新增缓存服务照这个形状写，就能和现有代码风格一致。

### 5.2 结论：可以抽，而且应该抽

**可以抽成一个通用图片缓存服务**，理由是三项能力已经被两个实现分别验证过，只是没有被共享：

1. **字节级磁盘缓存 + 原子写 + 完整性校验**（两家都有，代码近乎复制）；
2. **版本/作用域淘汰**（`home_cover_cache` 的 `_pruneOlderVersions` + `retainSpace` 已经证明可行）；
3. **owner/space 守卫**（两家都有，且是隐私红线，抽出来后反而更难漏）。

需要**新增**而不是抽象的能力：
- 内存 LRU 与总字节上限（两家都没有，`MemoryCoverAlbumCache` 是无限增长——相册 12 张封面原图驻留内存，虽然数量有限但不是设计出来的）；
- 签名 URL 缓存 + `expiresAt` + 预刷新；
- 并发信号量；
- 解码尺寸（`cacheWidth`）——这一项不属于缓存层，属于**渲染层**，要在 widget 侧解决。

### 5.3 可落地设计（零新依赖）

分三层，都不引入 pub 包：**`MediaCache`（数据层服务）** / **`SignedUrlCache`（签名 URL 层）** / **`CachedStorageImage`（渲染层 widget）**。

#### 5.3.1 签名 URL 缓存

```dart
// 新增 lib/data/signed_url_cache.dart
@immutable
class SignedMediaUrl {
  const SignedMediaUrl({required this.url, required this.expiresAt});
  final String url;
  final DateTime expiresAt;

  /// 留出足够的余量，避免「请求发出时还有效、到达时已过期」。
  static const Duration refreshSkew = Duration(minutes: 10);
  bool get isUsable => url.isNotEmpty && DateTime.now().isBefore(expiresAt.subtract(refreshSkew));
}

class SignedUrlCache {
  SignedUrlCache({
    required SupabaseClient client,
    required Duration ttl,
    int maxConcurrentSigns = 4,
  });

  final Map<String, SignedMediaUrl> _byKey = <String, SignedMediaUrl>{}; // key = '$bucket/$path'

  /// 命中未过期则复用，否则重签；签名请求走信号量，避免 N 图 N 请求同时起飞。
  Future<List<String>> resolve({
    required String bucket,
    required List<String> objectPaths,
  });

  /// 单张失效（收到 403/400 时调用），下次 resolve 会重签。
  void invalidate({required String bucket, required String objectPath});

  void clear() => _byKey.clear();
}
```

伪实现要点：

```
Future<List<String>> resolve({bucket, objectPaths}) async {
  final now = DateTime.now();
  final out = List<String>.filled(objectPaths.length, '');
  final missing = <int>[];
  for (i, path) in objectPaths:
     final hit = _byKey['$bucket/$path'];
     if (hit != null && hit.isUsable) out[i] = hit.url; else missing.add(i);
  // 剩下的走信号量并发签名，每签完一个立刻写入 _byKey，供下一次挂载复用
  await Future.wait([...])  // 由 _Semaphore(4) 包裹
  return out;
}
```

TTL 取值建议：**统一 86400（24h）**，并把 `memory_media.dart:21` 的 3600 改掉（见 5.4 插入点 4）。24h 足以覆盖一次 App 会话；`refreshSkew = 10min` 覆盖边界。

#### 5.3.2 内存 LRU + 磁盘文件缓存

```dart
// 新增 lib/data/media_cache.dart

/// 稳定性无关的字节缓存：key 用 'bucket/objectPath'（不含签名 token），
/// 所以重签不会让磁盘缓存失效。
abstract class MediaBytesStore {
  Future<Uint8List?> read({required String bucket, required String objectPath});
  Future<void> write({required String bucket, required String objectPath, required Uint8List bytes});
  Future<void> retain({required String bucket, required Set<String> keepObjectPaths});
  Future<void> purgeBucket(String bucket);
  Future<void> purgeAll();
}

/// LinkedHashMap 实现的 LRU；超 maxBytes 从最久未用开始淘汰。
class MemoryLruMediaStore implements MediaBytesStore {
  MemoryLruMediaStore({this.maxBytes = 32 * 1024 * 1024, this.maxEntries = 120});
  final int maxBytes;
  final int maxEntries;
  int _bytes = 0;
  final LinkedHashMap<String, Uint8List> _entries = LinkedHashMap<String, Uint8List>();
  // read() 命中时 remove+reinsert 保证 LRU 顺序
}

/// 复用 FileCoverAlbumCache / FileHomeCoverCache 已验证的做法：
/// getApplicationSupportDirectory()/<dir>/<bucket>/<sanitizedPath>，
/// 写 temp + rename 原子落盘，读时用 isCompleteCoverImage 校验。
class FileMediaBytesStore implements MediaBytesStore {
  FileMediaBytesStore({
    required String directoryName,          // 例如 'media_cache'
    this.maxTotalBytes = 200 * 1024 * 1024,
    bool Function(Uint8List)? isComplete,   // 默认 isCompleteCoverImage
  });
  // write 后按 mtime 做一次后台 _pruneToBudget()（超预算删最旧）
  // retain() 供「相册只剩 N 张」时回收，语义对齐 cover_album_cache.retainPhotos
}
```

#### 5.3.3 统一门面（内部持有信号量）

```dart
// 并发信号量（无 pool/rxdart 依赖，约 30 行）
class Semaphore {
  Semaphore(this.max);
  final int max;
  int _active = 0;
  final Queue<Completer<void>> _waiters = Queue<Completer<void>>();

  Future<T> run<T>(Future<T> Function() task) async {
    await _acquire();
    try {
      return await task();
    } finally {
      _release();
    }
  }
}

class MediaCache {
  MediaCache({
    required MediaBytesStore memory,
    required MediaBytesStore disk,
    required SignedUrlCache signedUrls,
    int maxConcurrentDownloads = 3,   // 手机端建议 3
  });

  /// 主入口：返回可直接交给 Image.memory 的字节。
  /// 顺序：内存 LRU → 磁盘 → 签名 URL + HTTP(信号量) → 回写磁盘与内存。
  Future<Uint8List?> bytes({
    required String bucket,
    required String objectPath,
    bool forceRefresh = false,
  });

  /// 列表场景：批量取，内部仍受同一个信号量约束，天然限流。
  Future<List<Uint8List?>> bytesAll({
    required String bucket,
    required List<String> objectPaths,
  });

  /// URL 过期/403 时调用：丢弃该 key 的签名与字节，下次重建。
  Future<void> invalidate({required String bucket, required String objectPath});

  /// 解绑/切换空间：对齐 LocalSnapshotCache.clearSpace 的语义。
  Future<void> purgeSpace(String spaceId);

  /// 主动释放 Flutter 解码缓存（切账号时必须调，否则会串号显示上一对情侣的图）。
  void clearDecodedCache() {
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
  }
}
```

> 注意：`clearDecodedCache()` 是**隐私级**要求，不属于优化。现有代码在切空间时只清字节缓存而不清 `ImageCache`，`Image.network` 用 URL 做 key 恰好避免了跨账号串图；一旦改成 `Image.memory`（key 为 `MemoryImage` 的 bytes 哈希）就必须显式清 `PaintingBinding.instance.imageCache`。

#### 5.3.4 渲染层 widget（解决 cacheWidth）

```dart
// 新增 lib/shared/widgets/cached_storage_image.dart
class CachedStorageImage extends StatefulWidget {
  const CachedStorageImage({
    super.key,
    required this.bucket,
    required this.objectPath,
    required this.logicalWidth,     // 必填：用 LayoutBuilder 的实际约束传进来
    required this.aspectRatio,
    this.fit = BoxFit.cover,
    this.placeholder,
    this.errorBuilder,
  });
}

/// 把逻辑尺寸换算成物理解码尺寸；这是全仓缺失的那一行。
int decodePixels(BuildContext context, double logical) =>
    (logical * MediaQuery.devicePixelRatioOf(context)).round();
```

渲染核心（关键就是 `cacheWidth` 这一行）：

```dart
final bytes = snapshot.data;
if (bytes == null) return widget.placeholder ?? const SizedBox.shrink();
return Image.memory(
  bytes,
  cacheWidth: decodePixels(context, widget.logicalWidth),
  fit: widget.fit,
  gaplessPlayback: true,          // 与 cover_carousel.dart:208 保持一致，避免闪烁
  errorBuilder: (c, e, s) => widget.errorBuilder?.call(c, e, s) ?? const SizedBox.shrink(),
);
```

#### 5.3.5 最小改动版（不改架构，一天内可上）

如果只想先止血，不动数据层，四处 `Image.network` 各加一层 `ResizeImage` 即可拿到大部分收益（修好 P0 #1，但不修 P0 #2/#3）：

```dart
Image(
  image: ResizeImage.resizeIfNeeded(
    decodePixels(context, 54),   // 目标物理宽
    decodePixels(context, 54),   // 目标物理高
    NetworkImage(url),
  ),
  fit: BoxFit.cover,
  errorBuilder: ...,
)
```

### 5.4 插入点清单（file:line）

| # | 文件:行 | 现状 | 改成 |
|---|---|---|---|
| 1 | `lib/data/note_image_storage.dart:43-51` | `Future.wait` 裸并发签名，结果不缓存 | 委托 `SignedUrlCache.resolve(...)`，`Future.wait` 外层套 `Semaphore(4)` |
| 2 | `lib/data/note_image_storage.dart:10` | `signedUrlExpirySeconds = 86400` | 保留为全局默认（24h），供 `memory_media.dart` 复用 |
| 3 | `lib/features/timeline/note_image_gallery.dart:52` | `const NoteImageStorage().createSignedUrls(...)` | `_mediaCache.bytesAll(bucket: 'note-images', objectPaths: widget.imagePaths)`，并换成 `Image.memory` + `cacheWidth` |
| 4 | `lib/features/timeline/note_image_gallery.dart:153` | `Image.network(url, fit: cover, ...)` 无 `cacheWidth` | `CachedStorageImage(logicalWidth: gridTileWidth, ...)` 或最小改动版 `ResizeImage` |
| 5 | `lib/features/timeline/note_image_gallery.dart:299` | 查看器全分辨率 | 加 `cacheWidth: decodePixels(context, MediaQuery.sizeOf(context).width)`；`precacheImage` 预取 `index+1` |
| 6 | `lib/features/memories/memory_media.dart:21` | `_expirySeconds = 3600`，与 24h 冲突 | 改引用 `NoteImageStorage.signedUrlExpirySeconds`（或统一到一个 `MediaTtl` 常量） |
| 7 | `lib/features/memories/memory_media.dart:33-35` | `createSignedUrls(paths, _expirySeconds)` | 走 `SignedUrlCache`，bucket 参数化 |
| 8 | `lib/features/memories/memory_media.dart:149` | `Image.network` 无 `cacheWidth` | `CachedStorageImage(logicalWidth: widget.height * 0.86, ...)` |
| 9 | `lib/features/home/home_screen.dart:2416` | 54dp 缩略图解码 1600px | `ResizeImage.resizeIfNeeded(decodePixels(context, 54), ...)`；补 `loadingBuilder` |
| 10 | `lib/features/home/home_screen.dart:305` | 首页每次进入重签 | 走同一个 `SignedUrlCache`（首页与随记页共享签名结果） |
| 11 | `lib/shared/widgets/page_visual_language.dart:116` | `ListView(children: [child])` 非 lazy | 增加可选 `slivers` 参数，让 `timeline_screen` 用 `SliverList.builder` 承载 `_NoteCard` |
| 12 | `lib/features/timeline/timeline_screen.dart:1073` | `..._notes.map(...)` eager | 随 11 改为 `SliverList.builder(itemCount: _notes.length)`；或先给 `_NoteCard` 加 `VisibilityDetector` 式懒加载（需新依赖，不推荐） |
| 13 | `lib/data/cover_album_cache.dart:131-340`、`lib/data/home_cover_cache.dart:64-339` | 两份 ~120 行重复的原子写/目录解析 | 抽 `FileMediaBytesStore`，两者改为薄委托（保留各自 `retain*`/`*_context.json` 语义） |
| 14 | `lib/features/home/cover_album_controller.dart:144-147` | `for-await` 串行下载 | `Future.wait` + `Semaphore(3)`，冷启动约省 2/3 时间 |
| 15 | `lib/features/home/cover_album_sheet.dart:443-445` | 每 build 新建 `pendingBytes` Future | 复刻 `cover_carousel.dart:38` 的 `Map<String, Future<Uint8List?>>` 去重 |
| 16 | `lib/features/memories/bucket_photo_service.dart:31-35` | 漏 `maxHeight` | 补 `maxHeight: 1600` |

### 5.5 建议的落地顺序（按投入产出比）

1. **一天内**：插入点 4、8、9（三处 `cacheWidth`）→ 立刻消掉最大的解码浪费；再补 8 的 `loadingBuilder`。
2. **第 2–3 天**：插入点 1、3、6、7、10（`SignedUrlCache` + `MediaCache`）→ 消掉重签导致的重复下载与 180 并发。
3. **第 4–5 天**：插入点 11、12（lazy 列表）→ 消掉「不可见项也在下载」。
4. **随后**：插入点 13（合并两份封面缓存）、14、15、16。

### 5.6 验证方法（改完怎么证明有效）

- **请求数**：DevTools Network 面板过滤 `object/sign` 与 `object/` ，记录「冷启动进入随记页」的请求总数；目标：从最坏 180 降到 ≤ 可见项数 × 1 + 一次批量签名。
- **内存**：DevTools Memory → 观察 `ImageCache` 的 `currentSizeBytes`；目标：稳定的 20 条随记页面 < 40 MB（现状可轻易触顶默认 100 MiB）。
- **帧率**：Flutter DevTools Performance，滚动随记页记录 `FrameTiming`；重点看 raster 线程的 jank 是否随首屏解码消失。
- **回归红线**：`flutter test` / `flutter analyze` 必须与改动前一致（本次审计未改动任何源码，当前基线即 HEAD + 仓库已有的 48 个未提交改动）。

---

## 附录 A：取证命令（可复现）

```bash
cd /f/Between-Us
grep -rn "Image.network(" lib
grep -rn "CachedNetworkImage\|getPublicUrl\|cacheWidth\|cacheHeight\|precacheImage" lib
grep -rn "createSignedUrl" lib
grep -rn "Image.memory" lib
grep -rn "pickMultiImage\|pickImage(" lib
grep -n "cached_network_image\|flutter_cache_manager\|rxdart" pubspec.yaml
```

结果：`Image.network(` 4 处；`CachedNetworkImage`/`getPublicUrl`/`cacheWidth`/`cacheHeight`/`precacheImage` 各 **0** 处；`createSignedUrl` 在 4 个文件共 11 处；`pubspec.yaml` 上述三个包 **0** 命中。

## 附录 B：未覆盖 / 存疑

1. **服务端**：Supabase Storage 的 CDN 是否把签名 URL 的 query 纳入缓存键，本审计只能从客户端代码推断（结论措辞已保守处理：「不能依赖」）。若确认 CDN 对同 object 命中，则第 2.3 节的重复下载在 HTTP 层会被削弱，但 `ImageCache` 的 miss 与解码重做依然成立。
2. **未覆盖平台**：iOS/Android 的 `imageQuality` 对 HEIC/PNG 行为不同，未在设备上实测；第 4 节的「服务层无 re-encode」结论是代码级结论，不依赖实测。
3. **`settings_screen.dart:470`**：`Image.memory(controller.homeCoverBytes!)` 用于 16:9 预览，无 `cacheWidth`，但 bytes 已受封面上传尺寸约束，未单列问题。
4. 本次审计**只读**：未运行 `flutter test` / `flutter analyze` / 未启动模拟器，所有结论均来自源码静态阅读；仓库中已有的 48 个未提交改动未被触碰。

---

## 实现记录（图片性能最小修复集）

> 落地范围：5.4 节 16 个插入点中实现 10 个（#1–#9、#11），跳过 6 个（#10、#12–#16，理由见下）。全程未新增任何第三方依赖（未引入 `cached_network_image` / `flutter_cache_manager` / `rxdart`），签名 URL 仍为私有短过期，未引入任何公有 URL。

### 新建文件

| 文件 | 一行理由 |
| --- | --- |
| `lib/data/signed_url_cache.dart` | `SignedMediaUrl{url, expiresAt}` + 以 `bucket/objectPath` 为 key 的内存缓存；`refreshSkew = 10min`、`kSignedMediaUrlTtlSeconds = 86400`（全库唯一 24h 来源）；`resolveOne` 对同一 path single-flight（并发 caller 共享一次 `createSignedUrl`），`resolveUrls` 保序批解析且失败抛出（不静默过滤，避免路径与缩略图错位），另有 `invalidate/clear`；signer 可注入以便无网络单测。 |
| `lib/data/media_cache.dart` | `Semaphore(n)`（默认 3 路）+ `MediaCache.bytes()`：内存 LRU（32MB / 120 条）→ 磁盘（`getApplicationSupportDirectory()/media_cache`，200MB，temp+rename 原子写、读时完整性校验、写后后台按 mtime `pruneToBudget`）→ 受限并发下载；另有 `bytesAll`、`invalidate`、`purgeSpace`（按 spaceId 前缀）、`purgeAll`、`clearDecodedCache()`（清 `PaintingBinding.instance.imageCache`，切账号必须调用）。下载用 `dart:io HttpClient`，不引入 `package:http`。 |
| `lib/shared/widgets/cached_storage_image.dart` | `CachedStorageImage(bucket:, objectPath:, logicalWidth:)`：`SignedUrlCache` 取签名 → `MediaCache` 取字节 → `Image.memory`，`cacheWidth/cacheHeight = decodePixels(...)`（= `(logical * devicePixelRatio).round()`）；带 loading 占位与错误占位；首次失败会 invalidate 签名+字节并重试一次，再失败才交给 `errorBuilder`。顶层 `decodePixels()` 亦被首页缩略图复用。 |
| `test/signed_url_cache_test.dart` | 覆盖 single-flight（并发 6 次只签名 1 次）、skew 内重签、24h TTL、invalidate/clear、批量保序与并发签名上界；全部 fake，无网络。 |
| `test/media_cache_test.dart` | 覆盖内存 LRU 淘汰顺序与单条超预算不缓存、信号量并发上界与异常释放、磁盘冷启动回填 0 下载、invalidate/forceRefresh、purgeSpace/purgeAll、`FileMediaBytesStore` 原子写与预算 prune；fake fetcher + 临时目录，无网络。 |

### 修改文件

| 文件 | 一行理由 |
| --- | --- |
| `lib/data/note_image_storage.dart` | `createSignedUrls` 委托 `SignedUrlCache.shared.resolveUrls`——首页/随记/回忆全部经此入口，一处改动即获得 single-flight（#1）；`signedUrlExpirySeconds` 改引 `kSignedMediaUrlTtlSeconds`，全库 TTL 统一 24h（#2）。 |
| `lib/features/timeline/note_image_gallery.dart` | 九宫格缩略图改 `CachedStorageImage`（字节走 `MediaCache`：有界并发 + 磁盘缓存 + `cacheWidth`，#4）；查看器改 `ResizeImage.resizeIfNeeded(size*dpr, ...)` 并对相邻页 `precacheImage`（#5）；`_ImageLoadError` 重试保留。 |
| `lib/features/memories/memory_media.dart` | `_expirySeconds` 由 1h 改 `kSignedMediaUrlTtl`（#6）；`couple-covers` 改走 `SignedUrlCache.shared`（#7，顺带修掉过滤空 signedUrl 造成的缩略图错位）；横向缩略条改 `ResizeImage.resizeIfNeeded` + `loadingBuilder` + 错误时一次重签重试（#8）。`MemoryMediaResolver` 抽象未改动，避免破坏 `test/memories_test.dart` 的 fake。 |
| `lib/features/home/home_screen.dart` | 仅 54×54 最近随记缩略图（约 `2416` 行）改 `Image(image: ResizeImage.resizeIfNeeded(decodePixels(context, 54), ...))` + `loadingBuilder`（#9）；该文件其余部分一律未动。 |
| `lib/shared/widgets/page_visual_language.dart` | `PageAtmosphere` 第 116 行 `ListView(children: [child])` 改 `ListView.builder(itemCount: 1, ...)`：视觉等价，但页面主体不再 eager 构建（#11）。 |

### SKIPPED（故意未做）

- **#10 `home_screen.dart:305` 走共享 `SignedUrlCache`**：本任务限定该文件只改缩略图一处；且 `_firstImagePath` 已经调用 `NoteImageStorage().createSignedUrls`，已间接获得 single-flight 与 24h TTL，单独改动收益小、与另一 agent 的并发编辑冲突风险高。
- **#12 `timeline_screen.dart:1073` eager `_notes.map(...)`**：该文件在硬约束禁止修改清单内（另一 agent 正在改 timeline 接线）。
- **#13 合并 `cover_album_cache.dart` / `home_cover_cache.dart`**：架构合并，不在图片加载性能最小修复集内，且会触碰首页封面链路。
- **#14 `cover_album_controller.dart:144-147` 串行下载改 `Future.wait` + `Semaphore`**：封面链路不在本次允许改动的文件集合内。
- **#15 `cover_album_sheet.dart:443-445` 每 build 重建 `pendingBytes` Future**：同上，封面链路。
- **#16 `bucket_photo_service.dart:31-35` 补 `maxHeight`**：同上；且属上传侧（存储成本）而非渲染侧。

### 验证

- `flutter analyze`（全仓库）：`No issues found!`
- `flutter test test/signed_url_cache_test.dart test/media_cache_test.dart`：`All tests passed!`（31 个用例，全部 fake / 无网络）。
- 按任务划分未运行全量测试与 build（集成由另一 agent 负责），也未在真机核对 DevTools 内存与 Network 面板。
