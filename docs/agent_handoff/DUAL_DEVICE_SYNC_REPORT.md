# 烁悦纪 0.4.0 双端同步报告

- 日期：2026-11-02
- 环境：本地真实 Supabase 栈（`supabase start`，API `http://127.0.0.1:54321`，DB `54322`，Realtime v2.143.4 / PostgREST 16.4 / GoTrue 2.197.0），迁移状态 = 本地 46 笔（含 v031/v032/v033）与生产一致
- 工具：`F:\Between-Us-QA-V2-Work\release\dual_sync.mjs`（Node，零依赖；手签 HS256 JWT；真实 PostgREST + 真实 Realtime WebSocket）
- **结果：`TOTAL 34 checks, 34 passed, 0 failed`**

---

## 1. 方法

1. 用 Admin API 创建 2 个真实用户 A / B（命名空间 `DS-<run>`），登录取真实 session。
2. 走**真实产品链路**建空间：A `create_couple_space` → A `create_couple_invite`（明文邀请码）→ B `accept_couple_invite`。
3. 用 A/B 各自的 anon key + JWT 调用 PostgREST RPC / 表接口；用 WebSocket 走 Phoenix 协议订阅 `postgres_changes`。
4. 每个场景都同时校验**事件是否到达**与**数据库最终状态**，避免「收到事件但数据错」或「数据对但事件丢」。
5. 结束时动态清理 `DS-<run>` 命名空间（含 `anniversaries` 等子表），校验 `spaces=0 users=0`。

> 注意：`phx_join` 确认后立即写入会丢掉新订阅的第一个事件（Realtime 订阅建立存在约 400 ms 延迟），因此 harness 每次 join 后固定等待 400 ms 再触发写入。这是测试方法要点，不是产品缺陷。

---

## 2. 场景与结果

| # | 场景 | 期望 | 实测 | 结论 |
| --- | --- | --- | --- | --- |
| 1 | A 建空间 | 返回 space id，A 为 owner | 命中 | PASS |
| 2 | A 生成邀请码 | 明文邀请码返回 | 命中 | PASS |
| 3 | B 接受邀请 | 加入为 partner，空间变 active | 命中 | PASS |
| 4 | 成员数校验 | 恰 2 名 active 成员 | `2` | PASS |
| 5 | A 建计划（带客户端 id） | 201 创建成功 | 201 | PASS |
| 6 | B 读取 A 的计划 | 可见同一条 | 命中 | PASS |
| 7 | **同 id 重放** | 不产生第二条 | `409 / code=23505`，表中仍 1 行 | PASS |
| 8 | B 订阅 `plans` 后 A 改标题 | B 收到 1 个 UPDATE 事件 | 收到；订阅首次事件 72 ms | PASS |
| 9 | 一次编辑只产生一个事件 | 事件数 = 1 | 1 | PASS |
| 10 | 事件稳定延迟 | < 1 s | 204 ms | PASS |
| 11 | A 建随记，B 订阅 `notes` | B 收到 INSERT | 收到 200 ms | PASS |
| 12 | A 改随记正文 | B 收到 UPDATE | 收到 276 ms | PASS |
| 13 | A 评论计划，B 回复 | A 实时收到回复 | 61 ms | PASS |
| 14 | 通知副作用 | 生成 1 条通知 | 1 条 | PASS |
| 15 | **通知不泄露正文** | `body` 不含评论正文 | 0 命中 | PASS |
| 16 | B 断网（断开 WS） | B 不再收事件 | 收到 0 个 | PASS |
| 17 | 断网期间 A 修改 | A 侧成功 | A 侧 204 | PASS |
| 18 | B 重连 | 能重新订阅 | 重连成功 | PASS |
| 19 | 重连后收敛 | B 读到最新标题 | `DS-xxx 离线期间改` | PASS |
| 20 | A/B 并发 PATCH | 不产生半截脏数据 | 双 `204`，行落到后写者（LWW），字段完整 | PASS（语义为 LWW，见 ISSUE-06） |
| 21 | 关闭空间（服务端） | 双方读取失权 | B 读计划 0 行 | PASS |
| 22 | 关闭空间后写入 | 被拒绝 | `403 / 42501` | PASS |
| 23 | 关闭空间后事件 | 不再产生事件 | 0 事件 | PASS |
| 24 | 清理 | 无命名空间残留 | `spaces=0 users=0` | PASS |

（其余 check 为上述每个场景的辅助断言：状态码、行数、字段一致性、事件 payload 的 `table` 归属等。）

---

## 3. 事件延迟汇总

| 事件 | 首次延迟 | 稳定延迟 |
| --- | --- | --- |
| `plans` UPDATE（B 刚订阅） | 72 ms | 204 ms |
| `notes` INSERT | — | 200 ms |
| `notes` UPDATE | — | 276 ms |
| 评论回复（A 侧） | — | 61 ms |

均在同一台机器上的本地栈测得，**不代表公网托管环境的真实延迟**（生产 Realtime 因本机网络对 `*.supabase.co` 被 TLS 阻断而 `NOT TESTED`）。

---

## 4. 客户端侧同步机制（代码事实）

| 机制 | 位置 | 说明 |
| --- | --- | --- |
| Realtime 订阅表 | `lib/features/home/light_interactions_controller.dart:642-686` | `couple_misses` / `couple_moods` / `couple_qa_events`；`_channel != null` 防重复订阅 |
| 事件去抖 | 同上 `_spawnRealtimeRefresh()` | 400 ms 防抖后 `load(force: true)`，避免连续事件触发多次刷新 |
| 问答详情页订阅 | `lib/features/home/daily_qa_detail_screen.dart:58-82` | 250 ms 防抖；channel 名含 `identityHashCode(this)`；dispose 时 `removeChannel` |
| 断线兜底 | `lib/app/app_controller.dart` `_scheduleSafetyRetry` | 空间仍 pending 时按退避重试订阅 |
| 前台恢复 | `lib/features/home/home_screen.dart` resumed → `onAppForeground()` | 60 秒内不重复请求；跨天时以服务端 `server_today` 对齐 |
| 唯一约束 | `couple_daily_answers` 唯一键 | 双端并发提交只落 2 行（双方各一） |

---

## 5. 未覆盖与服务端缺口

| 项目 | 状态 | 说明 |
| --- | --- | --- |
| 生产托管 Realtime 运行时 | **NOT TESTED** | 需能访问 `*.supabase.co`；本地栈行为不能等同 |
| 双真机同时在线（vivo + Redmi） | **NOT TESTED** | 当前无设备连接 |
| 弱网（丢包/高延迟/移动网络切换） | **NOT TESTED** | harness 仅模拟完全断开 |
| 多订阅者 fan-out（>2 设备） | 未测 | 产品定位为双人，未设计第三端 |
| 并发冲突合并 | 缺失 | 现为 LWW（ISSUE-06） |

---

## 6. 结论

双端同步在**「双向实时、幂等重放、断线重连收敛、关闭空间即失权」**四条主线上实测通过（34/34），客户端订阅生命周期无泄漏（订阅复用 + dispose 释放 + 防抖）。剩余风险是**并发编辑的 LWW 语义**与**生产托管环境的运行时验证**。
