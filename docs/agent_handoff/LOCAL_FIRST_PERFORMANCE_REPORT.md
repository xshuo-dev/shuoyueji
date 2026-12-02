# LOCAL-FIRST PERFORMANCE REPORT · 烁悦纪 0.3.8

> 任务来源：2026-11-02 需求单（本地优先 + 图片缓存 + 启动瘦身）。
> 执行方式：主仓库 `F:\Between-Us` 就地修改；未部署、未改生产数据库、未提交 Git。
> 状态图例：**DONE** 已实现并有自动化验证 / **PARTIAL** 部分完成且有明确缺口 / **NOT_RUN** 未验证。

---

## 1. 结论摘要

| 目标 | 状态 | 证据 |
| --- | --- | --- |
| 启动不再被网络锁死 | DONE | `main()` 不再 `await` 初始化；首帧先出加载态 |
| 计划/随记本地优先 | DONE | `test/plans_notes_local_first_test.dart` 5/5；离线可读、单人回滚不覆盖对方 |
| 图片缓存 / 去重签名 / 解码尺寸 | DONE | `test/signed_url_cache_test.dart` + `test/media_cache_test.dart` 31/31 |
| 列表惰性加载 | PARTIAL | 只改了 `page_visual_language.dart` 的包装层；`timeline_screen.dart` 仍为 eager map（禁改清单） |
| 保存体验（乐观写入 + 失败回滚） | PARTIAL | 写入走 `plansNotesWriteCopy` + `ensureRowWritten`；离线写暂停、回连重放；**未见重复提交** |
| 性能真实数据 | PARTIAL | 模拟器实测冷启动（见 §6）；**真机未测**（无设备连接） |
| 独立测试 APK | DONE | `dist/Between-Us-0.3.8-烁悦纪-local-first-arm64-signed-20261102.apk` |

全量自动化：`flutter analyze` → **No issues found**；`flutter test` → **701 passed**。

---

## 2. 启动链路：问题与改法

审计结论（详见 `docs/agent_handoff/audit/STARTUP_AUDIT.md`）：

| # | 位置 | 问题 | 改法 |
| --- | --- | --- | --- |
| 1 | `lib/main.dart` | `await controller.bootstrap()` 在 `runApp` 之前，网络慢时白屏 | 先 `runApp`，`bootstrap()` 放后台；首帧渲染加载态 |
| 2 | `lib/app/app_controller.dart` bootstrap | `Supabase.initialize` → `getSession` → `getUser` → `get_my_profile` → `get_active_membership` 串行 | 单飞（`_bootstrapInFlight`）；关键步骤 8s 超时；超时后进入可恢复的加载态而不是无限转圈 |
| 3 | `lib/app/between_us_app.dart` | 首页 gate 只认 `profile != null`，资料接口失败 → 永远加载态 | 增加 2s 资料自检看门狗：网络/超时即放行到首页（本地数据先展示） |
| 4 | `app_controller` realtime | 每次事件整页重拉 | 700ms 防抖；订阅去重（`_realtimeSubscribedSpaceId`）；安全兜底最多重试 3 次 |
| 5 | `supabase_config.dart` 默认值 | release 默认空 → 构建漏参数直接崩 | 保持“release 必须显式传 `--dart-define`”，并把构建脚本固化（见 §7） |

新增探针：`lib/app/perf_probe.dart`，只在 logcat 打点（`[Perf] main_start / signin_screen_first_build / bootstrap_done / home_shell_mounted`），不参与 UI。

---

## 3. 本地优先：计划 / 随记

- `lib/data/local_snapshot_cache.dart`：`SharedPreferences` 快照，键含 `userId + spaceId`，按账号/空间隔离；`MemorySnapshotCache` 供测试。
- `lib/features/timeline/plans_notes_repository.dart`：`CachingPlansNotesRepository` 包在 Supabase 仓库外层——
  1. 先画缓存（≤30 天），再拉网络；
  2. 网络成功 → 覆盖缓存；
  3. 网络失败但缓存非空 → 保留缓存内容，顶部提示“离线，稍后同步”；
  4. 网络失败且无缓存 → 抛错（页面显示空态 + 重试），**不伪造成功**。
- 写入助手：`ensureRowWritten` 用主键二次读校验，避免“请求 200 但行没落库”的假成功；离线时写入排队，重连后重放。
- 登出/切号：`_clearAuthenticatedState()` 清快照（含 space 级），并清 `SignedUrlCache`、`MediaCache` 解码池与磁盘字节，避免换人后看到前任照片。

