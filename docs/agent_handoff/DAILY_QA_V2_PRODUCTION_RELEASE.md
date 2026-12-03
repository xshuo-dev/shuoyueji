# 每日恋爱问答 V2.0 生产发布报告

- 报告文件：`docs/agent_handoff/DAILY_QA_V2_PRODUCTION_RELEASE.md`
- 执行窗口：2026-10-28 12:20 → 13:35（Asia/Shanghai）
- 生产项目：`jkkwbguoslsndjepcrlw`（between-us，org `qctgtcaufmmsakbdqjlf`）
- 执行角色：SRE / Flutter 发布 / Supabase 数据库安全
- **发布结论：`RELEASE PARTIAL`**

> 一句话：数据库侧（v032、v033 两笔迁移）已在生产受控上线并通过全部只读验证，签名 APK 已构建并完成签名与配置校验；但 Phase 5 的生产功能联调被本机网络出口阻断、Phase 7 双真机验收无设备可用，二者均未执行，因此本报告不得记为 `RELEASE READY`。

---

## 1. Phase 1 测试结果

### 1.1 历史页日期修复（Phase 1.1）

| 项目 | 内容 |
| --- | --- |
| 问题 | `lib/features/home/daily_qa_history_screen.dart` 首屏月份取自设备 `DateTime.now()`，设备时区与北京不一致时首屏可能落到错误月份 |
| 修复 | 月份改为 `_monthOverride ?? _serverToday ?? DateTime.now()`；新增 `_serverMonth` 夹取、`_loadedMonth/_monthLoading/_adoptServerToday/_maybeReloadMonth`；`WidgetsBindingObserver` + `_onResume()`（`resumeFreshnessWindow` = 60s）在回前台时用服务端日期重新对齐 |
| 回归测试 | `test/daily_qa_history_screen_test.dart` 6 个用例（3 原有 + 3 新增：首屏跟随服务端月份、向前翻月被服务端当月夹住、回前台跨日后重新对齐） |
| 结果 | `flutter test test/daily_qa_history_screen_test.dart` → 6/6 PASS |

### 1.2 隔离环境轻量压测（Phase 1.2，本地 Supabase 栈）

脚本：`F:\Between-Us-QA-V2-Work\harness\e2e\loadtest.mjs`（零依赖，并发上限 6，数据命名空间 `LOAD-QA-*`），最终运行 `LOAD-QA-l7k7fb`，46/46 检查通过，`RESULT=PASS`。

| 场景 | 请求数 | 成功 | 预期业务拒绝 | 错误 | P50 | P95 |
| --- | --- | --- | --- | --- | --- | --- |
| L1 并发每日选题（3 对情侣 × 8，并发 6） | 24 | 24 | 0 | 0 | 4.0 ms | 12.3 ms |
| L2 并发答案提交（10 并发） | 10 | 6 | 4（`answers_already_unlocked` 400） | 0 | 7.5 ms | 17.7 ms |
| L3 往期分页（90 天历史，游标翻页） | 5 | 5 | 0 | 0 | 5.4 ms | 7.6 ms |
| L4 评论列表读取（30 并发） | 30 | 30 | 0 | 0 | 3.7 ms | 7.4 ms |
| L5 Realtime 事件接收 | 3 事件 | 3 | 0 | 0 | 46.6 ms | 529.8 ms |
| 合计 | 72 | 68 | 4 | 0 | — | — |

- 成功率 94.4%（4 个拒绝全部是设计内的 `answers_already_unlocked`）。
- 完整性：L1 三对情侣各自只落 1 行题目；L2 房间内最终 2 行答案并解锁。
- 清理可信：脚本快照 `365|1|2|9|5`，清理后复原一致（`restored=true`）；独立 psql 复核残留 0 行；崩溃路径（`LOADTEST_FAULT_AFTER=L3`）同样验证可清理。
- 未覆盖：并发 > 6、多订阅者 fan-out、`get_daily_qa_day`/`list_daily_qa_month`、跨情侣负例、托管性能外推。

### 1.3 代码质量回归（Phase 1.3）

| 命令 | 结果 |
| --- | --- |
| `flutter analyze` | `No issues found! (12.5s)` |
| `flutter test -j 1` | `01:42 +665: All tests passed!`（665 项全绿，含 3 个新增历史页用例） |

---

## 2. 生产项目 ID

