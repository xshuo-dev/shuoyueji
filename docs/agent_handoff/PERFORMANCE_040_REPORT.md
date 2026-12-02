# 烁悦纪 0.4.0 性能报告

- 日期：2026-11-02
- 目标版本：`0.4.0+6040`
- 重要前提：**本轮没有真机**（`adb devices` 为空），因此所有设备侧指标（冷启动、帧率、内存、耗电、流量）一律标注 `NOT TESTED`，下文只报告**可复现的请求数、缓存命中与本地栈实测延迟**，不以测试宿主数据冒充设备性能。

---

## 1. 本轮做出的性能相关改动

| 改动 | 位置 | 预期收益 |
| --- | --- | --- |
| 提交答案后不再「补拉题目 + 触发 Realtime 全量刷新」 | `lib/features/home/light_interactions_controller.dart` `submitAnswer()` | 提交链路 RPC **3 → 1** |
| 仅在「刚好解锁」时定向补拉一次伴侣答案 | 同上 | 解锁场景 **3 → 2** |
| Realtime 订阅表由答案表改为信号表 `couple_qa_events` | 同上、`daily_qa_detail_screen.dart` | 不再传输答案正文，payload 更小 |
| 事件去抖（400 ms / 250 ms） | 同上 | 连续事件只触发一次刷新 |
| 回前台 60 秒内不重复请求 | `home_screen.dart` → `onAppForeground()` | 频繁切换 App 不重复拉取 |
| 图片解码改为**单轴**（宽或高，二选一）+ 2048 上限 | `storage_image_spec.dart`、`cached_storage_image.dart` | 修复拉伸；降低九宫格解码内存 |
| 媒体缓存按 `user/space` 作用域隔离 | `media_cache.dart`、`signed_url_cache.dart` | 换号/换空间不再复用他人缓存 |
| 历史列表改为游标分页（每页 ≤ 60，默认 20） | `list_daily_qa_history_page` | 不再一次性拉全量 |

---

## 2. 请求数（可自动化复现）

来源：`test/daily_qa_v2_perf_test.dart`（`_CountingRepository` 逐 RPC 计数），`flutter test` 通过。

| 场景 | 优化前 | 优化后 | 说明 |
| --- | --- | --- | --- |
| 首次提交答案（未解锁） | 3（`submit_daily_answer` + `get_daily_question` + `get_today_together`） | **1**（仅 `submit_daily_answer`） | 本地立即更新 `myAnswer` |
| 提交后刚好解锁 | 3 | **2**（`submit` + 一次定向 `get_daily_question`） | 需要拿伴侣答案 |
| 过期日期提交（`date_stale`） | 3 | **2**（`submit` + `get_today_together`） | 跨天后重新对齐 `server_today` |
| 回前台（60 秒内） | 1 | **0** | 由 `onAppForeground()` 节流 |
| 历史列表首屏 | 1（全量 ≤60） | 1（20 条 + `has_more`） | 单页变小，滚动再取 |
| 历史列表翻页 | — | 1/页 | 游标分页 |

---

## 3. 双端同步延迟（本地真实 Supabase 栈）

来源：`dual_sync.mjs`（34/34 PASS）。

| 事件 | 延迟 |
| --- | --- |
| 评论回复送达（A 侧） | 61 ms |
| `plans` UPDATE 首次订阅事件 | 72 ms |
| `plans` UPDATE 稳定态 | 204 ms |
| `notes` INSERT | 200 ms |
| `notes` UPDATE | 276 ms |

同机同进程测得，**不代表公网移动网络表现**；生产 Realtime 运行时 `NOT TESTED`（本机对 `*.supabase.co` 的 TLS 被 RST）。

---

## 4. 缓存与内存行为（代码事实 + 单测）

| 项目 | 配置 | 验证 |
| --- | --- | --- |
| 签名 URL 缓存 | 内存 LRU，`maxEntries = 512`，`ttl = 24h`，`refreshSkew = 10 min`，并发签名 4 | `signed_url_cache_test.dart`、`storage_image_spec_test.dart` |
| 媒体字节缓存 | 内存 + 磁盘双层，并发下载 3，超时 20 s，key = `<scope>/<bucket>/<path>` | `media_cache_test.dart` |
| 缓存清理 | 换作用域定向清理旧前缀；登出 `purgeAll` | 单测断言 `purgedPrefixes` |
| 图片解码上限 | 缩放查看最长边 `min(max(w,h)*2, 2048)` | `storage_image_spec_test.dart` |
| 首屏本地优先 | `LocalSnapshotCache` 按 `userId/spaceId` 落盘，先渲染后刷新 | `plans_notes_local_first_test.dart` |

---

## 5. 启动与打点基础设施

`lib/app/perf_probe.dart` 的 `perfMark` 已就位，可用于真机取数：

| 标记 | 位置 |
| --- | --- |
| `main_start` | `lib/main.dart:12` |
| `bootstrap_done` | `lib/main.dart:27` |
| `home_shell_mounted` | `lib/app/app_shell.dart:36` |
| `signin_screen_first_build` | `lib/features/auth/email_otp_sign_in_screen.dart:38` |

> `flutter test` 中出现的 `[Perf] home_shell_mounted≈18.5s` 是**测试宿主**开销（含 golden 渲染与超时等待），不能当作设备启动耗时。

---

## 6. 未测项（必须如实标注）

| 指标 | 状态 | 建议执行方式 |
| --- | --- | --- |
| 冷启动（首帧可交互） | **NOT TESTED** | 真机 `adb logcat -s flutter` 采 `perfMark` |
| 页面帧率 / 掉帧 | **NOT TESTED** | `flutter run --profile` + DevTools Performance |
| 内存峰值（九宫格 9 图） | **NOT TESTED** | DevTools Memory + 真机 |
| 后台耗电 | **NOT TESTED** | 真机 8 小时待机 |
| 移动网络流量（提交/历史/同步） | **NOT TESTED** | 真机抓包对比优化前后 |
| 生产 RPC 尾延迟（P95） | **NOT TESTED** | 需能访问 `*.supabase.co` |

---

## 7. 结论

本轮性能工作**有据可查的收益**是：问答提交链路 RPC 数 3 → 1（解锁/跨天 3 → 2）、回前台重复请求 1 → 0、图片解码由双轴改单轴并加 2048 上限、历史列表分页化、Realtime 不再携带答案正文。
**未取得设备侧数据**，因此性能维度不能宣称「已达标」，只能宣称「相对上一版减少重复请求且未破坏实时性」（实时性由 34/34 双端实测佐证）。
