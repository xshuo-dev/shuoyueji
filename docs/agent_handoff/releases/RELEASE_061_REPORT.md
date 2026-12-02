# 烁悦纪 0.6.1 交付报告（针对 Phase 5 三项 FAIL 的定向修复）

- 报告日期：2026-11-02（Asia/Shanghai）
- 版本：`0.6.1+6601`（versionName `0.6.1` / versionCode **6601**）
- 仓库：`F:\Between-Us`（`git log -1` = `e7ca7da`，工作区大量未提交改动，**未提交 Git**）
- 前一轮结论来源：`docs/agent_handoff/releases/FINAL_060_ACCEPTANCE.md`（0.6.0 总验收：**RELEASE PARTIAL**，8 PASS / 3 FAIL / 2 BLOCKED / 1 NOT TESTED）
- 本轮纪律：未改生产数据库、未执行生产迁移、未删除任何用户数据、未覆盖历史 APK、未卸载应用、未清数据、未提交 Git；所有写操作只在本机隔离 Supabase 栈与本地临时目录。

## 1. 本轮目标（对应上一轮 3 项 FAIL）

| 上一轮 FAIL | 本轮处置 | 结果 |
| --- | --- | --- |
| 导出在 200 条处静默截断 | 通用分页器 `ExportPager`（每页 200、按 id 排序游标、id 去重、无进展/异常即停并记录） | **PASS** |
| 导出未覆盖评论/纪念日/每日问答，无恢复实现 | 五类数据源 + 附件真实下载 + 格式 v2 + `tools/restore_verify.mjs`（离线校验 + 隔离库事务恢复与回滚） | **PASS** |
| 0.3.8(6018) → 0.3.9(4019) 升级链被系统拒绝 | **不可回溯修复**（历史 APK 已发布）；0.6.1 = 6601 高于全部历史版本，任意历史版本可直升 0.6.1 | **保留为已知历史缺陷** |

## 2. 代码改动清单

| 文件 | 改动 |
| --- | --- |
| `lib/data/export_pager.dart`（新增） | `ExportPage` / `ExportPageFetcher` / `ExportPagingStop{end,maxPages,noProgress,failure}` / `PagedFetch` / `ExportPager.fetchAll(pageSize:200, maxPages:200)` |
| `lib/data/export_data_source.dart`（新增） | `MemoryExportDataSource` 抽象 + `SupabaseMemoryExportDataSource`：notes/plans/comments/anniversaries 分页（`range(offset, offset+limit)`、末页裁剪 `take(limit)`）、每日问答走 `list_daily_qa_history_page` 游标分页、附件走 `MediaCache.bytes` |
| `lib/data/data_export.dart`（重写） | 导出格式 v2：`kExportFormatVersion='2.0'`、`sha256Hex`、`ExportEntry.extra`、`ExportAttachments`、`ExportCompleteness`、manifest 增加 `app_version/checksum_algorithm/attachments/completeness/restore/privacy` |
| `lib/features/settings/export_flow.dart`（重写） | 从仓库层改为数据源层；逐类捕获失败并写 `problems`；`isComplete` 同时要求 `complete` 且无问题 |
| `lib/features/settings/data_export_screen.dart` | 结果卡展示 5 类条数、附件数、sha256、问题列表；不完整时明确提示「导出不完整」 |
| `lib/features/settings/sync_health.dart` / `sync_health_screen.dart` | 同步健康中心（待同步/失败/图片上传/最近同步时间/手动重试），不暴露 token 或密钥 |
| `pubspec.yaml` | `0.6.1+6601`；新增直接依赖 `crypto: ^3.0.7`（sha256） |
| `test/data_export_test.dart`（重写） | 15 项：五类计数、回复关系、locked 答案不导出、倒序、真字节+sha256、缺附件降级、250/500/1001 分页、pageSize=50、中途失败标记、重复 id 去重、缺空间不抛 |
| `tools/restore_verify.mjs`（新增） | `--verify` 离线全量校验；`--apply --allow-db qa_with032` 生成只在事务内执行的恢复 SQL，执行两次证明幂等，回滚后校验库未变更 |

## 3. 导出完整性与图片完整性

- **行数**：250 / 500 / 1001 条分别导出为 2 / 3 / 6 页且 `complete=true`；`pageSize: 50` + 250 条 = 5 页（无截断）。0.6.0 在同一数据量下只导出 200 条（`export_audit.mjs` 实测）。
- **类型覆盖**：随记、计划、评论（含 `parent_comment_id`）、纪念日、每日问答（含 `question_date`、`question_id`）五类都进入 `entries.json`，manifest `counts` 与 `countsByKind` 一致。
- **隐私边界**：`daily_qa` 条目只有在该日 `unlocked && partnerAnswer != null` 时才写 `partner_answer`，锁定日不写；导出内容不含 `https://` 签名链接、不含 `eyJhbGci` 开头的 JWT、不含 `service_role`。
- **图片**：按对象路径逐张下载并写入 `attachments/<sha256 前 16 位><扩展名>`，manifest `files` 登记相对路径、字节数、sha256；下载失败进入 `missing_attachments`、`complete=false`、`problems` 追加 `attachments:missing:<n>`。
- **校验和**：`entries.json` 的 sha256 与 manifest 记录一致（0.6.0 的 FNV-1a 因有符号溢出被替换）。

