# 烁悦纪 0.3.8 → 0.3.9 图片变形修复与全局图片显示规范统一

日期：2026-11-02
版本：`0.3.9+4019`
范围：Flutter 客户端图片解码/显示链路；未改生产 Supabase 数据、未执行任何迁移、未提交 Git。

---

## 一、真实根因（实证，非推测）

**结论：不是 `BoxFit` 用错，而是同一张图在两处以上同时给了两个解码维度。**

`flutter_test` 里用真实解码器复现（`160×90` 源图，`ui.instantiateImageCodec`）：

| 参数 | 解出尺寸 | 说明 |
| --- | --- | --- |
| `targetWidth: 64` | `64×36` | 单轴缩放，比例保持 |
| `targetWidth: 64, targetHeight: 64` | `64×64` | 引擎按给定盒缩放，**忽略原始宽高比** |

即：只要 `cacheWidth` 与 `cacheHeight` 同时传入（或 `ResizeImage.resizeIfNeeded(w, h, ...)` 两个参数都非空），解码产物就是被拉扁的正方形位图；外层 `BoxFit.cover/contain` 只能裁剪/包含一个**已经变形**的位图，所以看起来「拉伸」。

0.3.8 的 local-first 图片优化正是把多个 `Image.network(fit: cover)` 换成了带双维度的缓存组件，命中点如下：

| 位置 | 0.3.8 的写法 | 后果 |
| --- | --- | --- |
| `lib/shared/widgets/cached_storage_image.dart` | `Image.memory(..., cacheWidth: w, cacheHeight: h)` | 九宫格里的非正方形照片被拉成正方形 |
| `lib/features/timeline/note_image_gallery.dart` 查看器 | `ResizeImage.resizeIfNeeded(w, h, NetworkImage(...))` | 全屏原图被压成容器比例 |
| `lib/features/home/home_screen.dart` 最近条目 | `ResizeImage.resizeIfNeeded(decodePixels(54), decodePixels(54), ...)` | 54×54 缩略图变形 |
| `lib/features/memories/memory_media.dart` `_provider` | 双维度 | 回忆横条图片变形 |
| 其余封面/头像/计划图调用点 | 双维度 | 同类变形 |

排除项：`BoxFit.cover` / `contain` 在全仓的用法本身正确；显示容器尺寸未变；磁盘缓存内容未变（见第三节）。

---

## 二、统一组件设计

新增 `lib/shared/widgets/storage_image_spec.dart`，把「用途 → 显示参数」收敛为唯一来源：

| Role | BoxFit | 圆角 | 解码策略 |
| --- | --- | --- | --- |
| `thumbnail` | cover | 12 | `fitWidth`（依宽度单轴） |
| `grid` | cover | 12 | `fitWidth` |
| `cover` | cover | 无 | `fitWidth` |
| `avatar` | cover | 999（圆形） | `fitWidth` |
| `viewer` | contain | 无 | `zoomedLongestEdge`（长边 2×，上限 `kMaxZoomDecodeEdge = 2048`） |

- `decodePixels(context, logical)`：`logical × devicePixelRatio`，把 dp 换成物理像素。
- `decodeTargetPixels(context, size, policy)`：**永远只返回一个维度**，另一个交给解码器按比例推导；宽/高无法测量时退化到另一轴。
- 所有「圆角、占位、失败、重试、签名刷新、缓存键、内存释放」都在组件层，页面不再各写一套。

`lib/shared/widgets/cached_storage_image.dart` 重写：

- `CachedStorageImage({bucket, objectPath, role, spec, logicalWidth, logicalHeight, fit, alignment, ...})`：签名 URL → 缓存字节 → `Image.memory(..., cacheWidth: decodeTargetPixels(...))`，**不传 `cacheHeight`**；`LayoutBuilder` 量测可用空间；按 `spec.borderRadius` 自动 `ClipRRect`；占位符/失败重试（失败先失效签名与字节缓存再重试一次）；代际号防旧图覆盖新图。
- `SignedStorageImage({url, role, ...})`：给只有签名 URL 的调用点用，同样单轴解码，避免把整张网络图片拉进内存。

---

## 三、缓存兼容性与隔离

保留 0.3.8 已实现且被验证过的能力：`SignedUrlCache`、`MediaCache`、内存 LRU、磁盘缓存、并发下载/签名限流、失败重试、预取。**磁盘仍然保存原始字节**，缩略图只影响内存解码尺寸，不改写 Storage 里的原图。

新增按「账号 + 情侣空间」的缓存隔离（补齐此前未完成项）：