`jkkwbguoslsndjepcrlw` —— `supabase projects list` 与 `supabase/.temp/project-ref` 均为该值，与发布指令一致，**无项目漂移**。

---

## 3. v031 / v032 / v033 实际状态

| 迁移 | 本次执行前 | 本次执行后 |
| --- | --- | --- |
| `20261027120000_v031_daily_qa_p0_hardening.sql` | 已应用（`qa_today()` 存在，ledger latest = `20261027120000`） | 未改动（已应用） |
| `20261028120000_v032_daily_qa_comments.sql` | 未应用 | **已应用**（ledger 第 45 行） |
| `20261029000000_v033_daily_qa_v2.sql` | 未应用 | **已应用**（ledger 第 46 行） |

迁移前 `supabase migration list --linked`：44 笔已应用 + **恰好 2 笔 pending**（`20261028120000`、`20261029000000`），无 remote-only、无 mismatch、本地 46 个迁移文件 = 44 + 2。迁移后 ledger 46 行、latest = `20261029000000`，与本地文件数 46 完全一致。

---

## 4. v032 / v033 完整 SHA-256（实测重算）

| 文件 | 大小 | 行数 | SHA-256 |
| --- | --- | --- | --- |
| `supabase/migrations/20261027120000_v031_daily_qa_p0_hardening.sql` | 15,287 B | 460 | `1B9E41266DDC5F4B42F16116417680CF7540FC538FCD2ABDB6EBCD830AFBA1E4`（与既有批准值一致，未被并行窗口修改） |
| `supabase/migrations/20261028120000_v032_daily_qa_comments.sql` | 10,721 B | 330 | `d7129d5fc7a83d01e91738316f75352674a7d2bf1003129d0fc8eb6c7e4b1d9e`（mtime 2026-10-27 23:13） |
| `supabase/migrations/20261029000000_v033_daily_qa_v2.sql` | 72,925 B | 1,486 | `baf1e3a1665d3dcc5ac9054e641fb0b6122dbf5f8f972724a22538c1f66dfa8b` |

依赖顺序（静态核验 + 实测）：v033 不定义 `qa_today()` → **v031 是硬前置**；v032 的策略与触发器依赖 `daily_answers_unlocked` → **v031 先于 v032**；v033 无任何 `drop function`，仅 create-or-replace 与 v031 同签名的 6 个函数 → **v032↔v033 无签名冲突**；v033 只在 `qa_entry_comments_available()` 守护后动态 SQL 触碰 `entry_comments` → 无 v032 时也能安装（隔离库已证）。

---

## 5. 备份路径 / 大小 / 哈希

目录：`F:\Between-Us\release-delivery\production-backups\20261028-daily-qa-v2`（`.gitignore:81` 已忽略 `release-delivery/`，未提交 Git）

| 文件 | 大小 | 行数 | SHA-256 |
| --- | --- | --- | --- |
| `public_schema.sql` | 216,609 B | 5,855 | `cc01b9e85386b9af7d4e8d0ff9bf02624620d87537b2c64bb3a6eee34045f945` |
| `public_data.sql` | 59,314 B | 395 | `cba2616567d017cd5d8d5f7e7a8ab56b03a51e9ca1e9d9d484ed6da3062d4a7d` |

采集命令：`supabase db dump --linked --schema public -f public_schema.sql`（exit 0）、`supabase db dump --linked --data-only --schema public -f public_data.sql`（exit 0）。

**覆盖范围**：`public` schema 的对象定义（表、函数、策略、触发器、索引、外键、显式授权）与 `public` 表数据；包含历史问题（4）、答案（8）、评论（30）、成员关系（4）、题库（20）、空间（2）、资料（4）。

**不包含（重要）**：Auth 用户与 identities、Storage 对象、Edge Functions、项目配置与密钥、Realtime **publication 成员关系**（恢复实验实测 `publication_count=0`）、扩展级别的全局状态。**数据库备份 ≠ 完整 Supabase 项目备份**；回滚 publication 时需按 §附录 A 重建成员关系。

---

## 6. 恢复验证结果

容器 `qa-v2-test`（`public.ecr.aws/supabase/postgres:17.11.0.003`，healthy）内新建空库 `p3restore`，以 `supabase_admin` + `ON_ERROR_STOP=1` 顺序执行垫片 → schema → data：

