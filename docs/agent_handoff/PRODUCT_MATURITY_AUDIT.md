# 烁悦纪 0.4.0 产品成熟度审计

- 审计日期：2026-11-02
- 目标版本：`0.4.0+6040`（候选包已构建，见 `RELEASE_040_READINESS.md`）
- 审计基线：`0.3.9+4019`（HEAD 之后的工作区树，未提交 Git）
- 审计方式：全仓静态审计 + 本地真实 Supabase 栈端到端实测 + 生产只读验证（不写入、不迁移）
- 结论分级：**P0 阻断 / P1 严重 / P2 一般 / P3 轻微**；状态为 已修复 / 未修复-已记录

---

## 1. 规模与结构

| 项目 | 数值 | 来源 |
| --- | --- | --- |
| `lib/` Dart 文件 | 111 | `ls lib/**/*.dart` |
| 功能模块（`lib/features/*`） | 11 | anniversaries / auth / calendar / home / longterm / memories / notifications / profile / settings / timeline / wishlist |
| 页面（`*screen*.dart`） | 24 | 见 §2 清单 |
| 共享组件（`lib/shared/widgets`） | 14 | app_page / cached_storage_image / storage_image_spec / journal_* / page_visual_language / … |
| 测试文件 | 62 | `test/**/*.dart` |
| Golden 基准图 | 12 | `test/goldens/*.png` |
| 自动化测试通过数 | 722 | `flutter test -j 1` → `01:41 +722: All tests passed!` |
| 静态分析 | 0 issue | `flutter analyze` → `No issues found! (61.7s)` |

### 1.1 页面清单（24）

- **Auth**：`email_otp_sign_in_screen`、`email_register_screen`、`first_profile_setup_screen`
- **Home**：`home_screen`、`daily_qa_detail_screen`、`daily_qa_history_screen`
- **Timeline（计划笔记）**：`timeline_screen`（+ `write_note_dialog`、`plans_notes_repository`）
- **Calendar**：`anniversaries_screen`
- **Memories**：`bucket_list_screen`、`memory_timeline_screen`、`time_letters_screen`
- **Longterm**：`annual_report_screen`、`festival_screen`、`memory_export_screen`
- **Notifications**：`notifications_screen`
- **Settings**：`settings_screen`、`settings_more_screen`、`profile_screen`、`account_security_screen`、`appearance_settings_screen`、`notification_settings_screen`、`privacy_settings_screen`
- **Profile / Wishlist**：`profile/profile_screen`、`wishlist_screen`

---

## 2. 模块成熟度矩阵

成熟度口径：**完整**（主流程 + 失败路径 + 测试）、**基本可用**（主流程可用，失败路径部分覆盖）、**受限**（依赖外部条件或存在已知缺口）。

| 模块 | 主流程 | 失败路径 | 自动化测试 | 双端实测 | 成熟度 |
| --- | --- | --- | --- | --- | --- |
| 认证（OTP 登录 / 注册 / 初始资料） | 可用 | 会话过期文案、重试 | 有 | 未覆盖 | 基本可用 |
| 情侣空间（创建 / 邀请 / 接受 / 关闭） | 可用 | RLS 拒绝有明确异常 | 有 | 34 项 harness 覆盖建/关/越权 | 完整 |
| 首页聚合（Today Together / 封面 / 随记摘要） | 可用 | 逐块降级不阻塞 | 有 | 部分 | 基本可用 |
| 每日问答（题目 / 答题 / 解锁 / 历史 / 月历） | 可用 | 日期窗口、锁定、降级 | 有（含 17 项图片/缓存） | 本地栈 E2E + 生产只读 RLS | 完整 |
| 问答评论与回复 | 可用 | 未解锁锁定、软删除、42501 | 有（3 项） | 本地栈 91 ms 实时 | 基本可用 |
| 计划（创建 / 编辑 / 状态 / 归档） | 可用 | 幂等重试、RLS 拒绝检测 | 有（含 4 项幂等） | 34 项 harness | 完整 |
| 随记（创建 / 编辑 / 图片 / 归档） | 可用 | 幂等、上传队列 | 有 | 部分 | 基本可用 |
| 纪念日 / 日历 | 可用 | 幂等重试、会话过期提示 | 有 | 未覆盖 | 基本可用 |
| 通知 | 可用 | 本地通知降级 | 有 | 未覆盖 | 基本可用 |
| 回忆仓库 / 时间信 / 年报告 / 导出 | 可用 | 分页/空态 | 有 | 未覆盖 | 基本可用 |
| 设置（外观 / 隐私 / 安全 / 数据） | 可用 | 输入校验、滚动容器 | 有 | 未覆盖 | 基本可用 |

