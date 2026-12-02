# 烁悦纪 0.6.0 最终总验收（Phase 5）

- 验收日期：2026-11-02（Asia/Shanghai）
- 验收对象：v0.6.0（`versionCode 6600`，`versionName 0.6.0`）
- 仓库：`F:\Between-Us`（`git log -1` = `e7ca7da`，工作区 154 条未提交改动，**未提交 Git**）
- 生产项目：`jkkwbguoslsndjepcrlw`（本机出口对 `*.supabase.co` 为 TLS RST，生产 HTTP 联调不可达）
- 本次验收纪律：**未修改真实用户数据、未执行任何生产迁移、未卸载现有应用、未清除任何真实设备数据、未覆盖历史 APK、未提交 Git**；所有写入只发生在本机隔离 Supabase 栈与一次性 x86_64 模拟器。

## 1. 结论

**RELEASE PARTIAL**

强门禁中 **8 项 PASS、3 项 FAIL、2 项 BLOCKED**（见第 4 节逐项表）。可以宣布 RELEASE READY 的前提是全部强门禁 PASS；当前尚未满足：

- **FAIL**：数据导出在 200 条上限处静默截断（实测 250 条时丢失 50 条活数据）；
- **FAIL**：导出未覆盖评论、纪念日、每日问答，且无恢复（导入）实现；
- **FAIL**：历史 0.3.8 → 0.3.9 升级链因 `versionCode` 倒挂被系统拒绝（历史版本缺陷，0.6.0 已覆盖全部旧版本）；
- **BLOCKED**：vivo / Redmi 真机安装与功能验收（无设备连接）；
- **BLOCKED**：生产环境 HTTP/RLS 联调（本机出口阻断 `*.supabase.co`）；
- 另有 1 项 **NOT TESTED**：应用在真机上的运行时行为（模拟器只有 arm64 应用库，无法启动 release 包）。

## 2. 验收范围与方法

| 编号 | 验收项 | 方法 | 可执行性 |
| --- | --- | --- | --- |
| G1 | 六版本 → 0.6.0 覆盖升级 | 本机 x86_64 模拟器（API 35）逐版本 `adb install -r` + 版本号与数据目录比对 | 已执行 |
| G2 | 双端同步 + Supabase 联调 | 本地真实栈（PostgREST/GoTrue/Realtime）+ 两个真实 JWT 用户 + 真实 WebSocket | 已执行 |
| G3 | 全功能回归 | `flutter analyze` + `flutter test -j 1` | 已执行 |
| G4 | 数据完整性 | 幂等重放、并发写入、软删除、关闭空间、清理后残留 | 已执行 |
| G5 | 隐私隔离 | RLS/Storage 策略、未解锁答案、通知正文、缓存隔离、导出脱敏 | 已执行（静态 + 本地栈实测） |
| G6 | 异常恢复 | 离线写入队列、草稿恢复、断线重连、失败重试、退出清理 | 已执行（单测 + harness） |
| G7 | 导出审计 | 独立脚本 `export_audit.mjs` 复现 200 条上限与缺失类型 | 已执行 |
| G8 | 0.6.0 交付标准 | 对照 m02380 定义的完整交付标准逐条核对 | 已执行 |
| G9 | 真机验收 | vivo / Redmi | 不可执行（无设备） |
| G10 | 生产联调 | 生产 PostgREST/Auth/Realtime | 不可执行（网络阻断） |

证据脚本（均为本次新增，仓库外）：

- `F:\Between-Us-QA-V2-Work\release\dual_sync.mjs`（双端同步 34 项）
- `F:\Between-Us-QA-V2-Work\release\export_audit.mjs`（导出上限与范围 10 项）
- `F:\Between-Us-QA-V2-Work\release\upgrade_chain.sh`（六版本安装链）
- `F:\Between-Us-QA-V2-Work\release\upgrade_preserve.sh`（数据保留）
- `F:\Between-Us-QA-V2-Work\release\verify_export.py`（导出产物独立校验，13/13）
- `F:\Between-Us-QA-V2-Work\release\device_acceptance.ps1`（真机入口，本轮未执行）

## 3. 环境

| 项目 | 值 |
| --- | --- |
| 本地 Supabase API | `http://127.0.0.1:54321` |
| 本地 DB | `postgresql://postgres@127.0.0.1:54322/postgres` |
| 本地栈组件 | `supabase_db/rest/auth/realtime/storage/kong_between_us`（`supabase_vector_between_us` 反复重启为既有问题，与本版本无关） |
| 模拟器 | AVD `between_us_api35`（Android 15 / API 35，`x86_64`，WHPX 加速），以 `adb root` 读取应用私有目录 |
| 真机 | 未连接（`adb devices` 空） |
| 生产 HTTP | `https://jkkwbguoslsndjepcrlw.supabase.co/auth/v1/health` → 连接被重置（`prod_http=000`）；`api.supabase.com` 仍可达（401）→ 仅 Management API 可用 |