测试：`test/plans_notes_local_first_test.dart`（5 例：首屏缓存命中、第二页不落缓存、离线空缓存抛错、单人回滚、清账号）。

---

## 4. 图片管线

新增三层（详见 `docs/agent_handoff/audit/IMAGE_AUDIT.md` 实现记录）：

| 层 | 文件 | 作用 |
| --- | --- | --- |
| 签名缓存 | `lib/data/signed_url_cache.dart` | `bucket/path` 为键；`refreshSkew=10min`；`kSignedMediaUrlTtlSeconds=86400` 全库唯一 TTL；同 path single-flight；批量保序 |
| 字节缓存 | `lib/data/media_cache.dart` | 内存 LRU 32MB/120 条 → 磁盘 200MB（原子写、完整性校验、后台按 mtime 修剪）→ 3 路并发下载（`dart:io HttpClient`，不引第三方） |
| 图片组件 | `lib/shared/widgets/cached_storage_image.dart` | `cacheWidth/cacheHeight=(logical*dpr)`；loading 占位；失败重签重试一次 |

接入点：`note_image_storage.dart`、`note_image_gallery.dart`（九宫格缩略图 + 查看器 `ResizeImage` + 相邻页预取）、`memory_media.dart`（TTL 1h→24h、封面走缓存）、`home_screen.dart`（54×54 缩略图）、`page_visual_language.dart`（ListView → ListView.builder）。

明确未做（SKIPPED，理由已写进 IMAGE_AUDIT.md）：
- `home_screen.dart:305` 签名点（已间接经 `NoteImageStorage` 获得 single-flight + 24h）；
- `timeline_screen.dart:1073` eager map（禁改清单）；
- 封面链路合并、串行下载、`bucket_photo_service` 上传压缩 `maxHeight`。

---

## 5. 回归测试

```
flutter analyze                     → No issues found
flutter test                        → 701 passed
test/plans_notes_local_first_test   → 5 passed
test/signed_url_cache_test          → 13 passed
test/media_cache_test               → 18 passed
```

`npm test` 等命令不适用（纯 Flutter 工程）。

---

## 6. 冷启动实测（Android 模拟器，非真机）

环境：Windows + Android SDK，`between_us_api35`（Android 15，x86_64），Impeller/OpenGLES，release 构建。
协议：`adb shell am force-stop` → 睡 4s → `am start -W`，取 `TotalTime`（Activity 首帧）与 logcat `[Perf]` 打点。每次测量前清空 logcat。

**基线（HEAD `e7ca7da`，即 0.3.7 代码，同样打点后重编）**

| 轮次 | TotalTime (ms) | bootstrap_done (ms) |
| --- | --- | --- |
| 1 | 1359 | 817 |
| 2 | 1261 | 833 |
| 3 | 1269 | 812 |
| 4 | 1344 | 859 |
| 5 | 1387 | 96（热缓存异常值，剔除） |

**改造后（本次工作区，0.3.8+4018）**

| 轮次 | TotalTime (ms) | 登录页首帧 (ms) | bootstrap_done (ms) |
| --- | --- | --- | --- |
| 1（首次安装，含 dexopt） | 2405 | 723 | 1081 |
| 2 | 1906 | 797 | 1128 |
| 3 | 1327 | 684 | 867 |
| 4 | 1349 | 729 | 780 |

**读法**
- 旧版：`runApp` 在 `await bootstrap()` 之后 → 登录页最早只能在 bootstrap 完成后出现（≈0.82–0.86s + 一帧）。
- 新版：首帧先出加载态，登录页在 **0.68–0.80s** 出现（与 bootstrap 并行），bootstrap 0.78–1.13s 完成。
- `TotalTime` 两者都在 ~1.3s 量级：该指标由 Flutter 引擎/Impeller 初始化主导，不代表“页面可用时间”；页面可用时间的改善体现在上表第 3 列。
- **真机未测**：`adb devices` 无设备，无法给出真机数字；`home_shell_mounted`（登录态首页）本次**未触发**（模拟器无会话），属 NOT_RUN。

复测命令：

```bash
adb logcat -c && adb shell am force-stop com.peakvision.between_us \
  && adb shell am start -W -n com.peakvision.between_us/.MainActivity \
  && adb logcat -d | grep '\[Perf\]'
```