- `shim_exit=0`、`schema_exit=0`、`data_exit=0`（脚本 `F:\Between-Us-QA-V2-Work\release\restore_verify.sql`，日志 `restore_verify.log`）
- 恢复后对象数与生产**逐项相同**：tables 25 / functions 73 / policies 48 / triggers 30 / indexes 66 / FK 54
- 行数与生产相同：题库 20 / 每日题目 4 / 答案 8 / 成员 4 / 空间 2 / 资料 4 / 评论 30
- 形状精确对应**迁移前**：`qa_today_exists=true`、`comments_has_question_date=false`、`bank_has_category=false`
- `publication_count=0` → 证明 dump 不含 publication 成员关系（已在 §5 记录边界）

结论：备份**可恢复**，回滚路径有效。

---

## 7. 实际执行的迁移

为避免 `db push` 批量应用全部 pending，采用"仓库外单迁移暂存目录 + `--dry-run` 预演 + 实跑"的受控方式（`F:\Between-Us-QA-V2-Work\release\staging\supabase\`，复制 `config.toml`/`templates/`/`.temp/` 与迁移文件；CLI 以 `postgres` 身份执行，天然具备事务与迁移历史登记）。

| 顺序 | 迁移 | 预演（dry-run） | 实跑结果 |
| --- | --- | --- | --- |
| 1 | `20261028120000_v032_daily_qa_comments.sql` | `Would push these migrations: • 20261028120000_v032_daily_qa_comments.sql`（仅 1 笔） | exit 0，`Applying migration 20261028120000_v032_daily_qa_comments.sql...`（`push_v032.log`） |
| 2 | `20261029000000_v033_daily_qa_v2.sql` | `Would push these migrations: • 20261029000000_v033_daily_qa_v2.sql`（仅 1 笔） | exit 0，`Applying migration 20261029000000_v033_daily_qa_v2.sql...`（`push_v033.log`） |

**除这两笔外未执行任何其他迁移**；未触发任何批量 pending 应用；未执行破坏性操作。

---

## 8. 数据完整性检查

数据指纹（`md5` of `string_agg`，脚本 `F:\Between-Us-QA-V2-Work\release\data_fingerprint.sql`）：

| 指纹 | 迁移前 | v032 后 | v033 后 | 结论 |
| --- | --- | --- | --- | --- |
| answers（8） | `ccf29e44f82aabb720afd4f3aad1e5dc` | 同 | 同 | 未变 |
| comments（30） | `9cc13037308f475add3a16660af242ff` | 同 | 同 | 未变 |
| memberships（4） | `f7468bf8d06c2414ab3d3e4fe9fd0f38` | 同 | 同 | 未变 |
| questions（4） | `4c0b4ce166c1d19b5649856ce0a545db` | 同 | 同 | 未变 |
| bank（20 → 365） | `448edac6c5f62cbc3b8f4be7a0cd4120` | 同 | `f9cfcd00ea7d3c908ed3e7c9b63f6b8d`（预期新增 345 行） | 见下 |

**原 20 题逐字节不变**：对 v033 后的表按 `sort_index <= 20` 子集重算指纹 = `448edac6c5f62cbc3b8f4be7a0cd4120`，**等于迁移前全表指纹**；`original_prompt_1` =「今天有哪个瞬间，让你突然想起了我？」、`original_prompt_20` =「用三个词形容今天的心情，再告诉我原因。」逐字一致；20 条均有 `category`，全表 `null category` = 0。

题库：total 365 / active 365 / distinct prompt 365 / distinct sort_index 365 / 7 个分类 / sort_index 1..365 / 20 条 ≤20 段完整保留。

行数：`couple_daily_answers` 8、`couple_daily_questions` 4、`entry_comments` 30、`couple_memberships` 4、`couple_spaces` 2、`profiles` 4 —— 两笔迁移前后均无变化。

对象计数：tables 25 → **26**（+`couple_qa_events`）、functions 73 → **79**（+6）、policies 48 → **49**（+1）、triggers 30（不变）。

---

## 9. RLS 与 RPC 权限检查（生产实测）

`authenticated` 可执行（应用面 RPC，8 个）：`get_daily_question`、`submit_daily_answer`、`list_daily_qa_history`、`list_daily_qa_history_page`、`get_daily_qa_day`、`list_daily_qa_month`、`get_today_together`、`daily_answers_unlocked`（策略内部依赖）。

`authenticated` **不可执行**（内部函数）：`qa_today`、`pick_daily_question`、`qa_candidate_question`、`emit_couple_qa_event`、`qa_entry_comments_available`、`delete_closed_space`；`service_role` 对 `pick_daily_question` 为 true。

策略清单（生产实测）：`couple_daily_answers_read_unlocked`(SELECT)、`couple_qa_events_read_active_members`(SELECT)、`entry_comments_insert_own`(INSERT)、`entry_comments_read_active_members`(SELECT)、`entry_comments_soft_delete_author_or_owner`(UPDATE)。`couple_qa_events` 表 `relrowsecurity=true`，`authenticated` 仅 SELECT（无 INSERT/UPDATE/DELETE），`anon` 不可见。

迁移前已确认的越权漏洞（v031 修复面）保持关闭：`delete_closed_space`、`pick_daily_question` 的 `authenticated` 授权在生产中均为 false（迁移前实测为 true）。

---

## 10. 生产 Realtime 验证

| 检查项 | 结果 | 说明 |
| --- | --- | --- |
| publication 成员（配置层） | **PASS** | 18 张表中 `couple_qa_events` 在、`couple_daily_answers` **已移出**、`couple_daily_questions` 仍在 |
| `couple_qa_events` RLS/ACL | **PASS** | 见 §9 |
| 托管 Realtime WebSocket 运行时（订阅 + 事件到达） | **NOT TESTED** | 本机出口对 `*.supabase.co` 的 TLS 握手被 RST（详见 §11），无法建立 wss 连接；本地栈同版本行为已验证（含 91 ms 送达、非成员 0 事件） |
| 生产 RLS / 可见性谓词（只读，真实数据） | **PASS** | 25/25 检查通过，零写入（详见 §11.3） |
| 本地栈 Realtime 运行时等价验证 | **PASS（参考）** | 本地真实栈 E2E 77/77 已覆盖 `couple_qa_events` 载荷、非成员收不到、`couple_daily_answers` 不再广播、断线重连 |
| 生产探针（修正后）本地真实栈端到端 | **PASS（参考）** | `prod_probe.mjs` 在本地真实 PostgREST/GoTrue/Realtime 上 **22/22 检查通过**，评论事件送达 91 ms、非成员订阅 0 事件（详见 §11） |

---

## 11. 测试账号联调结果

**未执行 —— 被本机网络出口阻断（非生产侧故障）；探针已在本地真实栈上验证可跑通 22/22。**

- 网络阻断（2026-10-28 13:35 与 14:0x 两次复测结论一致）：
  - DNS 正常（`104.18.38.10` / `172.64.149.246`），**TCP 443 可连**；
  - TLS 握手即被 RST：`curl: (35) Recv failure: Connection was reset`（`/rest/v1/` 与 `/auth/v1/health` 同样）；
  - `--tlsv1.2`、`--http1.1 -k`、`--resolve` 换边缘 IP、`netsh winhttp` 无代理 —— 全部相同失败；
  - 对照：`https://api.supabase.com`（CLI Management API）**可达**（http=401），`https://supabase.co` 同样被 RST；
  - `aws-0-ap-northeast-1.pooler.supabase.com:5432` TCP 可连。