## 4. 逐项验收结果

### 4.1 G1 覆盖升级链 —— PASS（含 1 项历史 FAIL）

**历史安装包清点（本次实测，全部同一签名证书 `61277bce57e38eb049dc525d5ea2b62247099279070ec27ceacb949c0f315b75`，同一 `applicationId com.peakvision.between_us`）**

| 版本 | versionCode | minSdk | ABI | 文件 |
| --- | --- | --- | --- | --- |
| 0.3.4 | 4014 | 24 | arm64/armeabi/x86_64 | `release-delivery/ShuoYueJi-Release-20261026.apk` |
| 0.3.6 | 4016 | 24 | 同上 | `release-delivery/ShuoYueJi-Notifications-Release-Candidate.apk` |
| 0.3.7 | 4017 | 24 | 同上 | `release-delivery/ShuoYueJi-Phase-D1-Release-Candidate.apk` |
| 0.3.8 | 6018 | 24 | arm64-v8a | `dist/Between-Us-0.3.8-烁悦纪-local-first-arm64-signed-20261102.apk` |
| 0.3.9 | 4019 | 24 | arm64/armeabi/x86_64 | `F:\Between-Us-QA-V2-Work\release\artifacts\ShuoYueJi-v0.3.9+4019-image-standard-arm64-release-20261102.apk` |
| 0.4.0 | 6400 | 24 | 同上 | `dist/releases/0.4.0/` |
| 0.4.1 | 6401 | 24 | 同上 | `dist/releases/0.4.1/` |
| 0.5.0 | 6500 | 24 | 同上 | `dist/releases/0.5.0/` |
| **0.6.0** | **6600** | 24 | 同上 | `dist/releases/0.6.0/ShuoYueJi-v0.6.0+6600-arm64-release.apk` |

**六条升级路径实测（模拟器 `adb install -r`，均输出 `Success`，安装后 `versionCode=6600`、`versionName=0.6.0`）**

| 起点 | 结果 | 应用数据目录保留 |
| --- | --- | --- |
| 0.3.7 (4017) | PASS | PASS（`kept-0.3.7` 文件升级后仍在） |
| 0.3.8 (6018) | PASS | PASS（`phase5-marker` 升级后仍在，升级前后 `versionCode 6018 → 6600`） |
| 0.3.9 (4019) | PASS | PASS（`kept-0.3.9`） |
| 0.4.0 (6400) | PASS | PASS（`kept-0.4.0`） |
| 0.4.1 (6401) | PASS | PASS（`kept-0.4.1`） |
| 0.5.0 (6500) | PASS | PASS（`kept-0.5.0`） |

**历史缺陷（FAIL，已记录）**：`0.3.8 (6018) → 0.3.9 (4019)` 为版本号倒挂，实测被系统拒绝：
`Failure [INSTALL_FAILED_VERSION_DOWNGRADE: Downgrade detected: Update version code 4019 is older than current 6018]`。
0.6.0 的 `6600` 高于全部历史包，因此六条路径均可直达 0.6.0，该缺陷只影响已装 0.3.8 的设备在当时升级到 0.3.9。

**限制说明（NOT TESTED）**：模拟器为 `x86_64`，而 0.6.0 release 包仅内置 `arm64-v8a` 的 `libapp.so`/`libflutter.so`（`armeabi-v7a`、`x86_64` 只有插件库），因此**只能验证安装与数据保留，不能验证应用运行时**。运行时行为必须在 arm64 真机上验收。

### 4.2 G2 双端同步与 Supabase 联调 —— PASS（有可复现的测试抖动）

`dual_sync.mjs` 共 34 项，本地真实栈实测 4 次：`32/34`、`34/34`、`34/34`、`34/34`。

| 证据 | 结果 |
| --- | --- |
| A 建空间 → 邀请码 → B 加入，双方恰好 2 名活跃成员 | PASS |
| A 建计划（携带客户端 id）→ B 立即可读 | PASS |
| 同 id 重放 → `409 / code=23505`，表中仍 1 行 | PASS（幂等） |
| B 订阅 `plans` 后 A 改标题 → B 收到事件（196–204 ms），一次编辑仅 1 个事件 | PASS（首跑曾 2 项失败，见下） |
| `notes` 插入 200 ms / 修改 276 ms 送达 | PASS |
| A 评论 → B 回复 → A 收到 61 ms；`notifications` 生成 1 行且**不含评论正文** | PASS |
| B 断线 → A 改标题 → B 重连后按 REST 收敛 | PASS |
| A/B 并发 PATCH → 双 204，最终单一状态（LWW） | PASS |
| 关闭空间后：读取 0 行、写入 `403/42501`、事件 0 | PASS |
| 清理后 `spaces=0 users=0` | PASS |