- 键格式 `mediaCacheKey(bucket, path, {scope}) = '<scope>/<bucket>/<path>'`。
- `scope` 由 `AppController._syncMediaCacheScope()` 统一维护：登录后 `u:<profileId>`，进入空间 `u:<profileId>/s:<spaceId>`，退出/切换空间时更新。
- `MediaCache.setScope(next)`：清解码缓存，并**定向 purge 旧 scope 前缀**（不是 `purgeAll`，避免无关用户数据被连带清空）。
- `SignedUrlCache.setScope(next)`：切换即 `clear()`，旧账号/旧空间的签名 URL 不会复用。
- 签名 URL 采用 10 分钟提前续签（`SignedMediaUrl.refreshSkew`），避免下载中途过期。

数据安全语义：权限撤销（退出空间/换账号）后，旧 scope 的字节与签名都不会再被读到；真实原图不受 UI 尺寸影响。

---

## 四、各页面改动清单

新增：

- `lib/shared/widgets/storage_image_spec.dart`（显示规范单一来源）
- `test/storage_image_spec_test.dart`（17 项自动化测试）

重写 / 修改：

| 文件 | 改动 |
| --- | --- |
| `lib/shared/widgets/cached_storage_image.dart` | 单轴解码 + role/spec + 圆角/占位/重试；新增 `SignedStorageImage` |
| `lib/data/media_cache.dart` | scope 化缓存键、`setScope` 定向清理旧前缀 |
| `lib/data/signed_url_cache.dart` | scope 化签名键、`setScope` 清空 |
| `lib/app/app_controller.dart` | `_syncMediaCacheScope()` 与 4 个触发点（空间变更、profile 加载、登出、调试同步） |
| `lib/features/timeline/note_image_gallery.dart` | 九宫格 `grid`；查看器 `viewer`（contain，原图）；预取改单轴 |
| `lib/features/home/home_screen.dart` | 最近条目缩略图 `thumbnail`；Hero 与封面弹层改单轴 `cacheWidth` |
| `lib/features/home/cover_carousel.dart` | 两处改单轴 `decodePixels(屏幕宽)` |
| `lib/features/home/cover_album_sheet.dart` | 56dp 缩略图改单轴 |
| `lib/features/home/cover_photo_picker.dart` | 改单轴（保留缩放与焦点参数） |
| `lib/features/settings/settings_screen.dart` | 我的空间封面预览改单轴 |
| `lib/features/memories/memory_media.dart` | `_provider` 改 `resizeIfNeeded(width, null, ...)` |
| `pubspec.yaml` | `0.3.8+4018` → `0.3.9+4019` |

UI 结构、间距、圆角、动画、Hero 布局、页面高度均未改。

全仓不变量（由测试守护）：

- `grep -rn cacheHeight lib/` → **0 命中**；
- 所有 `ResizeImage.resizeIfNeeded(` 的第二参数恒为 `null`。

---

## 五、测试结果（真实执行，未伪造）

新增 `test/storage_image_spec_test.dart`（650 行，17 项，`flutter test test/storage_image_spec_test.dart` → `00:01 +17: All tests passed!`）：

1. 显示契约：五个角色的 `BoxFit`/圆角；DPR 换算 `100@3 → 300`；单轴目标值与 2048 上限。
2. 比例回归：16:9 单轴 `64 → 64×36`；**双轴 `64/64 → 64×64`（复现 0.3.8 缺陷，防止回退）**；9:16 保持竖比；1:1 保持正方。
3. 实际渲染：混合 3 图九宫格渲染出 3 个 `RawImage`，位图比例分别为 16:9 / 9:16 / 1:1，`fit = cover`，每张只下载一次；查看器 `contain` 且竖图仍竖；签名首次失败内部重试后恢复、不显示错误 UI。
4. 缓存行为：首下后命中、`invalidate` 强制重下、下载失败返回 null 后可恢复、签名过期重签、账号切换定向清理、空间切换键不同、登出后旧 scope 无残留。
5. 仓库守卫：递归扫描 `lib/` 断言无 `cacheHeight`、`resizeIfNeeded` 第二参为 `null`。

全量回归：

- `flutter analyze` → `No issues found!`
- `flutter test -j 1` → **`01:31 +718: All tests passed!`**（718 项）

失败与真因（记录用，非产品缺陷）：签名过期用例最初失败，读实现发现 `refreshSkew = 10 分钟`，而用例把 ttl 设为 5 分钟 → 签发瞬间即「需要续签」。改为 ttl 1 小时、时钟前进 3 小时，断言通过。**该 10 分钟偏移是设计意图。**

