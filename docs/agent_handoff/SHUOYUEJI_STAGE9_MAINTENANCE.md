# 阶段 9 · 独立维护项执行报告（2026-10-24）

范围：计划卡片「⋯」菜单、邮箱验证码与密码找回、邮件模板/Edge Functions、keystore 备份、异常文件审计、3 个 SKIP 测试、异常目录检查。
状态口径：`PASS / FAIL / BLOCKED / NOT TESTED / VISUAL PENDING`。所有结论均有代码、测试或命令证据；生产侧未做任何写入。

## 1. 计划卡片「⋯」操作菜单（PASS）

**审计结论**：菜单本身已有完整的安全语义——只有计划创建者（`plan.createdBy == selfProfileId`）才看到 ⋯；条目为「标记完成/恢复为想做、编辑、删除」；删除先进入二次确认，取消不写入，写入被 RLS/版本拒绝时有明确失败反馈。此前 Qoder 报告中的"D 端看不到 ⋯"属于**有意的权限设计**（不越权操作对方记录），不是缺陷。

本轮实际修复与补强：

| 项 | 内容 |
|---|---|
| 文案 | 菜单项、更多操作语义标签、删除确认标题/说明/按钮从行内中英二选一迁移到 `AppStrings`，补齐 **5 语言**（zh-CN/zh-TW/en/ja/ko）；ja/ko 用户不再看到英文 |
| 语义 | ⋯ 按钮的 `Semantics.label` 改为本地化「更多操作」，读屏不再依赖行内硬编码 |
| 回归测试 | 新增「1.3× 文字缩放下 ⋯ 仍可点（≥48dp）且菜单项完整」与「下滑关闭菜单不触发任何写入」两条 widget 测试；保留创建者可见/非创建者不可见、确认/取消、拒绝反馈等既有测试 |
| 结果 | `flutter test test/plans_notes_write_test.dart test/oc_timeline_screen_test.dart` **21 PASS**；全量 **562 PASS / 0 SKIP / 0 FAIL**；analyze 干净 |

## 2. 邮箱验证码与密码找回（本地 PASS，生产 BLOCKED）

| 项 | 结论 |
|---|---|
| 客户端能力 | `AppController.sendEmailOtp` / `verifyEmailOtp` / `updatePassword` / `verifyRecoveryEmailChange` 均在；找回邮箱绑定/验证流程有 8 条以上 widget 测试覆盖（未绑定、待验证、已验证、邮箱冲突、验证失败、当前邮箱拒绝等） |
| 本地邮件模板 | `supabase/templates/magic_link.html` 存在，`config.toml` 中 `otp_length = 6` 与 magic_link 模板路径一致 |
| 本地 Edge Functions | 代码与单测存在：`supabase/functions/delete-account/`、`supabase/functions/send-recovery-email-otp/`（各含 `index.ts` + `index_test.ts`） |
| 本地函数运行状态 | `POST http://127.0.0.1:54321/functions/v1/send-recovery-email-otp` 返回 **503**（当前 Docker 栈未启动 functions runtime）→ 本地端到端邮件发送 **NOT TESTED** |
| 生产邮件模板/函数 | 无 `SUPABASE_ACCESS_TOKEN`，无法读取东京项目模板与函数部署状态；历史文档记录生产函数为空 → **BLOCKED** |

未修改任何邮件模板或函数；未发送真实邮件；未触碰 QQ SMTP 授权码等凭据。

## 3. Release keystore 备份（验证 PASS，备份动作 NOT TESTED）

- `F:\between-us-keystore\between-us-release.jks` 存在，`keytool` 证书 SHA-256：
  `61:27:7B:CE:57:E3:8E:B0:49:DC:52:5D:5E:A2:B6:22:47:09:92:79:07:0E:C2:7C:EA:CB:94:9C:0F:31:5B:75`
- 与既有 release APK 的 `apksigner` 证书 SHA-256 `61277bce…5b75` 完全一致 → 签名兼容。
- 备份必须由用户控制：建议离线导出 `.jks` 与 `key.properties` 到本机加密容器（如 7-Zip AES-256），至少两份异地副本，并用 `apksigner verify --print-certs` 在副本上做一次恢复校验。
- **Agent 未导出、未上传、未在聊天/日志/ Git 中输出任何 keystore 或口令**；备份执行与恢复验证标记 **NOT TESTED（用户操作）**。

## 4. 异常文件 `whale-pet-official-balance.patch`（只读审计 PASS，未应用）

| 项 | 值 |
|---|---|
| 大小 / mtime | 4,128 B / 2026-10-24 13:25:35 |
| SHA-256 | `61271f84e0fe86dfcbdb02e491ac17ae935bf814d3eb2631e7517a020b29456` |
| 跟踪状态 | 未跟踪；不在任何 commit 中 |
| 内容 | `diff --git a/lib/index.js b/lib/index.js`，修改 JS 文件（与 Flutter 工程无关） |
| 结论 | 与本项目无关；按指令**不应用、不删除**，仅记录 |

## 5. 3 个 SKIP 测试（已修复，不再跳过）

| 测试 | 原状态 | 根因 | 处理 |
|---|---|---|---|
| 日文 profile setup 文案 | skip | `debugSetAuthState` 未设置 `hasPassword`，默认 `false` 使应用进入「注册补全」分支而不是「完善资料」页 | 测试补 `hasPassword: true`，并删除一处重复断言 |
| 韩文 profile setup 文案 | skip | 同上 | 同上 |
| zh-TW 与 zh-CN 区分 | skip | 同上 | 同上 |

结果：3 条测试全部转 PASS，**全量套件现在 0 SKIP**（562 PASS / 0 SKIP / 0 FAIL）。这不是"绿化测试"：根因是测试夹具状态不完整，产品代码的优先级分支本身正确。

## 6. 异常文件与重复工程目录（PASS，保留未跟踪）

| 路径 | 内容 | 处理 |
|---|---|---|
| `ShuoYueJi_A1_Codex_Kit/` | A1 设计规范、CODEX prompt、改版前后截图（home/calendar/plans 等） | 设计参考资产，未跟踪；不建议提交进代码仓库，保留原状 |
| `docs/design_kit/` | 设计参考基线截图与 README | 同上，保留原状 |
| `assets/icons/app_icon_couple_v2.png` | 更早的候选图标（锁定版为 `app_icon_final_locked.png`） | 未跟踪，未使用；保留原状，不删除 |

未发现重复 Flutter 工程目录或可执行文件混入。

## 7. 遗留与下一步

- 生产邮件模板/Edge Functions 的实际部署状态：**BLOCKED**（需 `SUPABASE_ACCESS_TOKEN` 或控制台只读截图）。
- 本地 Edge Functions 端到端发送：需启动 functions runtime（`supabase functions serve`）并配置测试 SMTP，属于本地开发动作，可在后续轮次执行。
- keystore 加密备份：等待用户执行并回传校验指纹。
- 生产迁移、正式 APK、真机安装：维持 **BLOCKED**，等待显式授权。
- V016-E3 视觉：维持 **VISUAL PENDING**。