**抖动（PARTIAL 说明）**：首次运行有 2 项失败（`B receives the plan update over Realtime`、`one edit produces exactly one event`），随后 3 次全绿。根因是 Realtime 订阅建立后的首事件竞态（harness 已 `sleep(400)` 预热，建议提高到 700–800 ms）。**这是测试脚本的时序敏感性，不是产品缺陷**，但需要在报告与后续回归中记录为 flaky。

### 4.3 G3 全功能回归 —— PASS

- `flutter analyze` → `No issues found! (40.5s)`
- `flutter test -j 1` → **798 passed, 1 skipped**（skipped 为需显式开启的样例导出用例）
- 新增覆盖：`write_outbox_test`（12）、`composer_draft_store_test`（10）、`page_states_test`（11）、`memory_search_test`（17）、`on_this_day_test`（12）、`data_export_test`（9）、`sync_health_test`（6）

### 4.4 G4 数据完整性 —— PASS（导出除外，见 4.7）

- 写入幂等：计划 / 随记 / 日历事件 / 每日问答评论均使用客户端 id，重试不产生重复行（`23505` 视为成功）。
- 离线写入队列：`WriteOutbox`（容量 200、最多 5 次尝试、按用户+空间隔离、登出清理）+ 网络恢复后重放，单测 12 项。
- 草稿恢复：`ComposerDraftStore`（防抖 700 ms、空白即清、按用户|空间隔离），单测 10 项。
- 删除语义：软删除保留行、离开列表、评论回复保留；harness 实测 `comments survive the archive`。
- 空间关闭：数据不删、访问被拒（0 行 / 403 / 0 事件）。

### 4.5 G5 隐私隔离 —— PASS

- `lib/` 无裸 `print(`；`debugPrint` 仅用于异常与公开 URL，无 token/正文/签名 URL。
- Storage 桶策略齐全（`note_images`、`couple_covers`、封面相册）；签名 URL 24 h + 10 min 提前刷新，仅内存缓存。
- 缓存隔离：`MediaCache`/`SignedUrlCache` 按 `u:<userId>/s:<spaceId>` 作用域，切换时定向清理旧前缀；登出清理全部解码缓存与快照。
- 未解锁答案：`daily_answers_unlocked` 要求当前空间恰两名活跃成员且双方均已作答；非成员调用返回 `42501 not an active couple member`；导出路径从不读取答案。
- 通知正文不含评论内容（实测 0 行命中）。

### 4.6 G6 异常恢复 —— PASS（覆盖面见限制）

- 120 s 超时重试、401/403/429/5xx 错误分流、失败提示不假装成功（计划对话框保持打开并提示重试，幂等测试覆盖）。
- 断线重连：Realtime 重连后由 REST 收敛（harness `B converges by re-reading after the outage`）。
- 强杀/冷启动：本地优先快照按用户+空间隔离加载；草稿可从 SharedPreferences 恢复。
- **限制**：无真机弱网注入（飞行模式/丢包）实测，标 PARTIAL 项见第 5 节。

### 4.7 G7 数据导出审计 —— FAIL（三个必须修的问题）

`export_audit.mjs` 在隔离栈内构造 250 条随记（其中 5 条软删除）后实测 **10/10 检查完成**，结论如下：

| 审计点 | 实测结果 | 判定 |
| --- | --- | --- |
| 200 条上限 | App 形状的查询 `limit=200&offset=0` 恰好返回 **200** 行；表内共 **250** 行；第二页（`offset=200`）还有 **50** 行 → **静默丢失 20% 活数据** | **FAIL（P1，静默数据丢失）** |
| 分页 | 导出实现只请求一次（`export_flow.dart:60-68` 固定 `limit: 200, offset: 0`），无游标循环 | FAIL |
| 软删除行占用预算 | 软删除由 builder 事后过滤，但仍先被计入 200 预算（数据集中恰好落在第 200 行之后，故本次未额外减少条数） | 记录 |
| 图片 | 只导出对象路径，不打包字节（`image_paths` 数组，无 base64/URL） | 符合设计，PARTIAL（无图片文件） |
| 数据类型覆盖 | 只导出 `notes` + `plans`；**评论、纪念日、每日问答（含历史题目与双方答案）完全未导出**（代码注释已承认，`export_flow.dart:38-39`） | **FAIL（覆盖不足）** |
| 校验算法 | FNV-1a 64 位（BigInt 无符号实现，校验值严格覆盖 `entries.json` 写入字节），Python 独立实现复核 **13/13 PASS** | PASS（但**非密码学摘要**，报告已声明） |
| 恢复能力 | 无导入/恢复实现，仅有独立校验脚本 `verify_export.py`；无「恢复不重复建记录」验证 | **FAIL（无恢复路径）** |
| 临时文件与清理 | 导出落在应用文档目录 `exports/<时间戳>/`，无自动清理策略（需用户手动删除）；不上传第三方 | PARTIAL |