---

## 3. 问题登记册

| ID | 等级 | 模块 | 问题 | 证据 | 状态 |
| --- | --- | --- | --- | --- | --- |
| ISSUE-01 | P0（升级路径） | 发布工程 | `0.3.9` 的 `versionCode=4019` **小于** 已发出的 `0.3.8`（`6018`，split-per-abi arm64 偏移 +2000），导致无法覆盖升级 | `aapt2 dump badging dist/Between-Us-0.3.8-烁悦纪-local-first-arm64-signed-20261102.apk` → `versionCode='6018'` | **已修复**：0.4.0 采用 `0.4.0+6040`，`versionCode=6040` > 6018 |
| ISSUE-02 | P1 | 计划笔记 | `createPlan` 原本不携带客户端 id，弱网重试/超时可能写入两条相同计划 | `lib/features/timeline/plans_notes_repository.dart` 原 insert 无 `id` | **已修复**：客户端 id + `23505` 视为成功（`isDuplicateKeyError`） |
| ISSUE-03 | P1 | 日历 | `_submitEvent` 无客户端 id，重试可能重复建事件 | `lib/features/anniversaries/anniversaries_screen.dart` | **已修复**：`_pendingEventId` + `23505` → 视为成功并强制刷新 |
| ISSUE-04 | P1 | 问答评论 | 评论创建无客户端 id，重试可能重复插入 | `lib/features/home/daily_qa_comments_repository.dart` | **已修复**：`_retryIds` 重试键 + `23505` 视为成功 |
| ISSUE-05 | P1 | 计划/随记 | **无离线写入队列**：断网期间的计划/随记写入直接失败，需用户手动重试 | 全仓仅 `lib/data/cover_upload_queue.dart`（封面上传）有队列 | **未修复（已记录）**：不造成静默数据丢失，但弱网体验受限 |
| ISSUE-06 | P2 | 同步语义 | 双端并发编辑同一行为 last-write-wins，无冲突提示/合并 | `dual_sync.mjs` 并发 PATCH → 双 `204`，行落到后写者 | 未修复（设计取舍，已记录） |
| ISSUE-07 | P2 | UI | 12 处输入型 `AlertDialog` 缺滚动容器，超大字体/矮屏可能溢出 | `bucket_list_screen`(2)、`account_security_screen`(3)、`settings_screen`(6)、`entry_comments_section`(1) 的 `SingleChildScrollView` 计数为 0 | **已修复**：注入 `scrollable: true`，`flutter analyze` 干净 |
| ISSUE-08 | P2 | 隐私 | `LocalSnapshotCache` 落盘为 SharedPreferences 明文（设备静态数据） | `lib/data/local_snapshot_cache.dart` | 未修复（已记录，建议后续接平台密钥库） |
| ISSUE-09 | P2 | 隐私 | 签名 URL TTL 24 小时，缓存字节在登出前可离线读取 | `kSignedMediaUrlTtlSeconds = 86400` | 未修复（设计取舍；登出会 `purgeAll`） |
| ISSUE-10 | P2 | 健壮性 | `lib/` 共 212 处 `catch`，其中部分仅 `debugPrint` 后静默降级 | `grep -c "catch" lib/**/*.dart` | 部分审计（写入路径已逐个确认不假成功） |
| ISSUE-11 | P3 | 无障碍 | 25 个 `IconButton` 中 13 个缺少 tooltip/semantics 标签；全仓 `Semantics(` 仅 16 处 | 脚本扫描输出见 `UI_UX_040_REPORT.md` §3 | 未修复（已记录） |
| ISSUE-12 | P3 | 代码整洁 | `dart format` 造成的 `entry_comments_section.dart` 128 行格式变更（语义不变） | `git diff -w` → 66+/6- | 未修复（仅格式） |

