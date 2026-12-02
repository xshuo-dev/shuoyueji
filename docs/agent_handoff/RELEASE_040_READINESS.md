# 烁悦纪 0.4.0 发布就绪评估

- 日期：2026-11-02
- 版本：`versionName 0.4.0` / `versionCode 6040`（`pubspec.yaml` → `0.4.0+6040`）
- 结论：**RELEASE PARTIAL**
- 一句话理由：代码、数据库、双端同步、安全四类证据齐全且全部实测通过；**真机验收与生产写入路径未执行**（本机无设备连接、出口对 `*.supabase.co` TLS 被阻断），因此不能判定 `RELEASE READY`。

---

## 1. 门禁结论表（11 条）

| # | 门禁 | 证据 | 结论 |
| --- | --- | --- | --- |
| 1 | `flutter analyze` 零问题 | `No issues found!`（补丁后复跑 `42.0s`） | **PASS** |
| 2 | 全量自动化测试通过 | `flutter test -j 1` → `01:24 +722: All tests passed!`（补丁后复跑） | **PASS** |
| 3 | 无未关闭的 P0 | ISSUE-01（versionCode 倒挂）已修复为 6040 | **PASS** |
| 4 | 核心写入链路可靠性 | 计划/日历/评论三处幂等 + `ensureRowWritten` 防静默假成功 + 4 项幂等单测 | **PASS** |
| 5 | 双端同步实测 | `dual_sync.mjs`：34/34 checks（含 409/23505 重放、断线收敛、关闭空间失权） | **PASS** |
| 6 | 性能不退化 | 提交 RPC 3→1（解锁/跨天 3→2）、回前台 1→0、Realtime 61–276 ms；**设备侧未测** | **PARTIAL** |
| 7 | 安全与越权 | 生产只读 RLS `rls_verify.py` 25/25；本地栈 ACL/publication 一致；APK 无本地环境与密钥 | **PASS** |
| 8 | UI/UX 无阻断缺陷 | 12 处对话框补滚动；图片规范统一；13 个图标按钮缺标签为 P3 | **PASS** |
| 9 | 异常恢复 | 16 项失败模式，主干全部有处理与实测；离线写入队列缺失（ISSUE-05） | **PARTIAL** |
| 10 | 签名 APK 产出正确 | `vc 6040 > 0.3.8 的 6018` 可覆盖升级；签名证书与历史一致；无明文流量 | **PASS** |
| 11 | 真机双端验收 | `adb devices` 为空，未执行 | **NOT TESTED** |

**判定规则**：11 条中若有 `NOT TESTED` 或 `PARTIAL` 即不得判 `RELEASE READY` → 本次 **RELEASE PARTIAL**。

---

## 2. 交付物

| 项目 | 值 |
| --- | --- |
| APK 路径 | `F:\Between-Us-QA-V2-Work\release\artifacts\ShuoYueJi-v0.4.0+6040-rc-arm64-release-20261102.apk` |
| 大小 | `40,714,216` B（38.8 MB） |
| SHA-256 | `91641e6f7f6f5344a0a37f8ab3c0da0986f0acf4c4c212925bbab4ee756c0382` |
| versionName | `0.4.0` |
| versionCode | `6040`（实测 `aapt2 dump badging`） |
| applicationId | `com.peakvision.between_us` |
| 应用名 | `烁悦纪` |
| minSdk / targetSdk | 24 / 36 |
| 原生库 | `arm64-v8a`（主）+ `armeabi-v7a`/`x86_64`（插件桩） |
| 签名 | `Verifies`；v2 scheme `true`（v1/v3/v3.1/v4 `false`） |
| 证书 DN | `CN=PeakVision Between Us, OU=App, O=PeakVision, L=Wuhan, ST=Hubei, C=CN` |
| 证书 SHA-256 | `61277bce57e38eb049dc525d5ea2b62247099279070ec27ceacb949c0f315b75`（与 0.3.7/0.3.8/0.3.9 同证书） |
| 覆盖升级 | 可覆盖 `0.3.8`（vc 6018）及更早全部包（最高历史 vc 6018） |
| 旧包保护 | `dist/*`、`release-delivery/*` mtime 未变（脚本核对） |
| 内嵌配置 | 生产 URL 命中 7；`10.0.2.2:54321` 0、本地 JWT secret 0、`service_role` 0、`sb_secret_` 0 |
| 明文流量 | Manifest 未声明 `usesCleartextTraffic`（targetSdk 36 默认禁止） |