### 4.8 G8 0.6.0 交付标准核对

| 标准（m02380 定义） | 状态 | 依据 |
| --- | --- | --- |
| 四版本均独立 APK + SHA-256 + 测试摘要 + 交付说明 | PASS | `dist/releases/{0.4.0,0.4.1,0.5.0,0.6.0}/` |
| 版本号严格递增且高于历史 | PASS | 6400 < 6401 < 6500 < 6600，且 6600 > 6018（历史最高） |
| 同一签名证书、同一 applicationId | PASS | 九个 APK 证书指纹一致 |
| 每版 `flutter analyze` + `flutter test` 门禁 | PASS | 793→798 用例，analyze 干净 |
| 不得虚构真机测试 | PASS（未虚构） | 真机项一律标 BLOCKED |
| 导出包含「随记/计划/评论/纪念日/每日问答/图片」 | **FAIL** | 仅随记 + 计划，图片仅路径 |
| 导出不泄露未解锁答案 | PASS | 代码路径不读取答案表；单测断言无 `partner_answer` |
| 同步健康中心不暴露 Token/密钥 | PASS | 仅计数与相对时间；单测断言无敏感串 |
| 迁移兼容（0.3.7→0.6.0 覆盖升级不清数据） | PASS | 六条路径 + 数据目录保留实证 |
| 真机全功能验收 | BLOCKED | 无 vivo / Redmi 连接 |

## 5. 剩余缺陷与风险

| 级别 | 项 | 说明 | 建议 |
| --- | --- | --- | --- |
| P1 | 导出 200 条静默截断 | 实测丢 20% 活数据，用户无从得知 | 改为游标分页循环 + 导出条数与总数比对 + 超限提示 |
| P1 | 导出覆盖不足 | 评论 / 纪念日 / 每日问答 / 图片字节均缺失 | 分阶段补：评论与纪念日易加；图片需先定打包策略 |
| P1 | 无恢复（导入）能力 | 只有导出与校验，无法回灌 | 设计导入流程 + 隔离库验证 + 生产恢复需独立审批与回滚 |
| P2 | 0.3.8 → 0.3.9 版本倒挂 | 历史缺陷，系统拒绝降级 | 已在 0.6.0 修正；文档中标注该版本不可作为升级基线 |
| P2 | FNV-1a 非密码学摘要 | 无法防篡改 | 引入 `crypto` 包或改为 SHA-256（需新增依赖，需审批） |
| P2 | 双端同步 harness flaky | Realtime 首事件约 25%/run 失败 | 预热 700–800 ms；重试 1 次；CI 中以 3 次取多数 |
| P2 | 无导出文件清理 | 私密数据长期驻留应用文档目录 | 增加保留策略与「删除导出」入口 |
| P3 | `export-sample` 用例默认跳过 | 需 `EXPORT_SAMPLE_DIR` 门控 | 在 CI 中显式开启 |
| P3 | 模拟器无法运行 release 包 | `x86_64` 缺 `libflutter/libapp` | 属预期；真机验收不可替代 |

## 6. 需人工执行的操作（BLOCKED 项解除步骤）

**A. 真机验收（vivo / Redmi）**

1. 设备开启 USB 调试并授权，`adb devices -l` 应看到序列号；
2. 先装 0.3.7 或 0.3.8 历史包：`adb install -r <历史 APK>`；
3. 登录并产生数据（一条随记 + 一条计划 + 一条评论），记录 versionCode；
4. 覆盖安装 0.6.0：`adb install -r F:\Between-Us\dist\releases\0.6.0\ShuoYueJi-v0.6.0+6600-arm64-release.apk`；
5. 打开应用核对：既有数据仍在、无重复行、图片比例正常、Realtime 双端同步、通知深链跳转、历史分页与月历、导出与同步健康中心；
6. 断网 → 写随记/计划 → 恢复网络 → 确认队列重放且不重复（同步健康中心可见待同步数）；
7. 结果填入本文件第 4 节 G9 行；可使用 `device_acceptance.ps1 -Serial <序列号>` 自动采集。

