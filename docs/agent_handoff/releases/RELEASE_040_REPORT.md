# 烁悦纪 v0.4.0 稳定性基础版 — 发布报告

- 报告时间：2026-11-02
- 版本：`0.4.0+6400`（versionName `0.4.0` / versionCode `6400`）
- applicationId：`com.peakvision.between_us`
- 交付目录：`dist/releases/0.4.0/`
- 签名证书 SHA-256：`61277bce57e38eb049dc525d5ea2b62247099279070ec27ceacb949c0f315b75`（与 0.3.7/0.3.8/0.3.9 同一证书，可覆盖升级）

## 1. 本版目标与结论

目标：在不改变既有 UI 的前提下，补齐性能、同步、安全与可靠性短板。

结论：**本版代码与 APK 均已完成，服务端行为在隔离栈验证通过；真机与生产环境未验证，因此整版发布结论为 PARTIAL。**

## 2. 修改清单

| 文件 | 变更 |
| --- | --- |
| `lib/data/write_outbox.dart`（新增，312 行） | 持久化离线写入队列：`WriteOutboxEntry` + `PrefsWriteOutboxStore`/`MemoryWriteOutboxStore` + `WriteOutbox`（入队/去重/上限/按账号清理/`flush` 重放、`maxAttempts` 丢弃、`WriteOutboxFlushReport`） |
| `lib/data/composer_draft_store.dart`（新增，217 行） | 草稿存储：`ComposerDraft` + `Prefs`/`Memory` 适配器 + `ComposerDraftStore` + `ComposerDraftAutosaver`（700ms 防抖、flush、clear） |
| `lib/features/timeline/plans_notes_repository.dart` | `createPlan`/`createNote` 改走 `_insertQueued`（23505 成功收敛、传输失败先 `_rowLanded` 回查、未落库再入队）；`fetchPlans`/`fetchNotes` 读取前 `_flushQueuedWrites`；`SupabasePlansNotesRepository` 可注入 `outbox`/`userIdProvider` |
| `lib/features/timeline/write_note_dialog.dart` | 新增 `draftScope`，打开时恢复草稿、输入防抖保存、成功清除、关闭落盘 |
| `lib/features/timeline/timeline_screen.dart` | `_showWriteNoteDialog` 传入 `<userId>\|<spaceId>\|note` 草稿作用域 |
| `lib/app/app_controller.dart` | 登出路径按账号清理 `WriteOutbox` 与 `ComposerDraftStore` |
| `test/write_outbox_test.dart`（新增，204 行 / 12 项） | 队列持久化、同 id 去重、容量上限、损坏 JSON 兜底、重放成功/失败/丢弃、账号与空间过滤、空队列 no-op、登出清理、JSON 往返、脏条目跳过 |
| `test/composer_draft_store_test.dart`（新增，137 行 / 7 + 3 项） | 草稿保存/恢复、账号与空间隔离、空白清除、定向清理、登出清理、损坏值兜底、防抖落盘、成功清除、dispose 后不再写入 |
| `android` / `pubspec.yaml` | `version: 0.4.0+6400` |

## 3. 数据可靠性

| 场景 | 处理 | 验证 |
| --- | --- | --- |
| 保存失败重试 | 同客户端 id 重试；`23505` 视为成功 | 单测 + 隔离栈 `409/23505` 重放 |
| 本地草稿恢复 | `ComposerDraftStore` 按账号+空间隔离 | 7 项单测 |
| 防重复提交 | UI `_submitting`/`_saving` 守卫 + 幂等主键 | 既有 722 项回归 + 新 5 项 |
| 离线队列幂等 | `WriteOutbox` 重放携带原 id | 12 项单测 |
| 写入超时后状态校验 | `_rowLanded` 按 id 回查后再决定入队 | 代码路径 + 单测覆盖队列侧 |
| 删除与缓存失效 | 既有 `deleted_at` 软删 + Realtime 清理 | 双端同步 34/34 |
| 账号切换未同步数据 | 登出清理 outbox/草稿/快照/图片缓存 | 单测（`clearForUser`）+ 审计 |
| 双端并发编辑 | 服务端 LWW（并发 PATCH 双 204） | 双端同步实测 |