- 因此：**托管 PostgREST / GoTrue / Realtime 在本机不可达**，Phase 5 的 12 步中「A/B 登录」「托管 Realtime WebSocket」「非成员订阅」无法执行。
- **副作用为零**：探针在创建第一个用户前即失败；**未创建任何测试账号、未对生产写入任何数据、未创建测试空间**（无需清理）。

### 11.1 探针修正（本轮新增，降低 Phase 5 重跑风险）

在执行前对探针做了可行性审计，发现并修掉两个会让"生产结果不可信"的缺陷：

1. **建空间/绑定流程不真实**：原探针用 `service_role` 直插 `couple_spaces` / `couple_memberships` / `profiles`。实测生产策略：`couple_spaces` 只有 SELECT + UPDATE、**没有 INSERT 策略**；`couple_memberships` 只有 SELECT；`profiles` 只有 SELECT/UPDATE self。直插只是绕过 RLS 的旁路，测不到真实用户路径。
   → 已改为真实产品链路：`create_couple_space()` → `create_couple_invite()` → `accept_couple_invite()`（受邀请码），再断言 `is_active_member()`。
2. **Realtime 事件匹配载荷形状错误**：原判据 `payload.table` 在 Realtime v2 下恒为 `undefined`，会让"评论实时到达"永远判失败（伪缺陷）。
   → 已按真实形状改为 `payload?.data?.table ?? payload?.table`。