**B. 生产联调**

1. 在可访问 `*.supabase.co` 的网络环境运行 `node prod_probe.mjs`（脚本已就绪，含 dry-run）；
2. 使用专用测试情侣账号，仅在测试空间内操作；
3. 重点核对：未解锁答案不可读、解锁后互见、Realtime 收事件、评论锁定与软删除、非成员 403；
4. 结束后按脚本输出的清理 SQL 删除测试数据（**需单独获批后执行**）。

## 7. 结论与走向

- 本版本**数据库侧与客户端功能侧在隔离环境全部通过**：798 项测试、双端同步 34 项、导出校验 13/13、六版本升级链 6/6；
- **数据长期保障（0.6.0 的核心承诺）尚未达标**：导出截断、覆盖不足、无恢复路径，三项均为 P1；
- 真机与生产两条强门禁仍为 BLOCKED。

因此维持 **RELEASE PARTIAL**。建议顺序：

1. 修复导出三项 P1（分页、覆盖、恢复），补对应自动化测试；
2. 在真机完成第 6 节 A 的验收；
3. 网络可达后完成第 6 节 B 的生产联调；
4. 上述全部通过后，再宣布 **RELEASE READY**。

---

附录：证据文件位置

- 本地栈与 harness 输出：`F:\Between-Us-QA-V2-Work\release\`（`dual_sync.mjs`、`export_audit.mjs`、`upgrade_chain.sh`、`upgrade_preserve.sh`、`verify_export.py`、`device_acceptance.ps1`）
- 交付物：`F:\Between-Us\dist\releases\{0.4.0,0.4.1,0.5.0,0.6.0}\`
- 历史报告：`docs/agent_handoff/releases/{ROADMAP_040_TO_060,RELEASE_040_REPORT,RELEASE_041_REPORT,RELEASE_050_REPORT,RELEASE_060_REPORT,RELEASE_060_ACCEPTANCE}.md`

---

## 11. v0.6.1 复查（2026-11-02 追加，不替换上文 0.6.0 结论）

0.6.1（`versionCode 6601`）是针对本文第 1 节三项 **FAIL** 的定向修复，详细证据见 `docs/agent_handoff/releases/RELEASE_061_REPORT.md`。本节只记录对第 4 节门禁结论的更新。

| 门禁项 | 0.6.0 状态 | 0.6.1 状态 | 证据 |
| --- | --- | --- | --- |
| 导出分页无截断 | FAIL（250 行只导出 200 行） | **PASS** | `ExportPager`：250/500/1001 条 = 2/3/6 页且 `complete=true`（`test/data_export_test.dart`）；`pageSize:50` + 250 条 = 5 页 |
| 导出覆盖（评论/纪念日/每日问答/图片） | FAIL | **PASS** | 五类条目进入 `entries.json`，manifest `counts` 一致；图片真实下载写盘并登记 sha256；缺附件 `complete=false` |
| 导出校验与恢复能力 | FAIL（无） | **PASS（脚本级）** | `tools/restore_verify.mjs`：离线校验 + 隔离库 `qa_with032` 事务内恢复与回滚，**30/30 PASS `VERIFY=OK`**，重放幂等；App 内导入仍属后续版本 |
| 双端同步稳定 | PASS（约 25% 概率首轮 32/34） | **PASS（稳定）** | `dual_sync.mjs` 修复订阅就绪探测后，**38/38 × 连续 4 次** |
| 全量回归 | PASS | **PASS** | `flutter analyze` 无问题；`flutter test -j 1` → **805 passed, 1 skipped** |
| 历史 0.3.8 → 0.3.9 倒挂 | FAIL | **FAIL（不可回溯）** | 历史 APK 已发布；0.6.1=6601 高于全部历史版本，任意旧版可直升 0.6.1 |
| vivo / Redmi 真机 | BLOCKED | **BLOCKED** | `adb devices` 无设备，未安装；需连接设备后执行 `device_acceptance.ps1` |
| 生产 HTTP / Realtime 联调 | BLOCKED | **BLOCKED** | 本机到 `*.supabase.co` TLS 仍 RST（`prod_http=000`） |
| 设备侧 0.6.x 覆盖安装 | NOT TESTED | **NOT TESTED** | 模拟器已关闭，未重跑 0.6.0 → 0.6.1；上一轮 6 条链路到 0.6.0 的证据仍有效 |

交付物：`F:\Between-Us\dist\releases\0.6.1\`（APK `40,911,524 B`，SHA-256 `c60f9032abf4d27e6e304a5f2c07dc65103e9a9a7930b3cce2ce21b6d723f0e7`，`versionCode 6601`，V2 签名，证书 SHA-256 `61277bce…15b75` 与历史一致）。

**更新后的结论：仍为 `RELEASE PARTIAL`。** 三项 FAIL 已修复两项（导出截断、覆盖与恢复），第三项（历史 versionCode 倒挂）不可回溯；剩余 BLOCKED / NOT TESTED 项（真机、生产联调、设备侧 0.6.1 覆盖安装）未变。

---

## 12. 0.6.0 → 0.6.1 覆盖升级与运行时补充验收（2026-11-02 追加，用户授权启动模拟器）

环境：AVD `between_us_api35`（`ro.product.cpu.abi=x86_64`、`ro.build.version.sdk=35`、`product=sdk_gphone64_x86_64`、`userdebug`、`adb root` 可用）。**全程未卸载应用、未执行 `pm clear`、未清除任何数据、未覆盖历史 APK。**

### 12.1 APK 差异实证（确认 0.6.1 新代码已编入二进制）

| 项 | 0.6.0 | 0.6.1 |
| --- | --- | --- |
| APK SHA-256 | `2956443b4d4a2679739bbdc22af9f4796ab580f5b60b9393c81541e54efc981a` | `c60f9032abf4d27e6e304a5f2c07dc65103e9a9a7930b3cce2ce21b6d723f0e7` |
| 大小 / versionCode | 40,911,524 B / **6600** | 40,911,524 B / **6601** |
| `lib/arm64-v8a/libapp.so` SHA-256 | `87dd3da9bc03c038…` | `32eb1f521e7fbb6b…`（AOT 快照已变） |
| AOT 内新符号 | 无 `export_pager` / `ExportPager` / `restore_verify` / `completeness` | **各命中 1 次**；`sha256` 命中 2→5；`0.6.1` 命中 1 |
| 签名证书 | `61277bce…15b75` | 同（可覆盖升级） |
| ABI 目录 | arm64 实体 + armeabi/x86_64 仅插件库 | 同 |

结论：新代码（分页器、导出 v2、校验器）确实编译进了 0.6.1 的 AOT 快照，不是只改版本号。

### 12.2 覆盖升级与数据保留（PASS）

- 起点：应用未安装 → 安装 0.6.0（`Success`，`versionCode=6600`，`dataDir=/data/user/0/com.peakvision.between_us`，`appId=10209`）。
- 以正确属主写入标记：`files/upgrade_probe.txt`（`upgrade-probe v0.6.0 6600`）+ `shared_prefs/upgrade_probe.xml`。
- `adb install -r` 0.6.1 → `Success`，`versionCode=6601`、`versionName=0.6.1`，**两个标记文件内容与字节均保留**。
- 额外证据：模拟器重启后标记仍在；再以同版本同证书的 x86_64 测试包 `install -r` 覆盖，标记仍保留。
- **首次尝试曾失败（已定位为我自己的人为错误）**：第一次 `install -r` 前我把数据目录 `chown` 到错误 uid（10234，实际为 10209），导致安装器判定无法继承数据而清空目录（logcat 可见 `installer_clear_app_data`）。改用正确属主 10209 重做后数据完整保留。**这不是产品缺陷**。

### 12.3 正式 arm64 包的运行时（NOT TESTED，ABI 不兼容）

在 x86_64 模拟器上官方 arm64 包可安装，但启动即崩溃，证据（logcat）：

```
dlopen failed: "/data/data/com.peakvision.between_us/app_lib/libflutter.so" is for EM_AARCH64 (183) instead of EM_X86_64 (62)
E AndroidRuntime: FATAL EXCEPTION: main … UnsatisfiedLinkError
```

因此**不把安装成功当作运行时 PASS**。

### 12.4 同源码同版本 x86_64 测试包运行时（仅隔离验证，不替代正式包）

- 构建：`flutter build apk --release --target-platform android-x64`（同 commit、同 `0.6.1+6601`、同 release 证书、同生产 dart-define）→ `build/x86_64-test/ShuoYueJi-v0.6.1+6601-x86_64-TESTONLY-release.apk`，42,471,534 B，SHA-256 `c7342191246eb91b41b2f24154256d7cfc088e0c2d6e1df52acab9a092472dd4`，含 `lib/x86_64/{libapp,libflutter,libdartjni,libdatastore_shared_counter}.so`。**未进入 `dist/releases`，不作为发布物。**
- 覆盖安装到 6601（同证书同版本）成功，数据标记保留。
- 启动：`am start -W` 成功（`TotalTime=2149ms`），进程存活，引擎装载 `lib/x86_64/libflutter.so` ok，日志：
  `[Perf] main_start=0ms` / `[Supabase] Initialized with url=https://jkkwbguoslsndjepcrlw.supabase.co` / `[Supabase] Bootstrap ready=true auth=unauthenticated reason=none` / `[Perf] signin_screen_first_build=413ms`。
