# 烁悦纪 · Phase 9 第三阶段：剩余项目的变更清单（待授权）

生成时间：2026-10-23（云端三条迁移已应用并实测通过，见 `QODER_PHASE9_STAGE1_SQL_REVIEW_20261023.md` 第三阶段章节）

下面每一项都是**云端写入 / 认证配置修改 / 真机安装 / 签名密钥生成**，按总控指令要求，先给清单、后动手。你勾掉某一项，我只会停那一项，不影响其他项。

---

## A. 邮件验证码：注册路径目前在云端 100% 不可用

### 取证结论

| 事实 | 证据 |
|---|---|
| App 走的是 `/auth/v1/otp` + `verifyOTP(type: email)`，即 **magic_link** 模板，不是 signUp 的 confirmation 模板 | `lib/app/app_controller.dart:294`（`signUpWithEmail` → `signInWithOtp(shouldCreateUser: true)`）、`:472`（`verifyOTP(type: OtpType.email)`） |
| 客户端**硬性要求 6 位**：长度不等于 6 直接报 `invalid_token_length`，连请求都不发 | `lib/app/app_controller.dart:459` |
| 云端 `auth.email.otp_length = 8`，本地栈 = 6 | `supabase config diff --project-ref jkkwbguoslsndjepcrlw` 输出 |
| 云端 magic_link 模板主题仍是默认的 `"Your sign-in link"`，正文是 `{{ .ConfirmationURL }}` 链接形式，**不含数字码** | 同上 diff；仓库自制的 6 位码模板 `supabase/templates/magic_link.html:34` 用的是 `{{ .Token }}` |
| 两个云端账号能登录，只是因为它们已设密码，走的是密码登录分段 | 2026-10-21 实测：改邮箱后两账号密码登录均 200 |

**根因是两条，不是一条**：就算把模板换成含 `{{ .Token }}` 的版本，云端发出的仍是 **8 位**码，客户端照样拒收。所以必须同时改 `otp_length`。

### 打算推的（只有这两条）

```
auth.email.otp_length                        8  →  6
auth.email.template.magic_link.subject       "Your sign-in link"  →  "Your Between Us sign-in code"
auth.email.template.magic_link.content       默认链接模板  →  supabase/templates/magic_link.html（含 {{ .Token }}）
```

### 明确**不**推的（`config diff` 里其余 9 条差异，逐条按 `n` 跳过）

| 会被拒的差异 | 为什么不能推 |
|---|---|
| `auth.site_url` → `http://127.0.0.1:3000` | 会把云端 OAuth/邮件跳转指回你的 Windows 本机，等于搞坏登录回调 |
| `auth.additional_redirect_urls` → `["https://127.0.0.1:3000"]` | 同上，且会清空云端现有白名单 |
| `auth.email.enable_confirmations` `true` → `false` | 关掉邮箱确认=任何人用任意邮箱即可注册，属于放宽认证，**不在本次范围** |
| `auth.email.max_frequency` `1m0s` → `1s` | 把发信频率限制从 1 分钟放到 1 秒，会被刷 |
| `auth.enable_anonymous_sign_ins` `false` → `true` | 允许匿名账号，凭空扩大攻击面 |
| `auth.mfa.totp.enroll_enabled` / `verify_enabled` `true` → `false` | 关掉云端 MFA，反向操作 |
| `db.pooler.default_pool_size` / `max_client_conn` | 与本次目标无关 |
| `auth.password_requirements`（local-only 空串） | 可能清空云端密码策略 |

### 执行方式

`supabase config push --project-ref jkkwbguoslsndjepcrlw` **不用 `--yes`**：CLI 会逐条资源打印 diff 并要求 y/n，我按上表只对 magic_link 相关条目答 `y`，其余答 `n`。推送前我先把当前云端 auth 配置导出留档（`config pull` 到一个临时副本，不覆盖仓库里的 `supabase/config.toml`）。

### 验证方式（需要你配合一次）

推送后我用一个**全新邮箱**走 App 的注册路径发码，然后**只能请你确认收件箱**里是否收到 6 位数字码——服务端只存 token 哈希，读不回明文，我无法替你证明邮件真的送达。你回报收到后，我再跑 `verifyOTP` 的校验分支。

> 风险与回退：改 `otp_length`/模板不影响已注册用户与现有会话；如需回退，把这两条按 diff 里的 remote 原值（8 / "Your sign-in link"）反向 push 即可，无需迁移文件。

---

## B. 两个 Edge Function：云端目前是 0 个函数

### 取证结论