未做：Golden Test。本任务用「解码产物比例 + 渲染层 `RawImage` 比例」验证裁剪与比例，比 golden 更能定位根因，也避免像素基线带来的环境脆弱性。

---

## 六、APK

- 完整路径：`F:\Between-Us-QA-V2-Work\release\artifacts\ShuoYueJi-v0.3.9+4019-image-standard-arm64-release-20261102.apk`
- 构建产物：`F:\Between-Us\build\app\outputs\flutter-apk\app-release.apk`（同一文件的两个位置，sha256 一致）
- 大小：`40,714,220` 字节
- **SHA-256：`22f5e82c5b09c4db5d88b19f70e79197c11badfbd1d5e9c02f6913412de2e216`**
- **实际 versionName：`0.3.9`；实际 versionCode：`4019`**（`aapt2 dump badging` 实测，非 split-per-abi 变体）
- applicationId：`com.peakvision.between_us`（未变）；应用名：`烁悦纪`
- minSdk 24 / targetSdk 36；native-code `arm64-v8a`（插件另带 v7a/x86_64 桩库）
- 签名：`Verifies`，v2 scheme = true（v1/v3 未启用），证书 `CN=PeakVision Between Us, OU=App, O=PeakVision, L=Wuhan, ST=Hubei, C=CN`，证书 SHA-256 `61277bce57e38eb049dc525d5ea2b62247099279070ec27ceacb949c0f315b75` —— 与 0.3.7 / 0.3.8 旧包**同一证书**，可直接覆盖升级
- 内容检查：`libapp.so` 内生产 URL 命中 7 次；`10.0.2.2:54321`、本地 JWT secret、`service_role` 均 0 次
- 旧包未覆盖：`dist/Between-Us-0.3.8-烁悦纪-local-first-arm64-signed-20261102.apk`、`release-delivery/*` 的 mtime 均未变

构建命令：

```powershell
flutter build apk --release --target-platform android-arm64 `
  --dart-define=SUPABASE_URL=https://jkkwbguoslsndjepcrlw.supabase.co `
  --dart-define=SUPABASE_ANON_KEY=<publishable key>
```

---

## 七、真机回归步骤（尚未执行，需真实设备）

**当前状态：NOT TESTED —— 未连接任何真机，不宣称真机通过。**

1. `adb devices -l` 确认 vivo / Redmi 在线（如需自动化，可用 `F:\Between-Us-QA-V2-Work\release\device_acceptance.ps1 -Serial <序列号>`，脚本只做 `adb install -r`，不含 uninstall/pm clear）。
2. 覆盖安装 0.3.9 APK（保留用户数据）。
3. 随记：发布一条含 16:9 横图、9:16 竖图、1:1 正方图的随记，检查九宫格内三张图均为等比例裁剪、无拉伸、圆角与间距与 0.3.8 一致。
4. 点开九宫格任一图 → 全屏查看器为 `contain`、完整显示原图、可缩放/左右滑动，无低清缩略图替代。
5. 计划卡片图片、首页情侣照片（Hero 动画）、封面轮播与封面相册、头像：均不拉伸、不撑破容器。
6. 弱网/断网下首次加载：出现占位与失败态，恢复网络后自动重试成功。
7. 账号切换（A → B → A）：同一图不能出现「B 的缓存被 A 直接读到」；切换后重新加载正常。
8. 切换情侣空间再切回：图片重新加载，无旧空间残留。
9. 冷启动耗时与 0.3.8 对比（启动优化不得退化）。
10. 长列表上下滚动：无内存暴涨、无图片闪烁、无明显掉帧。

---

## 八、剩余风险与边界

1. **真机未验证**：以上清单全部待真机执行；真机结论必须是 PARTIAL/NOT TESTED，不能写 PASS。
2. **查看器解码上限**：`kMaxZoomDecodeEdge = 2048` 是内存与清晰度的折中；极端长图（比例 > 4:1）在 2048 上限下仍有轻微软化。
3. **小图放大**：查看器按「长边 2×槽位、上限 2048」解码，若原图很小可能被放大解码（内存略增，视觉无损）。
4. **scope 切换成本**：切换账号/空间会定向清理旧 scope 的磁盘字节，首次进入新空间需重新下载（这是隐私隔离的必要代价）。
5. **未做 Golden Test**：裁剪/比例由解码与渲染层断言覆盖，视觉回归依赖真机清单。
6. 本次未触碰生产 Supabase 数据、未执行迁移、未提交 Git、未覆盖任何旧 APK。