- 首屏渲染：登录页完整呈现（欢迎回来 / 邮箱 / 密码登录 与 验证码登录 切换 / 登录 / 注册入口），截图 `build/x86_64-test/evidence/launch-signin.png`。
- **登录恢复 / 页面加载 / 导出 / 异常恢复：NOT TESTED**——模拟器无外网（`ping 1.1.1.1` 100% 丢包，`*.supabase.co` 不可达），无法建立会话；未使用生产账号，也未在生产创建任何数据。

### 12.5 数据导出完整性与 SHA-256（PASS）

重新生成一份**五类齐全**的样例导出（`EXPORT_SAMPLE_DIR` 门控用例）：
`F:\Between-Us-QA-V2-Work\release\export-sample-v3\exports\20261102-123000`

| 项 | 实测 |
| --- | --- |
| format / app / 算法 | `2.0` / `0.6.1` / `sha256` |
| counts | note 2、plan 1、comment 1、anniversary 1、daily_qa 1（共 6 条，kinds 全覆盖） |
| 图片 | `image_reference_count=2`、`attachment_count=2`，实际写盘 `attachments/14a815d7d433118e.jpg`(18 B)、`attachments/3ef9396541a5d173.png`(25 B) |
| 校验和 | `entries.json` 自身 sha256 `fd4f…`→ 与 manifest `checksum["entries.json"]` 一致；`files[]` 内每个路径的 sha256 与字节数逐一复核 **全部一致** |
| 隐私 | 条目中无 `partner_answer`、无签名 URL、无 JWT |
| 离线校验 | `node tools/restore_verify.mjs --verify <dir>` → **25/25 PASS `VERIFY=OK`** |
| 隔离恢复 | `--apply --container qa-v2-test --db qa_with032 --allow-db qa_with032` → **32/32 PASS**：`replay inserted notes inside the transaction | 2`、`restored counts equal bundle counts | notes=2 plans=1`、`restore pass 2 idempotent`、`database unchanged after rollback` |

