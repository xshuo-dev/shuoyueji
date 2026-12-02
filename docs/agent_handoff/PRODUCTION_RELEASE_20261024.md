# 生产发布执行记录（2026-10-24）

状态：**生产迁移已执行；云端结构/数据/Storage 校验通过；正式 APK 已构建并交付。真机体验由用户自行完成。**

授权依据：用户 2026-10-24 明确授权执行审批包内已审计的生产迁移、跳过真机测试、自行安装 APK；授权边界为不重置/不任意修改生产数据。

## 1. 项目与执行环境

- 项目：`jkkwbguoslsndjepcrlw`（东京 `Northeast Asia (Tokyo)`）
- 客户端地址：`https://jkkwbguoslsndjepcrlw.supabase.co`
- CLI：Supabase CLI v2.121.0，已登录且仓库已 link 到正确项目；未在聊天/文档/日志中输出 Access Token、DB 密码或 Service Role Key。
- 执行前 HEAD：`4974d44`（工作区仅历史未跟踪资料）；APK 校验：`c8b96883…71e2`。

## 2. 迁移差异核验（执行前）

`supabase migration list --linked` 实时结果：生产已应用 33 个版本（latest `20261023120100`），待执行 **7 个**：

| # | 迁移 |
|---|---|
| 1 | `20261023190000_couple_home_cover.sql` |
| 2 | `20261024120000_couple_cover_album.sql` |
| 3 | `20261024150000_v017_light_interactions.sql` |
| 4 | `20261024160000_v020_shared_memories.sql` |
| 5 | `20261024170000_v020_timeline_detail.sql` |
| 6 | `20261024180000_v030_longterm.sql` |
| 7 | `20261024233000_fix_annual_report_inclusive_days.sql` |

与审批包一致。破坏性 SQL 扫描：仅 `drop policy/trigger if exists`（均作用于新建对象/策略）与 RPC 函数体内的业务删除（如清空本人当日心情、封面同步）；无 `DROP TABLE/SCHEMA/COLUMN`、无 `TRUNCATE`、无历史表重写。

## 3. 备份与恢复验证