## 4. 隔离恢复验证结果（`tools/restore_verify.mjs`）

命令：

```
node tools/restore_verify.mjs --verify F:\Between-Us-QA-V2-Work\release\export-sample-v2\exports\20261102-123000
node tools/restore_verify.mjs --apply --container qa-v2-test --db qa_with032 --allow-db qa_with032 \
  --dir F:\Between-Us-QA-V2-Work\release\export-sample-v2\exports\20261102-123000
```

- **30/30 检查通过**，输出 `VERIFY=OK`。
- 覆盖：manifest 可解析、`format_version=2.0`、`checksum_algorithm=sha256`、`entries.json` 摘要与 manifest 一致、manifest 列出的每个文件存在且摘要/字节一致、每个被引用附件已写出、5 类计数与 payload 一致、无锁定对方答案、无外链、无 JWT、回复父节点存在、单一情侣空间、记录 id 唯一且均为 UUID、manifest 自身摘要正确。
- 恢复侧：在隔离库 `qa_with032` 中事务内恢复（`insert … on conflict (id) do nothing`），**连续执行两次**验证幂等；`restored counts equal bundle counts`（notes=2、plans=1）；`rollback` 后 `database unchanged after rollback`（无残留）。
- 安全护栏：`--allow-db` 默认白名单仅 `qa_nov032,qa_with032`，指向任何其他库直接 FAIL 退出，避免误操作生产。

## 5. 全量回归

| 检查 | 结果 |
| --- | --- |
| `flutter analyze` | **No issues found!**（5.1s） |
| `flutter test -j 1` | **805 passed, 1 skipped** |
| `flutter test test/data_export_test.dart` | **15 passed, 1 skipped**（skip 为需 `EXPORT_SAMPLE_DIR` 的样例导出） |
| `dual_sync.mjs`（本地真实栈，38 项） | **38/38 passed × 连续 4 次运行** |

`dual_sync.mjs` 本轮额外修复了验收时暴露的 Realtime 首事件竞态：原先固定 `sleep(400)` 预热，约 25% 概率首轮丢事件（32/34）；现改为「订阅后发真实写入探针，等到事件真正到达（最多 5 次重试）再计时」，并新增 3 条 `subscription is live before measuring` 断言，同时把评论归档断言从硬编码计数改为「归档前后一致且 ≥2」。

## 6. APK 信息

| 项 | 值 |
| --- | --- |
| 路径 | `dist/releases/0.6.1/ShuoYueJi-v0.6.1+6601-arm64-release.apk` |
| 大小 | 40,911,524 B |
| SHA-256 | `c60f9032abf4d27e6e304a5f2c07dc65103e9a9a7930b3cce2ce21b6d723f0e7` |
| versionName / versionCode | 0.6.1 / **6601** |
| applicationId | `com.peakvision.between_us` |
| minSdk / targetSdk | 24 / 36 |
| 签名 | V2（`apksigner verify` → Verified），证书 `CN=PeakVision Between Us…` / SHA-256 `61277bce57e38eb049dc525d5ea2b62247099279070ec27ceacb949c0f315b75`（与 0.3.7–0.6.0 同一证书，可覆盖升级） |
| ABI | `arm64-v8a`（`libapp.so`/`libflutter.so` 实体）；`armeabi-v7a`、`x86_64` 仅插件库 |
| 内容扫描 | 生产 URL 命中 7；`10.0.2.2:54321`、本地 JWT secret、`service_role`、`sb_secret_` 命中 0；manifest 无 `usesCleartextTraffic` |
| 同目录交付文件 | `SHA256SUMS.txt`、`VERSION.json`、`TEST_SUMMARY.md`、`RELEASE_NOTES.md` |
| 历史包 | `release-delivery/*.apk`（10-26）与 `dist/Between-Us-*.apk`（10-23/11-02 14:14）mtime 未变，未被覆盖 |

## 7. 覆盖升级路径