## 4. 双端同步（隔离栈）

`dual_sync.mjs` **34/34 checks passed**：A 建空间/邀请 → B 加入（恰 2 名活跃成员）；A 建计划 → B 读到；
同 id 重放 → `409 / 23505` 且仍 1 行；B 订阅后 A 改标题 → B 收到（首事件 72ms、稳定 204ms、一次编辑 1 个事件）；
随记 INSERT 200ms / UPDATE 276ms；A 评论 → B 回复 → A 收到 61ms 且通知不含正文；B 断线 → A 修改 → 重连 REST 收敛；
并发 PATCH → 双 204、单一一致状态；关闭空间后 B 读 0 行、写 `403/42501`、0 事件；清理后 0 残留。

## 5. 隐私与安全

- `lib/` 无裸 `print(`；`debugPrint` 仅异常与公开的 `SupabaseConfig.url`。
- Storage 桶策略齐全（note_images / couple_covers / cover album）；签名 URL TTL 86400s + 10 分钟提前刷新。
- 登出清理：`SignedUrlCache`、`MediaCache`、快照、封面缓存，**本版新增** outbox 与草稿。
- 未解锁每日问答答案：`daily_answers_unlocked` 双活跃成员判定 + publication 收窄（v033，生产已上线）。
- 遗留（P2）：`LocalSnapshotCache` 落盘为 SharedPreferences 明文（设备静态数据风险）。

## 6. 异常恢复

| 失败模式 | 行为 |
| --- | --- |
| 断网 / DNS 失败 / socket 重置 | 创建入队并提示；下次读取自动重放 |
| API 超时 | 先按 id 回查是否已落库，避免假失败 |
| 401 / 会话失效 | 既有鉴权流程清理本地状态 |
| 403（RLS/关闭空间） | 直接报错、不入队（避免永久失败） |
| 429 / 500 | 直接报错，用户可重试（不自动重放非创建操作） |
| App 强制终止 | 草稿与队列均已落盘 |
| 本地缓存损坏 | 队列/草稿 JSON 解析失败即丢弃，不阻塞启动 |
| 上传中断 | 既有 `cover_upload_queue` 队列处理 |

## 7. 质量门禁

| 门禁 | 结果 |
| --- | --- |
| `flutter analyze` | No issues found! |
| `flutter test -j 1` | **744 passed**（历史 722 + 新增 22） |
| 双端同步实测 | 34/34 |
| APK 构建 | `flutter build apk --release --target-platform android-arm64` 成功 |
| APK 版本 | `versionCode=6400` / `versionName=0.4.0` / minSdk 24 / targetSdk 36 / arm64-v8a |
| APK 签名 | `apksigner verify` → Verifies，v2 scheme |
| APK SHA-256 | `03ec49bf7de8e4d21a62721ebffd1f2730e4c282ea01a8d18b0e4ccc515bc166` |
| APK 体积 | 40,845,284 B |
| 旧包保护 | `dist/*.apk`、`release-delivery/*.apk` mtime 未变 |

## 8. 未完成 / 风险

1. **真机：NOT TESTED**（当前无在线设备）。覆盖安装、后台恢复、弱网切换均未在真实设备验证。
2. 性能优化中的启动/Auth 恢复只做了静态核对与既有探针打点，**未给出设备可比的达标数字**（PARTIAL）。
3. 长列表滚动性能与内存未做设备级 profile（PARTIAL）。
4. 离线队列只覆盖创建操作；编辑/删除不做队列（设计上的取舍，避免冲突合并的假承诺）。
5. 生产环境未验证（本版不触碰生产数据）。

## 9. 发布结论

**PARTIAL** — 代码、自动化测试与 APK 全部完成并可交付；因真机与生产环境未验证，不宣称 RELEASE READY。
