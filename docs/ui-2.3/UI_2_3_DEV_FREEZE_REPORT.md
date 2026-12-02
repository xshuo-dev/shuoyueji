# UI 2.3 开发冻结报告（Development freeze report）

> 冻结基线：`4e84d82`（分支 `ui23/premium-redesign`）
> 冻结决策：**不再新增功能**；视觉、动效、无障碍、测试、Release 守卫全部保留，
> 只做安全加固与可执行性整理。本报告随冻结加固一并提交（本地，不推送）。

## 1. 冻结范围与规则

| 项 | 状态 |
| --- | --- |
| 基线提交 | `4e84d82` |
| 新功能 | 冻结，不再扩展 |
| 大规模 UI 重构 | 禁止（本轮无） |
| 远端推送 | 未推送 |
| AVD / 测试数据 / 生产库 | 未清理、未删除、未写入 |
| 生产密钥进入源码/日志/Git | 无 |

## 2. 已完成（DONE）

### 2.1 UI 2.3 P0–P5（冻结前已交付）

P0 成果保护、P1 生产守卫、P2 验收方案、P3 无障碍收尾、P4 真机脚本、P5 四类归档——
详见 `docs/ui-2.3/UI_2_3_FINAL_REPORT.md` §13。

### 2.2 本轮冻结加固

| 文件 | 改动 |
| --- | --- |
| `tool/release_build.ps1` | 主机归一化：`[::1]`→`::1`、`localhost.`→`localhost`，本地主机列表补 `::`；守卫从 8 项扩到 11 项语义 |
| `tool/ui23_release_guard_test.ps1` | 用例 8→11：新增 ipv6 loopback、trailing dot local、`x.supabase.co.evil.com` 后缀攻击 |
| `docs/ui-2.3/PRODUCTION_ACCEPTANCE_PLAN.md` | 重写为可逐条执行：预检（只读）、token 获取、逐条 RLS、中止/回滚、软删清理、结果模板 |
| `docs/ui-2.3/DEVICE_TEST_CHECKLIST.md` | 新增真机验收清单（自动五段 + 手动走查 + TalkBack + 性能 + 记录模板） |
| `test/ambient_background3_test.dart` | paint-cost 探针改为 warm-up + best-frame 门控，消除全量并发下的间歇失败（修复前 2/4 复现，修复后连续 2 次全绿） |

### 2.3 门禁实测（本轮）

| 命令 | 结果 |
| --- | --- |
| `flutter analyze --no-pub` | **No issues found!** (52.7s) |
| `flutter test --no-pub` | **907 passed / 13 skipped**，连续 2 次通过 |
| `pwsh -File tool/ui23_release_guard_test.ps1` | **11 / 11 BLOCKED** |
| 秘密扫描（`git grep`：`sb_secret_` / `service_role` / `eyJ…` / `.env` / keystore） | 当前树无真实密钥；`service_role` 仅出现在迁移/测试断言/守卫/文档；无 `.env`/`.jks`/`.keystore` 被跟踪；设备日志干净 |

### 2.4 守卫审计结论（无绕过）

- `-AllowLocalStack` 只对**本地主机**生效，产物强制 `NOT-SHIPPABLE-` 前缀；生产主机校验（https、`*.supabase.co`、key≠本地栈 key）**不受该开关影响**。
- 本地主机识别覆盖：`localhost` / `127.0.0.1` / `0.0.0.0` / `::1` / `::` / `10.0.2.2` / `10.0.3.2` / `10.0.2.15` / `192.168.*` / `*.local`；新增 `[::1]` 与 `localhost.` 归一化。
- .NET 已把 `127.1` / `0x7f.0.0.1` / `2130706433` 规范化为 `127.0.0.1`，无需额外处理。
- 密钥检查：`sb_secret_*` → 拒；JWT payload `"role":"service_role"` → 拒；含 `service_role` → 拒；本地栈 publishable key → 拒。密钥只从环境变量读，仅打印 sha256 前 12 位指纹。

## 3. BLOCKED（需外部输入，未完成）

| 项 | 原因 | 需要的输入 |
| --- | --- | --- |
| 生产业务验收 | 缺生产 anon key + 写入授权；`PRODUCTION_ACCEPTANCE_PLAN.md` 保持 **NOT EXECUTED** | 生产 `SUPABASE_URL` + `SUPABASE_ANON_KEY` + 写入授权 |
| 正式生产 APK | 按冻结规则 #7，缺生产 URL/key 时不构建、不标记 | 同上；拿到后跑 `release_build.ps1 -Verify` |

## 4. NOT VERIFIED（未验证，不冒充结果）

| 项 | 说明 |
| --- | --- |
| 真机帧率 / 内存 / 冷启动 | 脚本与清单已就绪，待接入设备；模拟器数据（SwiftShader 软件光栅）不外推 |
| 真机 TalkBack | 同上；模拟器基线仅作节点数对照 |
| 生产端实时同步 / Storage / RLS 越权 | 依赖生产凭据与授权，未执行 |

## 5. 残留风险与后续

- **真机未接入**：首台设备到位后按 `DEVICE_TEST_CHECKLIST.md` 跑一遍，补齐 §4 的数据。
- **生产发布**：拿到凭据后先 `release_build.ps1 -Verify`，再按 `PRODUCTION_ACCEPTANCE_PLAN.md` §0–§9 执行；未授权前不写生产库。
- **APK 现状**：现行构建产物为 `NOT-SHIPPABLE-…20261201-122935-release.apk`（85,003,340 B，sha256 `1DD28C5C…`），本地栈配置，不得发布。
- **测试稳定性**：`ambient_background3_test.dart` 的 paint-cost 探针已改为 best-frame 门控；若后续引入更重的测试并发，可考虑再降采样次数或拆到 `perf` 分组。

## 6. 冻结结论

UI 2.3 在 `4e84d82` 基线上**开发冻结**：功能、视觉、动效、无障碍、测试与 Release 守卫均已固化并通过本地门禁；
生产发布与真机验收作为**外部依赖**保持 BLOCKED / NOT VERIFIED，待凭据与设备到位后按既有方案执行。