> 说明：本轮先用同一版本号构建过一版（`13157063…`），随后补入「12 处对话框滚动」修复，**已重新构建并覆盖为最终的 `91641e6f…`**，交付以本表为准。

---

## 3. 版本号事故复盘（ISSUE-01）

| 事实 | 值 |
| --- | --- |
| 0.3.8 线上包 | `dist/Between-Us-0.3.8-烁悦纪-local-first-arm64-signed-20261102.apk` → `versionCode 6018` |
| 0.3.9 | `0.3.9+4019` → `versionCode 4019`（**低于 6018，无法覆盖升级**） |
| 根因 | 0.3.8 使用 `--split-per-abi`（arm64 偏移 +2000），0.3.9/0.4.0 使用单 APK 构建，基础 versionCode 直接生效 |
| 处理 | 0.4.0 直接采用 `6040`，高于历史最高 6018，且留出余量 |

**后续规则**：每次发版前必须 `aapt2 dump badging` 实测新包与历史最高 versionCode 并记录，不得凭 `pubspec` 递增推断。

---

## 4. 发布步骤（供执行者）

1. 确认目标设备已连接：`adb devices -l`（当前为空）。
2. 覆盖安装（保留用户数据，**不卸载、不清数据**）：
   ```powershell
   powershell -File F:\Between-Us-QA-V2-Work\release\device_acceptance.ps1 `
     -Serial <序列号> `
     -Apk "F:\Between-Us-QA-V2-Work\release\artifacts\ShuoYueJi-v0.4.0+6040-rc-arm64-release-20261102.apk"
   ```
   脚本只执行 `adb install -r`，无 `uninstall` / `pm clear` 分支；序列号不在线会 `exit 2` 并打印 `ABORT`。
3. 按脚本末尾打印的 12 项人工清单逐项验收（登录、双人绑定、首页、问答、解锁、评论、Realtime、断网重连、后台恢复、历史分页、月历、图片/随记回归、北京跨日）。
4. 通过后再走生产联调：`node F:\Between-Us-QA-V2-Work\release\prod_probe.mjs`（需网络可达 `*.supabase.co`）。
5. 两项都通过后，可将结论升级为 `RELEASE READY`。

---

## 5. 回滚

| 层级 | 方案 |
| --- | --- |
| 客户端 | 保留 0.3.8 安装包，必要时回装（vc 6018 < 6040，属**降级安装**，需先卸载或 `-d` 允许降级；须提示用户数据风险） |
| 数据库 | 本轮 **未执行任何生产迁移**，无需回滚；v031/v032/v033 已于 2026-10-28 上线并有独立发布记录与备份 |
| 配置 | 未改动 Supabase 项目配置、Storage 策略、RLS |

---

## 6. 未完成项（阻塞 READY 的原因）

| 项目 | 状态 | 解除条件 |
| --- | --- | --- |
| vivo 真机验收 | NOT TESTED | 连接设备后执行 `device_acceptance.ps1` |
| Redmi 真机验收 | NOT TESTED | 同上（第二个序列号） |
| 生产写入路径联调 | NOT TESTED | 网络可达 `*.supabase.co` 后执行 `prod_probe.mjs` |
| 生产 Realtime 运行时 | NOT TESTED | 同上 |
| 设备性能（启动/帧率/内存/耗电） | NOT TESTED | 真机 profile 模式取数 |

---

## 7. 风险清单

| ID | 级别 | 风险 | 影响 |
| --- | --- | --- | --- |
| ISSUE-05 | P1 | 计划/随记无离线写入队列 | 弱网体验，需手动重试 |
| ISSUE-06 | P2 | 双端并发为 LWW | 同时编辑可能覆盖 |
| ISSUE-08 | P2 | 快照明文落盘 | 设备侧隐私 |
| ISSUE-09 | P2 | 签名 URL 24 h | 缓存字节短期可离线读 |
| ISSUE-11 | P3 | 13 个图标按钮无标签 | 无障碍 |
| — | P2 | 无崩溃可观测 | 线上问题定位困难 |

---

## 8. 最终结论

**RELEASE PARTIAL**

- 已达成：数据库安全与权限（生产只读 25/25）、双端同步（34/34）、数据可靠性（三处幂等 + 单测）、722 项自动化测试全绿、`flutter analyze` 零问题、签名 APK 可覆盖升级且不含敏感信息。
- 未达成：真机双端验收、生产写入路径与托管 Realtime 验证。
- 只要补齐 §6 的前两项，即可将结论升级为 `RELEASE READY`；在此之前不建议对外宣称「已完成真机验收」。
