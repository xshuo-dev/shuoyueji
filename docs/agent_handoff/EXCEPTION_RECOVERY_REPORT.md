# 烁悦纪 0.4.0 异常恢复报告

- 日期：2026-11-02
- 目标版本：`0.4.0+6040`
- 口径：`PASS` = 已实测（自动化或真实服务）；`PARTIAL` = 有处理但需用户介入或仅部分覆盖；`NOT TESTED` = 未实测并注明原因

---

## 1. 失败模式总表

| # | 失败模式 | 用户可见表现 | 处理机制（代码） | 结论 |
| --- | --- | --- | --- | --- |
| 1 | 断网保存计划 | 对话框保留输入 + 「创建失败，请重试」 | `PlansNotesWriteRejectedException` / 通用异常 → `_showMessage`；对话框不关闭 | PARTIAL（无自动重排队，需手动重试） |
| 2 | 断网保存随记/图片 | 提示失败，本地草稿仍在输入框 | 同上 + `cover_upload_queue.dart`（封面）/ `note_image_storage.dart`（随记图片） | PARTIAL |
| 3 | 请求超时 | 同上 | 请求层超时（`app_controller.dart:760/1654/1684/1705`、`media_cache.dart:479`）+ 用户重试 | PASS（计划创建已幂等，重试不重复） |
| 4 | 响应丢失但服务端已成功 | 重试后直接成功、无重复 | 客户端 id + `23505` 视为成功（计划/日历/评论三处） | PASS |
| 5 | 401 会话过期 | 回到登录或提示会话过期 | `onAuthStateChange`（`app_controller.dart:777`）；文案 `profileSessionExpiredMessage` / `calendarSessionExpiredError` | PASS |
| 6 | 403 / RLS 静默拒绝 | 明确报错，不假装成功 | `.select('id')` 后 `ensureRowWritten` 检测空返回 → 抛异常 | PASS |
| 7 | 服务端 5xx | 提示重试 | 通用异常分支；不写入本地「假成功」 | PASS |
| 8 | 上传中杀进程 | 重启后继续上传 | `cover_upload_queue.dart` 持久化 + `_pendingUploadRetry` 每 15 秒重试（`app_controller.dart:281-285`） | PARTIAL（仅封面上传有队列；随记图片无） |
| 9 | 图片加载失败 / 签名 URL 过期 | 占位或错误态 + 可重试 | 首次失败自动 `invalidate` 签名与字节缓存后重试一次；再失败显示 `_DefaultImageError` | PASS（单测覆盖） |
| 10 | 缓存损坏 | 重新下载 | `MediaCache.bytes` 异常返回 null → 上层重取；`forceRefresh` 可强制刷新 | PASS |
| 11 | 断线后重连（实时） | 自动恢复并收敛 | Realtime 断开 → 重连；另有 `_scheduleSafetyRetry` 退避重订阅；恢复后按 REST 重新读取 | PASS（`dual_sync.mjs` 断线重连收敛用例） |
| 12 | 跨天（北京 00:00） | 首页题目自动切换到新一天 | 服务端 `qa_today()`（Asia/Shanghai）+ 客户端 `nextShanghaiMidnight` 定时刷新 + 回前台 `onAppForeground()` | PASS（本地栈实测 `server_today` 切换；真机跨日 NOT TESTED） |
| 13 | 换账号 / 换空间 | 不看到上一账号内容 | `_syncMediaCacheScope` + 登出清缓存 + 快照缓存键含 userId/spaceId | PASS（单测 + 代码核对） |
| 14 | 权限被撤销（退出成员/关闭空间） | 读取为空、写入报错 | RLS 42501 / 0 行；不残留缓存（登出会清） | PASS（生产只读 25/25 + harness） |
| 15 | 本地缓存与远端不一致 | 首帧可能旧，随后刷新 | 本地优先渲染 + 后台刷新覆盖 | PASS |
| 16 | 应用崩溃 / ANR | — | 无崩溃上报（产品不收集遥测） | **NOT TESTED**（无真机、无 Crashlytics） |

---

## 2. 关键实现细节

### 2.1 写完再校验（防「静默假成功」）

`lib/features/timeline/plans_notes_repository.dart` 的 `_patch()` 使用 `.select('id')` 取回受影响行；若为空则抛 `PlansNotesWriteRejectedException`。这条路径是本轮「数据可靠性」审计的关键防线——Supabase 在 RLS 拒绝时可能返回 204 但零行，仅凭状态码会误判成功。

### 2.2 幂等重试（防重复写入）

| 链路 | 重试键 | 重复判定 |
| --- | --- | --- |
| 计划创建 | 编辑器会话级 `_clientId`（`Uuid().v4()`） | `23505` → 视为成功 |
| 日历事件 | `_pendingEventId` | `23505` → 刷新后返回 success |
| 问答评论 | `spaceId|date|questionId|author|parent|replyTo|body` | `23505` → 视为成功并释放键 |
| 每日答案 | `(space,date,author)` 唯一键 | upsert |

### 2.3 实时断开与兜底

- 订阅对象：`couple_misses`、`couple_moods`、`couple_qa_events`；详情页另订阅 `entry_comments`。
- 防重复：`_channel != null` 直接 return；channel 名含 `identityHashCode(this)`。
- 释放：`dispose()` 取消 `_realtimeDebounce`/`_pendingRetry`/`_dayBoundaryTimer` 并 `removeChannel`。
- 兜底：`_scheduleSafetyRetry(spaceId)` 在空间仍 pending 时按退避重试；恢复后 REST 重读收敛。
- 去抖：控制器 400 ms、详情页 250 ms —— 连续事件只触发一次刷新。

### 2.4 面向用户的错误文案

`app_strings.dart` 中已有：`profileSessionExpiredMessage`、`profileSetupSessionExpiredError`、`calendarSessionExpiredError`、`historyEmpty`、`historyLoadMore` 等；网络/保存失败统一走 `_showMessage`（如「创建失败，请重试」）。**未做全局错误码到文案的映射表**（部分错误直接透出通用提示）。

---

## 3. 日志与可观测性

| 项目 | 现状 |
| --- | --- |
| 日志 | `debugPrint`，仅开发期可见；不打印正文、token、签名 URL |
| 崩溃收集 | **无**（不引入第三方遥测，符合隐私优先定位） |
| 性能打点 | `perf_probe.dart` 的 `perfMark`（main_start / bootstrap_done / home_shell_mounted / signin_screen_first_build） |
| 线上诊断能力 | 弱：用户报告问题需靠复现；建议后续增加「导出诊断包」（脱敏） |

---

## 4. 未覆盖与建议

| 项目 | 状态 | 建议 |
| --- | --- | --- |
| 崩溃 / ANR 监控 | NOT TESTED | 引入本地崩溃日志（可选上报开关，默认关） |
| 计划/随记离线队列 | 功能缺口（ISSUE-05） | 复用封面上传队列模式做 outbox |
| 全局错误码文案映射 | 缺失 | 建 `error_code → 文案` 表，避免透出技术错误 |
| 弱网抖动（1% 丢包、3s 延迟） | NOT TESTED | 真机 + 网络整形工具 |
| 大图内存压力（9 图 4K） | NOT TESTED | 真机 + DevTools Memory |

---

## 5. 结论

异常恢复维度：**「不静默丢数据、不重复写入、断线可恢复、越权即报错」四条主干有实测支撑（PASS）**；薄弱点在**离线写入队列缺失**与**无崩溃可观测**，均已登记为后续改进项，不阻断 0.4.0 候选发布。