本轮同时修掉两个工具侧缺陷：`restore_verify.mjs` 的 UUID 断言未考虑 `daily_qa` 的 `<date>:<uuid>` 复合 id（导致误报 FAIL）；样例夹具原先只含 note/plan，无法验证五类覆盖。

**恢复映射仍有缺口（如实记录）**：`--apply` 目前只回填 `notes` 与 `plans`，`comment` / `anniversary` / `daily_qa` 尚未生成恢复 SQL（导出已包含它们，恢复未覆盖）。

### 12.6 本节结论

- 安装兼容性：**PASS**（0.6.0 → 0.6.1 覆盖安装成功，版本 6601）
- 数据保留：**PASS**（标记文件、shared_prefs 跨升级、跨重启保留）
- 正式包运行时：**NOT TESTED**（arm64 AOT 无法在 x86_64 模拟器运行，日志已取证）
- 隔离测试包运行时：**PARTIAL PASS**（启动与首屏渲染通过；登录/页面/导出未测，因模拟器无外网）
- 导出完整性/附件/SHA-256：**PASS**（离线 25/25、隔离恢复 32/32）
- 真机（vivo / Redmi）：**BLOCKED**（无设备）
- 生产联调：**BLOCKED**（本机与模拟器均无法访问 `*.supabase.co`）

总验收结论维持 **RELEASE PARTIAL**。


## 13. v0.6.2 复查：恢复闭环（本轮追加）

本轮只补恢复能力与验收缺口，不重构其它模块；因导出 payload 与设置页调用链发生变化，按规则递增版本到 `0.6.2+6602` 并重新构建、签名、验收。

### 13.1 五类恢复映射（PASS）

`tools/restore_verify.mjs` 现在为全部五类数据生成恢复 SQL，顺序为 **anniversary → plan → note → daily_qa（先 `couple_daily_questions` 后 `couple_daily_answers`）→ comment（先根评论、后回复）**，全程 `begin … rollback` 单事务。