### 11.2 本地真实栈端到端验证（22/22 PASS）

用同一套 v031→v032→v033 迁移的本地 Supabase 栈（真实 Kong/PostgREST/GoTrue/Realtime）跑修正后的探针：

| 检查 | 结果 |
| --- | --- |
| 三个专用账号创建 + 邮箱密码登录 | PASS（JWT 882 字节） |
| A 建空间 / 发邀请 / B 凭邀请码加入（真实链路） | PASS |
| 空间恰两名活跃成员，C 在空间外 | PASS（A=true B=true C=false） |
| 两人同日同题、日期 = 服务端上海日期 | PASS（`2026-10-28` = `server_today`） |
| A 首答后 unlocked=false、count=1 | PASS |
| B 答前读不到 A 答案（RPC 隐藏 + 直查 0 行） | PASS |
| B 作答后解锁、A 可见 B 答案（RPC 与 RLS 双通） | PASS（count=2，直查 2 行） |
| 非成员读空间/表全 403、答案与评论 0 行 | PASS |
| A 评论 → B 回复 → A 软删除（`[deleted]`、回复保留、B 仍见 2 行） | PASS |
| 单日详情（unlocked + 评论数）与月视图（today 标记） | PASS |
| 历史分页 envelope 只含往期 | PASS（`items=0`，当日未完成） |
| B 订阅 Realtime 收到 A 的实时评论 | PASS（**91 ms**） |
| 非成员订阅收不到任何行（RLS 生效） | PASS（0 事件） |

`RESULT=PASS`（22/22）。随后用命名空间清理脚本把本地栈**精确复原到基线**：`profiles 11→5`、`spaces 4→2`、`questions 3→1`、`answers 6→2`、`comments 17→9`、`qa_events 8→0`、`auth_users 11→5`，`leftover_spaces=0`、`leftover_users=0`、`bank_total=365`。

> 结论：探针本身已不再是风险源；Phase 5 唯一未完成的原因就是本机无法连到托管域名。在可访问 `*.supabase.co` 的网络里执行 `node prod_probe.mjs` 即可产出 `prod_probe_result.json`。

### 11.3 生产只读 RLS / 隐私面验证（25/25 PASS，零写入）

因为 HTTP 通道不可达，改用 CLI Management API 在生产上做**只读**验证：每条语句都包在 `begin; set local role authenticated; set local request.jwt.claims='{"sub":"<真实 profile>","role":"authenticated"}'; ...; rollback;` 里，仅取出计数与布尔值，**不返回任何答案/评论文本，不写入任何数据**（脚本 `rls_verify.py`，结果 `rls_verify_result.json`）。

生产真实数据：空间 `e1ac9a2c-…`（两名活跃成员 `30c52677…` owner / `98873341…` partner）、4 个问答日（`2026-10-24`–`2026-10-27`）、8 条答案、30 条评论；另一空间 `f8ffe639-…` 为非成员对照组；另用一个随机 UUID 作为“不存在的用户”。

| 旁观者 | 检查 | 结果 |
| --- | --- | --- |
| owner | 在已解锁日看到 2 条答案（含partner 1 条） | PASS |
| owner | 仅看到本空间评论（30 = 期望值） | PASS |
| owner | 读不到另一个情侣空间（0 行） | PASS |
| owner | RPC 返回 `unlocked=true` + 伴侣答案（36 字符）+ `server_today=2026-10-28`，且不外泄未来日期 | PASS |
| partner | 同上四项（伴侣答案 8 字符） | PASS |
| 其他空间 owner（非成员） | 答案 0 行、`daily_answers_unlocked`=false、评论 0 行、`get_daily_question` 被拒 | PASS |
| 不存在的用户 UUID | 同上四项均被拒 | PASS |
| 全部旁观者 | `couple_qa_events` 可见 0 行 | PASS |
| 全库 | `target_type='daily_question'` 的通知不含答案文本（0 行） | PASS |

非成员调用 RPC 的准确拒绝信息：`ERROR: 42501: not an active couple member`（`PL/pgSQL function public.get_daily_question(uuid,date) line 17 at RAISE`）。