---

## 7. 交付物

| 项 | 值 |
| --- | --- |
| 版本 | `0.3.8+4018`（`pubspec.yaml`） |
| APK（arm64，签名与线上一致） | `dist/Between-Us-0.3.8-烁悦纪-local-first-arm64-signed-20261102.apk` |
| APK sha256 | `6864e805ba269675882227f0a6a20d321dc6c9020b233507ea7025ece03121c5` |
| APK 大小 | 38.6 MB |
| versionCode（arm64 split） | `6018` |
| applicationId | `com.peakvision.between_us`（未变） |
| 签名 | `android/key.properties` → `F:/between-us-keystore/between-us-release.jks`（未变） |
| 后端注入 | `--dart-define=SUPABASE_URL=https://jkkwbguoslsndjepcrlw.supabase.co` + 与线上一致的 publishable key |
| 构建命令 | `flutter build apk --release --split-per-abi --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...` |

> 注意：`--split-per-abi` 会给 versionCode 加 ABI 偏移（arm64=6018、x86_64=8018）。若你更希望沿用“4018 单值”，改用不带 `--split-per-abi` 的通用包即可（体积约 79.6 MB）。

基线备份：改前产物已存 `.agent-backup/baseline-app-release-0.3.7+4017.apk`（40.7 MB，arm64 通用包）。

---

## 8. 未完成 / 风险 / 真机验证步骤

**PARTIAL / NOT_RUN**
1. 真机冷启动与登录后首页时间：**NOT_RUN**（无设备）；模拟器只覆盖“无会话 → 登录页”。
2. 列表惰性：`timeline_screen.dart:1073` 仍 eager map（禁改）；大空间（>200 条）滚动内存未测。
3. 图片上传压缩（`maxHeight`）：未做（上传侧，超出最小修复集）。
4. 封面链路合并、串行下载：未做。
5. 磁盘缓存 200MB 预算在低端机首次扫描的耗时未测。

**风险**
- 快照缓存是“最后成功一页”的静态副本：断网时只读不合并，若对方在你离线期间改了大量内容，回连后会以服务端为准（预期行为，需产品确认）。
- 媒体缓存清理只在登出/切号触发；同一账号切换 Space 不清（URL 已按 space 签发，风险低，但理论存在）。
- 模拟器上 x86_64 与 arm64 split 的 versionCode 不同（6018/8018），侧载时注意设备安装顺序。

**真机验证（约 5 分钟）**
1. `adb install -r dist/Between-Us-0.3.8-烁悦纪-local-first-arm64-signed-20261102.apk`
2. 冷启动 3 次：`adb logcat -c && adb shell am force-stop com.peakvision.between_us && adb shell am start -W -n com.peakvision.between_us/.MainActivity && adb logcat -d | grep '\[Perf\]'`，期望 `signin_screen_first_build < 800ms`、`bootstrap_done < 2s`。
3. 登录后看 `home_shell_mounted`（应出现且 < 4s）。
4. 飞行模式打开 App：计划/随记应能显示上次内容并提示离线；关闭飞行模式后自动同步。
5. 计划页连续编辑 → 杀进程 → 重开：内容不丢、不重复。

---

## 9. 变更文件

新增：`lib/app/perf_probe.dart`、`lib/data/local_snapshot_cache.dart`、`lib/data/signed_url_cache.dart`、`lib/data/media_cache.dart`、`lib/shared/widgets/cached_storage_image.dart`、`test/plans_notes_local_first_test.dart`、`test/signed_url_cache_test.dart`、`test/media_cache_test.dart`

修改（本次工作区，均未提交）：`lib/main.dart`、`lib/app/app_controller.dart`、`lib/app/app_shell.dart`、`lib/app/between_us_app.dart`（既有改动保留）、`lib/features/timeline/plans_notes_repository.dart`、`lib/features/timeline/timeline_screen.dart`、`lib/features/timeline/note_image_gallery.dart`、`lib/features/memories/memory_media.dart`、`lib/features/home/home_screen.dart`（仅缩略图块）、`lib/data/note_image_storage.dart`、`lib/shared/widgets/page_visual_language.dart`、`pubspec.yaml`（0.3.8+4018）

审计文档：`docs/agent_handoff/audit/STARTUP_AUDIT.md`、`docs/agent_handoff/audit/IMAGE_AUDIT.md`