- 历史 versionCode：0.3.7=4017、0.3.8=6018、0.3.9=4019、0.4.0=6400、0.4.1=6401、0.5.0=6500、0.6.0=6600、**0.6.1=6601**。
- 0.6.1 的 6601 高于全部历史版本，因此 0.3.7 / 0.3.8 / 0.3.9 / 0.4.0 / 0.4.1 / 0.5.0 / 0.6.0 → 0.6.1 均为合法升级（同签名、同 applicationId）。
- 上一轮已完成 6 条链路到 0.6.0 的模拟器实测（`adb install -r` 全部 Success、`versionCode=6600`、`files/upgrade_probe.txt` 保留）。
- **本轮已在模拟器 `between_us_api35`（x86_64 / API 35）完成 0.6.0 → 0.6.1 覆盖升级实测**：`adb install -r` → `Success`、`versionCode=6601`、`versionName=0.6.1`；升级前写入的 `files/upgrade_probe.txt` 与 `shared_prefs/upgrade_probe.xml` 升级后内容与字节均保留，模拟器重启后仍在 → **PASS**。
- 官方 arm64 包在该模拟器上**无法运行**（`dlopen failed … EM_AARCH64 instead of EM_X86_64`，已取 logcat 证据），因此运行时用**同源码同版本 x86_64 测试包**（`build/x86_64-test/…-TESTONLY-release.apk`，SHA-256 `c7342191…72dd4`，不进 `dist/releases`）验证：启动成功、引擎装载、`[Perf] signin_screen_first_build=413ms`、登录页完整渲染；登录/导出运行时因模拟器无外网 **NOT TESTED**。
- 详见 `docs/agent_handoff/releases/FINAL_060_ACCEPTANCE.md` 第 12 节。

## 8. 未覆盖项与剩余风险

1. **真机验收 NOT TESTED**：vivo / Redmi 均未连接，未安装、未做双人实测。
2. **生产联调 BLOCKED**：本机到 `*.supabase.co` 的 TLS 仍被重置（`prod_http=000`），PostgREST/Realtime 无法在生产上验证；`api.supabase.com` 可达（401），故 CLI 迁移能力本身正常。
3. **设备侧 0.6.1 覆盖安装已在模拟器 PASS**（见第 7 节）；真机仍未验证。
4. **App 内导入恢复未实现**：恢复能力目前是脚本级（`tools/restore_verify.mjs`，隔离库验证），UI 侧导入属后续版本。
5. **导出为未加密普通文件**：仅落在应用沙盒可见目录，但设备被物理访问时可读；用户可控加密（口令派生密钥）未实现（当前 `crypto` 仅用于 sha256）。
6. **评论/纪念日/每日问答的导出受 RLS 约束**：只能导出调用方能读到的行，这是设计意图，但意味着「导出全部历史」在生产上以当前账号权限为边界。
7. **分页停因可能被误读为完整**：`maxPages=200`（4 万行）与 `noProgress` 停止都会写进 `problems` 并把 `complete` 置 false，UI 会显示「导出不完整」，但仍需用户留意。
8. **历史 versionCode 倒挂不可修复**：0.3.8 → 0.3.9 的降级拒绝是既成事实；若已装 0.3.8，正确路径是直接升 0.6.1。

## 9. 结论

**RELEASE PARTIAL**

三项 FAIL 中：

- 导出 200 条截断 → **已修复并验证（PASS）**
- 导出覆盖不足 + 无恢复 → **已修复并验证（PASS，恢复为脚本级）**
- 0.3.8 → 0.3.9 历史倒挂 → **不可回溯修复（记录为已知历史缺陷）**
- 剩余 BLOCKED/NOT TESTED 项未变：真机验收、生产 HTTP 联调、设备侧 0.6.1 覆盖安装。

按既定规则（只有全部强制门禁通过才能宣布 RELEASE READY），0.6.1 维持 **RELEASE PARTIAL**。


## 10. v0.6.2 复查：恢复闭环完成

上一轮记录的缺口「`--apply` 只回填 notes/plans，comment/anniversary/daily_qa 未生成恢复 SQL」已在本轮关闭：

- **五类恢复映射补齐**：anniversary → plan → note → daily_qa（先题目后答案）→ comment（先根后回复），单事务、可回滚、可重复执行；`--apply` 实测 **48/48 PASS**（此前 41 项里 7 项失败）。
- **每日问答归属缺陷修复**：`daily_qa` 条目现在携带 `author_profile_id`，此前恢复会撞 `couple_daily_answers.author_profile_id` NOT NULL。
- **目标库身份校验**：白名单 + 库名一致性 + `qa_test` 架构 + 题库已种子 + 空间存在且有 2 名活跃成员 + 非生产库名，任一不符即拒绝执行。
- **真实图片夹具**：`test/fixtures/export_images/{couple-sunset.jpg,couple-ornament.png}`（可解码 JPEG/PNG），样例导出 `export-sample-v5` 验证 sha256 与恢复后路径一致。
- **覆盖升级复测**：用全新构造的标记数据在模拟器上 `0.6.1(6601) → 0.6.2(6602)` 覆盖安装，标记 sha256 一致、属主不变、无 `installer_clear_app_data:` 事件。

因为改动了 App（导出 payload + 设置页调用链），版本按规则递增为 **0.6.2+6602**：`dist/releases/0.6.2/ShuoYueJi-v0.6.2+6602-arm64-release.apk`（40,911,524 B，sha256 `2e748a84142a171fa0d20efd2ac93c79e8c520c28ce780637f056ff7ae6378db`，证书 `61277bce…15b75` 不变）。

门禁：`flutter analyze` 干净、`flutter test -j 1` 805 passed / 1 skipped、离线 25/25、隔离恢复 48/48。

**结论仍为 RELEASE PARTIAL**：真机运行时与生产 Supabase 联调仍分别处于 NOT TESTED / BLOCKED。
