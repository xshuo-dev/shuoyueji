# 烁悦纪正式 APK 交付报告（2026-10-26）

## 1. 功能完成情况

- 计划/随记卡片内嵌评论区：计数、最近 3 条根评论折叠、展开/收起、空状态、内嵌输入（默认收起为「写评论」）。
- 评论/回复：点「回复」显示目标，保存根评论 ID + 回复目标用户 ID，扁平展示「A 回复 B」。
- 删除：作者或笔记/计划创建者可删除；有权限才显示；确认弹窗；防重复；失败显示真实错误摘要。
- 父评论删除：数据库级联软删除回复，正文 redact `[deleted]`，客户端隐藏。
- Supabase RLS：读取限 active couple 成员；作者或条目所有者才能软删除；禁止改作者/正文/父级/归属；跨笔记父级拒绝；非成员读写拒绝。
- Realtime：复用 `entry_comments` 订阅，插入/软删后列表和计数刷新。

**代码状态：LOCAL DEVELOPMENT PASS。** 生产数据库尚未执行线程迁移，因此生产环境下回复与“创建者删除对方评论”尚不可用。

## 2. 自动化测试结果

- `flutter analyze`：No issues
- `flutter test -j 1`：**625 PASS / 0 SKIP / 0 FAIL**
- 新增测试：
  - `test/entry_comment_test.dart`：父评论/回复目标解析
  - `test/entry_comments_section_test.dart`：空态、最近 3 条折叠/展开、回复模式、删除入口权限
- 本地数据库 SQL 模拟（事务内回滚）：
  - 根评论/回复写入成功
  - 跨笔记父级 → `invalid_parent_comment` 拒绝
  - 条目创建者删除对方评论 → UPDATE 1；回复级联 deleted + 正文 `[deleted]`
  - 评论作者删除自己的评论 → UPDATE 1
  - 非所有者删除对方评论 → UPDATE 0
  - 修改评论正文 → `entry_comment_immutable` 拒绝
  - 非成员读取 0 行；非成员写入 RLS 拒绝

## 3. 设备验收结果

- **debug 构建 + 模拟器 5554**：计划/随记卡片内嵌评论、回复模式、回复写库（parent/reply 正确）已验证；截图见 `docs/agent_handoff/comment_upgrade_evidence/`。
- **release 构建 + 干净 x86_64 AVD**：
  - 生产 arm64 APK 在该 AVD 启动失败：`libflutter.so` 为 `EM_AARCH64`，模拟器为 x86_64（预期的架构不匹配，不是业务崩溃）。
  - 使用同一代码/同一生产配置/同一正式签名构建的 **x86_64 release** 安装成功（1.9s），启动成功（TotalTime 1160ms），显示正式登录页；截图 `release_launch_x64.png`。
  - **arm64 正式 APK 未在真实手机安装/验证 → NOT TESTED。**
- 未发现应用异常弹窗/业务崩溃；arm64 APK 的 ABI 不匹配只在 x86_64 模拟器出现。

## 4. Supabase 数据库状态

- 项目：`jkkwbguoslsndjepcrlw`（东京）。
- 生产迁移台账：**41/41**，最新 `20261025120000`。
- 新迁移 `20261026100000_v030_comment_threads.sql`：**未推送生产**，本地已应用并验证。
- `entry_comments` 既有数据未删除/未改写；迁移会新增 parent/reply 两列与索引，既有评论保持根评论。
- 生产评论表当前无真实评论数据；迁移不会触碰历史业务数据。
- 迁移 SQL、影响、备份、回滚、检查清单：`docs/agent_handoff/COMMENT_THREADS_MIGRATION_APPROVAL_20261026.md`。

## 5. Release APK

| 项 | 值 |
|---|---|
| 路径 | `F:\Between-Us\release-delivery\ShuoYueJi-Release-20261026.apk` |
| 大小 | 40,289,579 B |
| SHA-256 | `7b869ef55c8294db26060675e5e9780610ba9a9410ed1d4d54003789c69db5cc` |
| versionName / versionCode | 0.3.4 / 4014 |
| applicationId | `com.peakvision.between_us` |
| 签名证书 SHA-256 | `61277bce57e38eb049dc525d5ea2b62247099279070ec27ceacb949c0f315b75`（与历史正式包一致） |
| 签名验证 | apksigner verify 通过；v2 签名 |
| 云端配置 | 含东京 URL；无 `10.0.2.2`/`127.0.0.1`；无 service_role/sb_secret |
| 架构 | arm64-v8a（真机） |

配套：`SHA256.txt`、`version-signature.txt`、`build.log`、`TEST-REPORT.txt`、`INSTALL-VERIFICATION.txt`。

## 6. Git

- Commit：`fd9fab2 feat(comments): threaded inline comments with reply and delete rules`
- 工作区只保留历史未跟踪资料；`release-delivery/` 已加入 `.gitignore`，APK 不作为 Git 对象。

## 7. QQ 发送状态

**未发送。** 本机检测到 QQ 进程，但没有可验证的「我的设备 / 我的 Android 手机」文件传输会话；桌面截图显示 QQ 主窗口内容不可读/不可确认接收设备。按用户要求不猜测接收方、不发给其他联系人。APK 已保留在交付目录。

## 8. 是否可以直接安装使用

**部分可用，尚不能宣布完整正式交付：**

- 可以安装并启动、登录、使用原有功能与基础评论。
- 回复、笔记创建者删除对方评论在**生产迁移执行前不可用**（数据库缺少 parent/reply 字段与 owner 删除策略）。
- 要达成完整功能交付，必须先获授权执行 `20261026100000_v030_comment_threads.sql`；执行后无需重装 APK。

## 9. 最终状态

| 项 | 状态 |
|---|---|
| 评论 UI / 回复 / 删除前端 | PASS（本地） |
| 自动化测试 | PASS（625） |
| 本地数据库权限验证 | PASS |
| Release 构建/签名/静态配置 | PASS |
| 模拟器 release 安装/启动 | PASS（x86_64 等价构建；arm64 架构不同不可装） |
| 真机安装/体验 | NOT TESTED |
| 生产数据库线程迁移 | **BLOCKED（等待授权）** |
| QQ 发送 | 未发送（无可验证设备会话） |
| 完整正式交付 | **BLOCKED** |

## 10. 未完成事项与风险

1. 生产迁移未执行：回复/创建者删除功能在生产不可用；不得声称线上已完成。
2. 真机 arm64 APK 未安装验证；QQ 未发送。
3. 生产双账号 Realtime 投递未验证（NOT TESTED）。
4. 迁移审批后建议先备份再推送，并做隔离账号 smoke；详见迁移审批包。