---

## 4. 对抗式发现（被产品断言否认的可能问题）

| 断言 | 对抗式验证 | 结果 |
| --- | --- | --- |
| 「未解锁时对方答案只能靠前端隐藏」 | 用真实 JWT 直查 `couple_daily_answers` | **不成立**：RLS + `daily_answers_unlocked` 双活跃成员判定，直查 0 行（本地栈 + 生产只读各验证一次） |
| 「用 service_role 直插空间/成员来测」 | 检查生产策略 | 无 INSERT 策略，service_role 直插是绕过 RLS 的旁路；改为真实链路 `create_couple_space → create_couple_invite → accept_couple_invite` |
| 「重复提交会产生两条答案」 | 并发 10 次提交 | 唯一约束 + upsert → 2 行（双方各一），4 次 `answers_already_unlocked` 业务拒绝，0 errored |
| 「Realtime 载荷会泄露未解锁答案」 | 订阅 `couple_daily_answers` | v033 已把答案表移出 publication，客户端改订阅 `couple_qa_events`，实测收不到答案载荷 |
| 「通知会带出答案正文」 | 生产 `notifications` 全表扫描 | `target_type='daily_question'` 的通知 `body` 不含答案文本（0 命中） |
| 「退出成员仍能读历史答案」 | 设为 `left` 后重读 | 双方均 403；改回 active 恢复 |
| 「删空间会留孤儿数据」 | 关闭空间后复查 | 数据不删（可恢复），读取 403，写入 42501 |

---

## 5. 成熟度评分

| 维度 | 评分 | 依据 |
| --- | --- | --- |
| 功能完整度 | 8.5/10 | 11 模块主流程可用；无离线写入队列（ISSUE-05） |
| 数据可靠性 | 8.5/10 | 三条写入链路已幂等；`_patch` 检测 RLS 静默拒绝；无离线队列 |
| 双端同步 | 8/10 | 34 项实测通过，事件延迟 61–276 ms；并发为 LWW |
| 性能 | 8/10 | 提交链路 3→1 次 RPC；设备帧率/启动**未实测** |
| 隐私与安全 | 8/10 | RLS 全绿、存储策略齐全、日志无敏感内容；快照明文落盘 |
| UI/UX 一致性 | 8/10 | 24 页统一视觉语言，12 处对话框已补滚动；13 个图标按钮缺标签 |
| 可测试性 | 8.5/10 | 722 项自动化 + 62 文件 + 12 golden |
| 发布工程 | 7.5/10 | versionCode 倒挂已修正；真机与生产写入路径未验证 |

**总体**：`0.4.0` 达到「候选发布（RC）」成熟度，但按 `RELEASE_040_READINESS.md` 的 11 条门禁，真机与生产写入路径缺失，**结论 RELEASE PARTIAL**。

---

## 6. 证据文件

- `F:\Between-Us-QA-V2-Work\release\dual_sync.mjs`（双端同步 harness，34 checks）
- `F:\Between-Us-QA-V2-Work\release\prod_probe.mjs`（生产联调探针，含真实建空间链路）
- `F:\Between-Us-QA-V2-Work\release\rls_verify.py` + `rls_verify_result.json`（生产只读 25/25）
- `test/plans_notes_idempotency_test.dart`、`test/storage_image_spec_test.dart`
- `docs/agent_handoff/DAILY_QA_V2_PRODUCTION_RELEASE.md`（V2 生产发布记录）