> 这一步把 Phase 5 的“隐私与越权”子项从 NOT TESTED 提升为**在生产真实数据上的只读 PASS**。仍未覆盖的只剩两类：①HTTP/GoTrue/PostgREST/WebSocket 走完整链路（本机网络被阻断）；②**写入路径**（提交答案、发表评论、软删除）——受“不得修改真实用户数据”约束，本窗口不做，必须在专用测试账号可用时执行。额外发现：
> - 用不带 JWT 的管理上下文调用 `daily_answers_unlocked` / `is_active_couple_member` 会因 `auth.uid()` 为 NULL 而返回 `false`，**这是设计意图（要求调用者本人是活跃成员），不是缺陷**；生产数据里 4 个问答日实为已解锁，已用真实 JWT claims 复测确认 `unlocked=true`。
> - 生产 `couple_qa_events` 当前为 0 行（v033 上线后尚无新答题），与“仅新写入才发事件”一致。

---

## 12. APK 版本与签名信息

| 项目 | 值 |
| --- | --- |
| 构建命令 | `flutter build apk --release --target-platform android-arm64 --dart-define=SUPABASE_URL=https://jkkwbguoslsndjepcrlw.supabase.co --dart-define=SUPABASE_ANON_KEY=sb_publishable_gPAxUNL-…（掩码）` |
| 构建结果 | `√ Built build\app\outputs\flutter-apk\app-release.apk (38.8MB)`，Gradle `assembleRelease` 145.0s |
| versionName / versionCode | `0.3.7` / `4017`（来自 `pubspec.yaml:19`，未改动） |
| applicationId | `com.peakvision.between_us`（未改动） |
| 应用名 | 烁悦纪（`android:label` 实测） |
| Flutter | 3.47.3 stable（framework `e8113bf456`，engine `0e228ec8c8d2`） |
| 签名方案 | **APK Signature Scheme v2 = true**；v1/v3/v3.1/v3.2/v4 = false（与既有交付包一致） |
| 签名证书 DN | `CN=PeakVision Between Us, OU=App, O=PeakVision, L=Wuhan, ST=Hubei, C=CN` |
| 证书 SHA-256 | `61277bce57e38eb049dc525d5ea2b62247099279070ec27ceacb949c0f315b75` |
| 证书与旧版兼容 | **PASS** —— 与 `release-delivery/ShuoYueJi-Phase-D1-Release-Candidate.apk` 的证书 DN 与 SHA-256 **完全相同**，可覆盖安装升级 |
| 内嵌后端配置 | 生产 URL 命中 7 次；`10.0.2.2:54321`（本地栈）命中 **0** 次；本地 JWT secret 命中 0 次；`service_role` 命中 0 次 |
| 网络安全 | `usesCleartextTraffic=false`（release 强制 https） |
| 原生库 | `libapp.so`/`libflutter.so` 仅 arm64-v8a（插件附带 v7a/x86_64 小型桩库） |
| 旧交付包 | 未覆盖：`release-delivery/` 三个 APK 与 `dist/` 历史包 mtime 均未变（2026-10-26 及更早） |

---

## 13. APK 路径与 SHA-256

- 交付副本：`F:\Between-Us-QA-V2-Work\release\artifacts\ShuoYueJi-v0.3.7+4017-qa-v2-arm64-release-20261028.apk`
- 大小：40,714,216 B（38.8 MiB）
- **SHA-256：`4c2222d3a394ecb97636c0c9f29e3ff032572f65d0decfb02fe50afcda4ff756`**
- 构建原始产物（未改动）：`build/app/outputs/flutter-apk/app-release.apk`（同尺寸，同一构建）
- 说明：为避免覆盖旧版交付包，本产物写入仓库外新目录，未复制到 `dist/` 或 `release-delivery/`。

---

## 14. vivo 真机结果

**PARTIAL —— 未执行**。原因：无设备连接（`adb devices -l` 输出仅有表头）。