目录：`F:\between-us-backups\20261024_prod_release\`（仓库外、未提交 Git）

| 文件 | 大小 | SHA-256 |
|---|---:|---|
| `schema_20261024_233154.sql`（全量 schema） | 100,756 B | `a83fa7e1bd174775bfef6525963d269b0d086035dc227fc8ade531e592ab5b92` |
| `data_20261024_233154.sql`（全量 data） | 52,762 B | `97aead553a748f2c737c1ffe51fd3de0e11492bc28cf7d08ffc349c61b283cec` |
| `schema_public_20261024_233602.sql`（public 局部） | 89,164 B | `b1a7c292e14057afc3627567f3d9e667ae8a05fa233270d459e5cfeb1fc46229` |
| `data_public_20261024_233602.sql`（public 局部） | 15,381 B | `18a8a6df4d069e1fac0f6a8108df3b540bb9281d4c4d279f748d947077899473` |

- 备份时间：2026-10-24 23:31–23:36（本地）；备份方式：`supabase db dump --linked`。
- **恢复验证 PASS**：在本地隔离数据库 `restore_verify_20261024`（template0）导入 schema + data 成功，关键行数：profiles=4、couple_spaces=2、memberships=4、plans=10、notes=11、anniversaries=4、calendar_events=11；验证后删除临时库。
- 说明：auth/storage 等托管 schema 不在 `public` 局部恢复验证范围；全量 schema/data dump 已同时保留；恢复验证时为补齐托管 auth 表使用了临时 stub（仅本地隔离库，不影响生产）。

### Storage 备份

- Bucket `note-images`（private）：**10 个对象，2,035,050 B，0 失败**；manifest：`F:\between-us-backups\20261024_prod_release\storage\manifest.json`（含每个对象 SHA-256）。
- 迁移前生产不存在 `couple-covers` bucket；迁移后创建为空（0 对象）。
- 历史随记图片与本地备份哈希一一对应，无删除。

## 4. 迁移执行结果

命令：`supabase db push --linked --yes`（仅推送上述 7 个缺失迁移）

- 耗时：38.4 秒；结果：7/7 成功，无错误。
- 执行后 `migration list --linked`：**40/40 版本均匹配，0 未应用**（latest `20261024233000`）。
- 生产全量数据 dump 时间为迁移前，事后新增：`schema_post_migration.sql`（192,956 B，SHA-256 `0152d218…1fe5`）与 `data_public_post_20261024.sql`（19,634 B，SHA-256 `e6f9d25f…4f2`）。

## 5. 云端验收（迁移后）

| 项 | 结果 | 证据 |
|---|---|---|
| 新增表 | **PASS** | 9 张新表全部存在：couple_covers / couple_cover_photos / couple_misses / couple_moods / couple_daily_questions / couple_daily_answers / couple_question_bank / couple_time_letters / couple_bucket_items |
| RLS | **PASS（结构）** | 9 张新表全部 `ENABLE ROW LEVEL SECURITY`，每表 ≥1 条策略，策略均限定 active couple membership / 本人或已解锁；`DROP POLICY IF EXISTS` 仅作用于新对象 |
| RPC / 函数 | **PASS（结构）** | 24 个预期函数全部存在（封面、互动、问答、时光信箱、100 件事、年度报告、节日、回忆导出等）；authenticated 实际调用 **NOT TESTED** |
| 迁移台账 | **PASS** | 40/40，无空行 |
| 历史数据 | **PASS** | pre/post public COPY 行数完全一致：profiles 4、spaces 2、memberships 4、plans 10、notes 11、anniversaries 4、calendar_events 11、cycle_records 1、invites 2；无重写/无丢失 |
| 新数据 | **PASS** | `couple_question_bank` 种子 20 条；其余新表 0 行（符合尚无生产写入的预期） |
| Storage | **PASS** | `note-images` private、10 对象完整；`couple-covers` private、0 对象；匿名访问私有对象 400、service 200；历史媒体未删除 |
| Realtime | **PASS（结构）** | `supabase_realtime` publication 已包含新增表（couple_covers/cover_photos/misses/moods/daily_answers/daily_questions/bucket_items 等）；真实双端同步 **NOT TESTED** |
| Auth | **PASS（可用性）** | `/auth/v1/health` 200（GoTrue v2.197.0）；实际邮箱 OTP 登录/注册 **NOT TESTED**（未使用用户真实账号自动化操作） |
| Edge Functions | **PASS（现状）** | 生产仅 `delete-account` ACTIVE（v1）；本次迁移不依赖新函数，未覆盖/未部署无关函数 |
| RLS 行为越权测试 | **NOT TESTED** | 未使用真实生产账号做角色越权测试；未用 service role 结果冒充普通用户 PASS |

## 6. 正式 APK

| 项 | 值 |
|---|---|
| 路径 | `F:\Between-Us\dist\Shuoyueji-Production-Android-arm64.apk` |
| 大小 | 40,255,427 B |
| SHA-256 | `397b225de510db7679b9e43cebf979ceb6518ad7c0b1ef58424ed843057b68e9` |
| versionName / versionCode | **0.3.0 / 4010**（> 已安装 0.1.6+4007；涵盖 v0.1.7–v0.3.0 功能） |
| applicationId | `com.peakvision.between_us` |
| 应用名 | 烁悦纪 |
| 签名证书 SHA-256 | `61277bce57e38eb049dc525d5ea2b62247099279070ec27ceacb949c0f315b75`（与历史正式包一致，可覆盖升级） |
| 签名验证 | APK Signature Scheme v2 通过；apksigner verify 通过 |
| 云端配置 | 嵌入东京 URL；字符串扫描：无 `10.0.2.2`、无 `127.0.0.1`、无 service_role/sb_secret |
| 发布 | **未上传、未上架、未公开分发**；由用户自行安装 |

构建：`flutter build apk --release --target-platform android-arm64`，通过 `--dart-define` 注入生产 URL 与 publishable/legacy anon key（未落盘仓库）。

## 7. 工程门禁

- `flutter analyze`：No issues
- `flutter test -j 1`：**615 PASS / 0 SKIP / 0 FAIL**
- Git：提交记录见仓库（版本号 0.3.0 与发布文档一并提交）；工作区仅历史未跟踪资料
- 未执行：真机安装/体验（用户自行）、应用商店、公开 APK 分发、生产数据删除/重置、非授权 schema 变更

## 8. 未测试 / 风险提示

1. **真机与真实账号体验 NOT TESTED**：用户将自行安装体验；登录/同步依赖 VPN 与生产 Auth/Storage，客户端网络体验未在真机验证。
2. **RLS 行为越权测试 NOT TESTED**：仅完成结构审计；未创建隔离生产测试账号。
3. **Realtime 双端同步 NOT TESTED**：publication 结构已就绪，实际订阅投递待真机双端验证。
4. 生产 Auth 邮箱模板/SMTP 限制仍是历史遗留（Phase9 记录）：注册验证码邮件可能受平台免费层限制，与本轮迁移无关。

---

## 9. 2026-10-25 追加：UI 透明度 + 计划/随记评论

用户反馈“页面不够美观、希望更透出背景”，并要求计划/随记支持双方评论。

### 实现

- 共享卡片透明度下调：`PageSurfaceCard`、计划/随记卡、我们页卡片、首页拍立得/天数卡/日期卡/快捷卡；文字仍用深色/浅色高对比色，背景透出但可读性保持。
- 新增 `entry_comments` 表（评论对象为 plan 或 note）：
  - RLS：active couple 成员可读；仅作者本人可写/软删；SELECT 过滤 tombstone。
  - 数据库触发器校验评论目标属于同一情侣空间且未删除。
  - Realtime publication 已加入，双端评论可实时刷新。
  - 评论 UI：卡片底部「评论」入口、底部面板列表/输入/发送，发送后计数与列表更新。
- 本地验证：模拟器发表评论成功写库并回显；透明卡片效果已截图留证（`docs/agent_handoff/v030_transparency_evidence/`）。

### 生产迁移

- 迁移前备份：`F:\between-us-backups\20261025_comments\schema_pre_comments.sql`（SHA-256 `0152d218…1fe5`）、`data_pre_comments.sql`（SHA-256 `e6ec0b89…1897`）。
- `supabase db push --linked --yes`：`20261025120000_v030_entry_comments.sql` 应用成功（8.8s）。
- 生产台账：**41/41**，latest `20261025120000`。
- 验证：`entry_comments` 表存在、RLS 开启、3 条策略、触发器与函数存在、Realtime publication 包含该表；既有 public 表行数迁移前后 **0 变化**；新表 0 行。

### 新 APK

- `dist\Shuoyueji-Production-Android-arm64-0.3.1.apk`，40,320,891 B，SHA-256 `ec05832d…01fb`，**0.3.1+4011**，签名与历史正式包一致。
- 构建注意：Flutter 3.47 的 release 构建会错误注册 `dev_dependency` 中的 `integration_test`，本次采用临时移除该 dev 依赖构建、随后恢复 `pubspec.yaml`；产物不含测试插件。
- 门禁：`flutter analyze` 干净；`flutter test -j 1` **617 PASS**。
- 未测试：真机安装/双账号生产评论与实时投递 → **NOT TESTED**（用户自行安装；本地单端流程已验证）。

## 10. 2026-10-25 二次反馈：更高透明度 + 更明显动效

- 共享卡片透明度再降低：`PageSurfaceCard` 0.72/0.66/0.56（light）、计划/随记卡与我们页 0.68、日历 pinned header/月卡 0.48/0.62、首页拍立得 0.72、天数卡 0.78/0.70；深色模式同步下调。
- 动态层增强（独立图层，不重绘静态背景）：玫瑰花瓣 20 片（更大更亮、更多穿越中心）、枫叶 11 片、月光光晕/波纹/倒影更明显、星河 36+14 颗星、流星约 6 次/分钟；sprites 增加 maple 第三色与花瓣高光。
- 本地实机验证：首页/计划/日历透明效果与花瓣、枫叶可见；`flutter analyze` 干净；`flutter test -j 1` **617 PASS**（ambient goldens 按有意视觉变更更新基线）。
- 新 APK：`dist\Shuoyueji-Production-Android-arm64-0.3.2.apk`，40,320,891 B，SHA-256 `b46aa86b…2a01`，**0.3.2+4012**，同一正式证书。
- 真机体验与性能复测：**NOT TESTED**（用户自行安装；模拟器动态负载未重新 Profile）。

## 11. 2026-10-25 深夜：主页伴侣新内容提醒

- 首页顶部新增提醒卡：伴侣新写的计划、随记、评论（自本设备上次点开提醒后）合并显示，含数量与最新一条预览；点击打开计划笔记并清除提醒。
- 已读时间按 `space_id` 保存在本机 SharedPreferences，不标记对方数据、不跨设备同步；首次加载从“现在”开始计时，避免弹历史内容。
- 应用回到前台或下拉刷新时重新检查；生产 `entry_comments` 表已存在，旧结构缺少评论表时自动降级只提醒计划/随记。
- 日历详情卡进一步降低不透明度；新增 `partner_activity_test` 单元测试（解析/排序/时间戳）。
- 本地模拟器实测：插入伴侣计划+随记后，首页出现“TA 新写了 2 条内容”，点击跳转并清除提醒。
- 新 APK：`dist\Shuoyueji-Production-Android-arm64-0.3.3.apk`，40,320,891 B，SHA-256 `b41ea420…282a`，**0.3.3+4013**。
- 门禁：`flutter analyze` 干净、`flutter test -j 1` **620 PASS**；真机 **NOT TESTED**。