| 检查 | 结果 |
| --- | --- |
| 恢复事务（pass 1） | `transaction ok` |
| 幂等重放（pass 2） | `transaction ok`，两遍后状态完全一致、无重复行 |
| 事务内文档 | `RESTORED_DOC parsed`，逐类与导出比对 |
| notes / plans / comments / anniversaries / daily_qa | 2 / 1 / 2 / 1 / 1 行，逐字段一致 |
| 父子评论 | 回复 `…0014` 指向恢复后的父评论 `…0004`，`reply_to_profile_id` 保留 |
| 每日问答 | 日期、题目 id、答案文本一致；题目行先于答案行写入 |
| 附件 | 恢复后笔记图片路径与导出一致（2 条引用），磁盘字节 sha256 与 manifest 一致 |
| 回滚 | 行数与基线完全相同 |
| 总计 | **48/48 PASS `VERIFY=OK`** |

### 13.2 目标库身份校验（PASS）

恢复前强制校验，任一不满足即 FAIL 且不写库：

- 库名必须在 `--allow-db` 白名单内（默认 `qa_nov032,qa_with032`）
- `current_database()` 必须等于 `--db`
- 必须存在 `qa_test` 架构（隔离 harness 独有的身份标记）
- 题库必须已种子化（`couple_question_bank` ≥ 365 行）
- 导出的情侣空间必须存在于目标库，且恰有 2 名活跃成员
- 库名不得含 `prod` / `live` / `main` 等生产样式关键字

实测输出：`target database identity readable | qa_with032 (qa_test schema, bank=365)`、`target name is not production-like | qa_with032`。

### 13.3 真实图片夹具（PASS）

`test/fixtures/export_images/` 下为**可解码的真实图片**：`couple-sunset.jpg`（JPEG 640×480，15297 B）、`couple-ornament.png`（PNG 512×512 RGBA，8598 B）。样例导出跑出 `export-sample-v5`：

| 项 | 实测 |
| --- | --- |
| counts | note 2、plan 1、comment 2、anniversary 1、daily_qa 1 |
| 附件 | 2 个真实文件写入 `attachments/`，sha256 逐项与 manifest 一致 |
| `entries.json` | sha256 与 manifest `checksum` 一致 |
| 隐私 | 无 `partner_answer`（当日未解锁）、无签名 URL、无 JWT |
| `daily_qa` 归属 | 条目带 `author_profile_id`（本轮新增，见 13.4） |

### 13.4 修复的导出缺陷：每日问答缺归属（PASS）

上一轮 `--apply` 的第一处失败是 `null value in column "author_profile_id" of relation "couple_daily_answers"`：导出的 `daily_qa` 条目只有答案文本，没有作答人，恢复无法归属。现在：

- `MemoryExportBuilder.build(..., dailyQaAuthorId)` 把作答人写进条目
- `MemoryExportFlow.run({spaceId, selfProfileId})` 透传
- 导出页传入 `AppScope.of(context).selfProfileId`
- 样例用例断言 `dailyQaEntry['author_profile_id'] == sampleAuthor`

### 13.5 覆盖升级与数据保留（重新构造的独立测试数据，PASS）

上一轮的 PASS 证据是在 `chown` 事故后重做得到的，本轮按要求用**全新构造**的测试数据复测：

- 起点：模拟器 `between_us_api35` 上已装 `0.6.1(6601)`
- 写入全新标记：`files/v062_probe/marker.txt`、`files/v062_probe/nested/deep.txt`（内容含 `freshrun-20261102T131819Z`）
- `adb install -r 0.6.2` → `Success`，`versionCode=6602`
- 结果：两个标记 sha256 **完全一致**（`31a0a52e…`、`f55ebdb0…`）；数据目录属主 `10209:10209` 前后不变；清空事件日志后重装，`installer_clear_app_data:` 命中 0 次
- 本轮**未做任何 chown**，事故路径（`chown 10234` → 安装器清数据）已记录在 12.2，属于操作失误而非产品缺陷

### 13.6 门禁

- `flutter analyze` → `No issues found!`
- `flutter test -j 1` → `805 passed, 1 skipped`
- 恢复专项：离线校验 25/25、隔离恢复 48/48

### 13.7 交付物

`dist/releases/0.6.2/`：`ShuoYueJi-v0.6.2+6602-arm64-release.apk`（40,911,524 B，sha256 `2e748a84…`）、`SHA256SUMS.txt`、`VERSION.json`、`TEST_SUMMARY.md`、`RELEASE_NOTES.md`。

### 13.8 本节结论

- 五类恢复（含关联、幂等、回滚、身份校验）：**PASS**
- 导出完整性与真实图片附件：**PASS**
- 覆盖升级与数据保留（独立新数据）：**PASS**
- 正式 arm64 包运行时：**NOT TESTED**（x86_64 模拟器无法运行 arm64 AOT）
- 真机（vivo / Redmi）：**BLOCKED**
- 生产 Supabase 联调：**BLOCKED**

总验收结论仍为 **RELEASE PARTIAL**。