- `adb` 实测：`C:\Users\<username>\AppData\Local\Android\Sdk\platform-tools\adb.exe` 存在且可执行（`Android Debug Bridge version 1.0.41`，`Version 37.0.1-15733141`，adbd 守护进程已启动，端口 5037）。
- 未安装任何 APK、未卸载、未清除应用数据。
- 待执行（设备连接并授权后）：覆盖安装 → 登录与情侣绑定 → 首页 → 每日问答 → 双人解锁 → 评论与回复 → Realtime → 断网重连 → 后台恢复 → 历史分页 → 月历浏览 → 图片与随记回归 → 北京跨日。
- 已就绪验收入口（本轮新增）：`F:\Between-Us-QA-V2-Work\release\device_acceptance.ps1 -Serial <序列号>` —— 强制序列号必须在 `adb devices` 在线列表内（否则 `ABORT ... exit=2`，已实测），仅用 `adb install -r`（保留数据），**无 uninstall / pm clear 分支**；自动采集机型/API/安装前后 versionName+versionCode/logcat 崩溃行/截图写入 `release\device-evidence\<serial>-<stamp>\`，并打印 12 项人工清单。

## 15. Redmi 真机结果

**PARTIAL —— 未执行**。原因同上（同一次 `adb devices -l` 中无任何设备，`adb get-state` 返回 `error: no devices/emulators found`）。待执行项与 vivo 完全一致，同样使用 `device_acceptance.ps1 -Serial <Redmi 序列号>`。

> 设备兼容性已确认：APK `minSdkVersion=24`（Android 7.0）、`targetSdkVersion=36`，`native-code: arm64-v8a armeabi-v7a x86_64` —— 主流 vivo / Redmi 机型均可安装。

---

## 16. 未完成项与风险

1. **生产功能联调未执行（最高风险）**：Phase 5 的 12 步流程因本机无法访问 `*.supabase.co` 完全未跑。数据库层（函数、策略、权限、publication、数据完整性）已只读验证通过，**并且已用真实 JWT claims 在生产真实数据上完成只读 RLS/隐私验证 25/25（§11.3）**；探针也已在本地真实栈验证 22/22（§11.1/§11.2）。因此残余风险已从“逻辑可能错”收敛为两项确知未测：①HTTP/GoTrue/PostgREST/WebSocket 完整链路；②写入路径（提交答案、发表评论、软删除）。**建议在可访问该域名的网络环境重跑 `prod_probe.mjs` 并留存 `prod_probe_result.json`**。
2. **生产 Realtime 运行时未验证**：仅验证了配置层（publication/ACL/RLS）与本地栈等价行为；托管 Realtime 版本差异（本地 v2.143.4）未测。
3. **双真机未验收**：vivo / Redmi 均为 PARTIAL，覆盖安装、升级后登录态、通知、图片加载、跨日等真机特有行为未实测。
4. **旧客户端 Realtime 退化**：`couple_daily_answers` 已移出 publication，仍在 0.3.6 及更早版本的客户端将不再收到"对方已作答"的实时事件（下拉刷新 / 回前台仍可获取）。建议发布说明中提示升级。
5. **备份边界**：备份不含 Auth 用户、Storage、Edge Functions、项目配置与 publication 成员关系；回滚需按附录 A 重建 publication。
6. **单 ABI 产物**：`--target-platform android-arm64` 未包含 app 的 32 位与 x86_64 运行库（与既有发布口径一致），32 位真机不可用。
7. **压测覆盖有限**：并发上限 6、单订阅者、无跨情侣负例，不能外推为托管环境容量结论。
8. **历史页首屏回退**：`server_today` 缺失时会回落到设备时钟（v033 起服务端恒定返回 `server_today`，该路径只在极端旧服务端下触发）。
9. **本地开发栈已被同步到 v033**（题库 20→365，其余行数不变），供后续本地联调使用；生产侧无任何额外操作。
10. **权限最小化的副作用**：`qa_today`/`pick_daily_question` 等内部函数对 `authenticated` 关闭，若有外部脚本曾直调 `pick_daily_question` 将报权限错误（属预期收紧）。
11. **探针与真实流程的差异已修正**：原探针用 `service_role` 直插空间/成员，绕过了 RLS，得到的"通过"不代表真实用户路径；现改为 `create_couple_space` → `create_couple_invite` → `accept_couple_invite` 真实链路，并修正了 Realtime v2 载荷判据（`payload.data.table`）。后续任何生产探针都应沿用该链路。

---

## 17. 发布结论

**`RELEASE PARTIAL`**

- ✅ 生产迁移受控完成：仅 v032、v033 两笔，逐笔预演后执行，ledger 44→46 与本地 46 个文件一致。
- ✅ 生产只读验证全绿：题库 365、原 20 题逐字节不变、历史数据零漂移、ACL 收紧到位、publication 收窄、评论面完好。
- ✅ 备份完成并**在隔离库成功恢复**（对象与行数逐项一致）。
- ✅ 签名 APK 已构建：v2 签名有效、证书与旧版一致、生产 URL 内嵌且无本地/密钥泄漏。
- ⛔ Phase 5 生产功能联调：**未执行完**（本机网络出口阻断 `*.supabase.co`）。已完成部分：生产只读 RLS/隐私验证 **25/25 PASS**（§11.3，零写入）；本地真实栈探针 **22/22 PASS**（§11.2）。未完成：HTTP/Realtime 链路与写入路径。
- ⛔ Phase 7 双真机验收：**未执行**（无设备连接，`adb` 已就绪）。

进入 `RELEASE READY` 的剩余门禁：①在可达网络下重跑 Phase 5 并留存 `prod_probe_result.json`；②连接 vivo 与 Redmi 完成覆盖安装与真机清单，将 §14/§15 升级为 PASS。

---

## 附录 A：回滚指引（不自动执行，需人工批准）

1. 以 `psql`/`supabase db query` 执行 `drop table if exists public.couple_qa_events;`（如只剩该对象）
2. 从备份 `public_schema.sql` 抽取并恢复被 v033 覆盖的 6 个函数与 v031 的 `qa_today()`；删除 v033 新增的 `qa_candidate_question`、`qa_entry_comments_available`、`list_daily_qa_history_page`、`get_daily_qa_day`、`list_daily_qa_month`
3. 恢复 `couple_question_bank` 的列与数据到 20 行（`delete from public.couple_question_bank where sort_index > 20;` 后 drop `category`/`difficulty`）
4. 重建 publication：`alter publication supabase_realtime add table public.couple_daily_answers;` 并 `drop table` 移除 `couple_qa_events`
5. 删除 ledger 两行：`delete from supabase_migrations.schema_migrations where version in ('20261028120000','20261029000000');`
6. 恢复 `entry_comments` 的 v032 变更（`question_date` 列、约束、索引、策略、触发器、`create_notification_for` 10 参数版）
7. 变更后按 §8 指纹复核（answers/comments/memberships/questions 应回到迁移前值）

## 附录 B：证据清单

| 类别 | 路径 |
| --- | --- |
| Phase 1.2 压测脚本与日志 | `F:\Between-Us-QA-V2-Work\harness\e2e\loadtest.mjs`（含运行摘要输出） |
| Phase 2 预检 | `F:\Between-Us-QA-V2-Work\release\pre_prod_state.sql`、`pre_prod_objects.sql` 及其 JSON 输出 |
| Phase 3 备份与恢复验证 | `F:\Between-Us\release-delivery\production-backups\20261028-daily-qa-v2\`、`F:\Between-Us-QA-V2-Work\release\restore_verify.sql`、`restore_verify.log` |
| Phase 3 数据指纹 | `F:\Between-Us-QA-V2-Work\release\data_fingerprint.sql` |
| Phase 4 部署日志 | `F:\Between-Us-QA-V2-Work\release\push_v032.log`、`push_v033.log` |
| Phase 4 只读验证 | `post_v032.sql/.json`、`post_v033.sql/.json` |
| Phase 5 探针 | `F:\Between-Us-QA-V2-Work\release\prod_probe.mjs`（已修正为真实建空间/邀请链路）、`prod_probe.log` |
| Phase 5 探针本地验证 | `F:\Between-Us-QA-V2-Work\release\run_probe_local.py`（22/22 PASS 运行）、`local_cleanup.sql`（本地栈复原至基线） |
| Phase 5 生产只读 RLS 验证 | `F:\Between-Us-QA-V2-Work\release\rls_verify.py`、`rls_graph.sql`、`rls_outsider_rpc.sql`、`rls_verify_result.json`（25/25 PASS，零写入） |
| Phase 7 真机验收入口 | `F:\Between-Us-QA-V2-Work\release\device_acceptance.ps1`（强制在线序列号、仅 `install -r`、证据写入 `release\device-evidence\`） |
| Phase 6 APK | `F:\Between-Us-QA-V2-Work\release\artifacts\ShuoYueJi-v0.3.7+4017-qa-v2-arm64-release-20261028.apk` |