- `supabase functions list --project-ref jkkwbguoslsndjepcrlw` → **空表**。
- `POST /functions/v1/delete-account`、`/functions/v1/send-recovery-email-otp` 均 **404 `NOT_FOUND`**（带 apikey、无 Authorization）。
- 但 App 在调用它们：注销账号 `lib/app/app_controller.dart:1827`、绑定/更换找回邮箱 `:848`。**所以这两条用户可见路径在云端必然失败**，本地栈可用。
- 两个函数依赖的数据库 RPC 在云端**已存在且权限正确**：`prepare_account_deletion`、`create_recovery_email_challenge_for_service`，均 `SECURITY DEFINER`、owner `postgres`、`proacl` 只授 `postgres` 与 `service_role`（`authenticated` 拿不到，设计正确）。
- 仓库 `supabase/config.toml:125-133` 两个函数 `verify_jwt = true`，部署后仍要求携带用户 JWT，不会变成公开接口。

### 打算做的

1. `delete-account`：`supabase functions deploy delete-account --project-ref jkkwbguoslsndjepcrlw --use-api`（`--use-api` = 服务端打包，不需要本地再拉 Deno 镜像）。
2. 需要的密钥：`SUPABASE_SERVICE_ROLE_KEY`（函数用 admin client 调 RPC）。CLI 已登录，可用 `supabase projects api-keys` 取到并 `supabase secrets set` 写入项目密钥——**我不会把任何 key 打印到终端、写进仓库或放进 APK**。
3. `send-recovery-email-otp`：**建议本轮先不部署**。它自己实现裸 SMTP（`supabase/functions/send-recovery-email-otp/index.ts:90`），默认 `host=inbucket, port=1025`（`index.ts:191-192`）——那是本地 Docker 栈的假邮箱。云端没有 inbucket，要真送达必须提供一套真实 SMTP（例如 QQ 邮箱的 `smtp.qq.com:465/587` + 授权码），并写进项目密钥。没有凭证就部署，只会得到一个稳定返回 502 的函数。

### 需要你定的一件事

`delete-account` 一旦部署，注销入口在云端就是**真的会删账号**。我建议部署后**只用一个我自己新建的测试账号**验证（不碰 `account-e@example.com` / `account-f@example.com`），并在报告里说明那个测试账号被注销了。

---

## C. 跨设备 Realtime 云端实测（Stage 3 第 6/7 项）

现在 `adb devices` 是空的——两台模拟器已不在。要做云端双机实测需要：

1. 启动现有 AVD（`Small_Phone` 等，**不新建、不下载镜像**）；
2. 把云端交付包 `dist\Between-Us-0.1.1-云端联机版-release-arm64-20261023.apk`（35.6 MB，SHA-256 `86dc585f…292d`，HEAD `2756a6f`，release 模式 + 调试签名）用 `adb install -r` 装到两台；
3. 两个账号分别登录，A 端删一条计划/随记，B 端**完全不碰屏幕**，用 `logcat -d -s flutter` 抓 `[Realtime] Data changed` 回调与界面消失证据；
4. 会产生并保留 1–2 条新的云端墓碑行（按 §六 只建不删）。

这一步是「装应用 + 写云端测试数据」，需要你点头我才执行。

---

## D. Release 正式签名

- 现状：`android/app/build.gradle.kts:33` 是 `signingConfig = signingConfigs.getByName("debug")`，`:34` 关闭 cleartext。所以到目前为止所有 "release" 包都是**调试证书签的**，不能当正式分发版，也无法与正式包共存安装。
- 打算做的：
  1. `keytool` 生成 `between-us-release.jks`，**存放位置在仓库外**（建议 `F:\between-us-keystore\`，并立刻做一份副本到你指定的位置——keystore 丢了就永远无法覆盖安装）；
  2. 口令写进 `android/key.properties`（**必须在 `.gitignore` 里**，我先验证再写），`build.gradle.kts` 改成读取该文件、缺失时回退 debug 并在构建日志里显式告警；
  3. 重新出云端 release APK，报告里给 SHA-256 与签名证书指纹（`apksigner verify --print-certs`），并说明**换签名后必须先卸载旧包**才能装新包。
- 明确不做：不把你的 keystore 提交进 Git，不把口令写进任何文档或聊天记录。

---

## 我建议的顺序

`A（邮件码）→ B（只上 delete-account）→ C（双机实测）→ D（正式签名）→ 最终交付报告`。
理由：A、B 决定「你和女朋友能不能各自注册上云」，这是产品的入口；C 需要 A/B 之后才有完整回归意义；D 换签名意味着重装，放最后一次性做完。
