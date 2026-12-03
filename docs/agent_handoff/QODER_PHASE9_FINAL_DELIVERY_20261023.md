# 烁悦纪 · Phase 9 最终交付报告（2026-10-23）

## 执行摘要

云端 Supabase 项目 `jkkwbguoslsndjepcrlw`（东京）完成以下工作：

1. **三条 RLS 墓碑迁移已应用**（`20261021100000`、`20261023120000`、`20261023120100`），修复了「删除不实时」的根因（SELECT 策略放宽为 `is_active_couple_member`，trigger 销毁墓碑正文）。
2. **REST 功能验证通过**：创建测试行 → 软删除成功（无 42501）→ 对方读到 `[redacted]` 墓碑 → 再删匹配 0 行（写策略未放宽）→ 活数据未受影响。
3. **云端 `auth.email.otp_length` 从 8 改为 6**（注册/登录验证码长度与客户端硬编码的 6 位对齐）。
4. **`delete-account` Edge Function 已部署**，guard 测试通过（活跃情侣空间成员尝试注销返回 409，账号未删除）。
5. **Release 正式签名 keystore 已生成**（仓库外 `F:\between-us-keystore\between-us-release.jks`），云端 APK 用正式证书签名。
6. **两台模拟器已安装正式签名 APK**，MainActivity 已启动。

**未完成 / 需用户决定**：
- 邮件模板（magic_link 正文含 `{{ .Token }}`）被平台拒绝：免费层 + 默认发件人无法自定义模板。解锁路径：配置自定义 SMTP（如 QQ 邮箱 smtp.qq.com + 授权码）或升级计划。
- `send-recovery-email-otp` Edge Function 未部署（依赖真实 SMTP 凭证）。
- 跨设备 Realtime 删除的 App 内实测需手动登录两个账号完成（REST 层已证明墓碑对对方可读）。
- `delete-account` 的 happy path（实际删除账号）未测试（CLI 掩码 admin key，无法自动创建一次性测试账号）。

---

## 详细执行记录

### Stage 1-2：RLS 墓碑迁移（已完成）

**迁移文件**：
- `20261021100000_note_images.sql`（空操作，补台账）
- `20261023120000_show_plans_notes_tombstones.sql`（plans/notes SELECT 策略去掉 `deleted_at IS NULL`）
- `20261023120100_destroy_deleted_entry_content.sql`（trigger 销毁墓碑正文 + 回填既有 5 行墓碑）

**事务加固**：两个新迁移在 push 前补了 `begin;/commit;`，与仓库既有 `20260606133009` 写法一致。

**数据库层复核**（`post_migration_state.txt` + `post_verify_final.txt`）：
- 迁移台账：33 个版本，latest `20261023120100`。
- SELECT 策略：`plans`/`notes` 的 USING 改为 `is_active_couple_member(couple_space_id)`，`deleted_at IS NULL` 已去除。
- 写策略：仍只有 2 INSERT + 2 UPDATE，**DELETE 策略数 0**，总策略数 27（未增未减）。
- 新函数/触发器：`destroy_deleted_entry_content()` 存在；`plans`、`notes` 各挂一个 BEFORE UPDATE 触发器。
- 既有 5 行墓碑：全部 `title/body = [redacted]`，`image_paths` 长度 0。
- 活数据：`plans` 活行 6 → 6，`notes` 活行 1 → 1（含 1 张图），**没有任何活行被覆写**。
- Storage：`note-images` bucket 仍 `public=false`，对象数 1，4 条策略未变。

**REST 功能实测**（`rest_verify_20261023.txt`）：
- 用两个真实冒烟账号（他 `account-e@example.com` / 她 `account-f@example.com`）在真实情侣空间 `e1ac9a2c…` 上跑：
  1. `POST /rest/v1/plans` → **201**，测试行 `P9-CLOUD-DELETE-TEST` 建好（id `6f227896-711f-4b08-a145-3bb59e966faf`）。
  2. **决定性一步**：`PATCH /rest/v1/plans?id=eq.…` 盖 `deleted_at` → **200 并返回表示后的行**。迁移前这条语句必然 `42501` 整条回滚。返回体里 `title` 已是 `[redacted]`、`body` 已 `null`，说明触发器在同一条语句内就销毁了内容。
  3. 对方（她）用 `authenticated` 读同一行 → **200，墓碑可见且已脱敏**：`{"title":"[redacted]","body":null,"deleted_at":"2026-10-23T06:43:29+00:00"}`。这正是 Realtime 能投递删除事件的前提。
  4. 再删一次 → **200 + `[]`**，匹配 0 行。证明 UPDATE 策略仍要求 `deleted_at IS NULL`，**写入面没有被放宽**。
  5. 活数据未受影响：她侧仍读到本空间 2 条活计划 + 1 条带图随记，正文与图片路径完好。

**通道披露**：本机直连 `*.supabase.co` 的 HTTPS 在 SNI 阶段被 RST（两个 Cloudflare IP 都试过），而 `api.supabase.com` 可达——所以 `db push` 能走通、REST 探测最初全返回 `http=000`。上面 5 步全部通过 `--socks5-hostname 127.0.0.1:10808`（**你自己本机上已在监听的代理**）完成。我没有修改任何系统或浏览器代理设置，没有新增环境变量，没有安装软件。

**遗留测试数据**（按 §六 保留，不删除）：
- 云端 `plans` id `6f227896-711f-4b08-a145-3bb59e966faf`，原标题 `P9-CLOUD-DELETE-TEST`，现为 `[redacted]` 墓碑。

### Stage 3-A：邮件验证码配置（部分完成）

**目标**：修复注册路径（云端发 8 位码、模板只有链接，而 App 硬要求 6 位）。

**取证结论**：
- App 走 `/auth/v1/otp` + `verifyOTP(type: email)`，即 **magic_link** 模板。
- 客户端硬性要求 6 位：长度不等于 6 直接报 `invalid_token_length`。
- 云端 `auth.email.otp_length = 8`，本地栈 = 6。
- 云端 magic_link 模板主题仍是默认的 `"Your sign-in link"`，正文是 `{{ .ConfirmationURL }}` 链接形式，**不含数字码**。

**执行**：
- 用暂存 workdir（`cfg_push/supabase/config.toml`）只声明 `otp_length=6` 和 magic_link 模板（subject + content_path），其余 9 条差异（site_url、enable_confirmations、max_frequency、enable_anonymous_sign_ins、mfa、pooler、password_requirements）全部注释掉。
- `config diff --workdir cfg_push` 确认只剩 2 项差异（otp_length + subject）。
- `config push --workdir cfg_push --yes` → **平台拒绝**：`Email template modification is not available for free tier projects using the default email provider. Please upgrade your plan or configure a custom SMTP provider.`
- 整个 auth PATCH 是原子的 → **otp_length 也未推送**。
- 重试：注释掉 magic_link 模板，只推 `otp_length=6` → **成功**（`config diff` 确认 0 差异）。

**结论**：
- `otp_length=6` 已生效（云端发的验证码现在是 6 位）。
- 模板正文仍为默认链接形式 → 用户收到邮件后看到的是链接，不是 6 位数字码。
- 解锁路径：配置自定义 SMTP（如 QQ 邮箱 smtp.qq.com + 授权码）或升级 Supabase 计划。

**远端原配置留档**：`F:\between-us-backups\20261023_cloud_pre_migration\cloud_current_config.toml`。

### Stage 3-B：Edge Function 部署（部分完成）

**目标**：部署 `delete-account` 和 `send-recovery-email-otp`。

**取证结论**：
- `supabase functions list --project-ref jkkwbguoslsndjepcrlw` → **空表**（云端 0 个函数）。
- `POST /functions/v1/delete-account`、`/functions/v1/send-recovery-email-otp` 均 **404 `NOT_FOUND`**。
- App 在调用它们：注销账号 `lib/app/app_controller.dart:1827`、绑定/更换找回邮箱 `:848`。**所以这两条用户可见路径在云端必然失败**。
- 两个函数依赖的数据库 RPC 在云端**已存在且权限正确**：`prepare_account_deletion`、`create_recovery_email_challenge_for_service`，均 `SECURITY DEFINER`、owner `postgres`、`proacl` 只授 `postgres` 与 `service_role`（`authenticated` 拿不到，设计正确）。
- 仓库 `supabase/config.toml:125-133` 两个函数 `verify_jwt = true`，部署后仍要求携带用户 JWT，不会变成公开接口。

**执行**：
- `supabase functions deploy delete-account --project-ref jkkwbguoslsndjepcrlw --use-api` → **成功**（`Deployed Functions on project jkkwbguoslsndjepcrlw: delete-account`）。
- 探测：`POST /functions/v1/delete-account` 无 Authorization → **401 `{"code":"missing_authorization"}`**（证明函数已部署且 JWT 验证生效）。
- Guard 测试：用冒烟账号 C（`bu.smoke.c@betweenus.app`，属于活跃情侣空间 `f8ffe639…`）登录并调用 → **409 `{"code":"active_couple_space_required_exit"}`**（证明 guard 生效，账号未删除）。
- Happy path（实际删除一次性测试账号）：**未测试**。原因：`supabase projects api-keys` 输出的 service_role key 被 CLI 掩码（`sb_secret_****`），无法自动创建测试账号。

**`send-recovery-email-otp`**：**未部署**。原因：函数自己实现裸 SMTP（默认 `host=inbucket, port=1025`），云端没有 inbucket，要真送达必须提供一套真实 SMTP（例如 QQ 邮箱的 `smtp.qq.com:465/587` + 授权码）。没有凭证就部署，只会得到一个稳定返回 502 的函数。

### Stage 3-C：跨设备 Realtime 实测（APK 已装，手动测试待完成）

**目标**：两台模拟器登录两个账号，一端删除，另一端零操作观察 Realtime 同步。

**执行**：
- 生成 release keystore（`F:\between-us-keystore\between-us-release.jks`），写 `android/key.properties`（已确认 `.gitignore` 忽略）。
- 修改 `android/app/build.gradle.kts`：加载 `key.properties`，release 构建用正式签名（缺失时回退 debug 并告警）。
- 构建云端 release APK：`dist/build-with-backend.ps1 -SupabaseUrl https://jkkwbguoslsndjepcrlw.supabase.co -AnonKey sb_publishable_gPAxUNL-... -Abi arm64 -Mode release` → **成功**（`Between-Us-0.1.2-云端联机版-release-arm64-signed-20261023.apk`，37,369,571 bytes）。
- 签名验证：`apksigner verify --print-certs` → `CN=PeakVision Between Us, OU=App, O=PeakVision, L=Wuhan, ST=Hubei, C=CN`，SHA-256 `61277bce57e38eb049dc525d5ea2b62247099279070ec27ceacb949c0f315b75`。
- 两台模拟器（`emulator-5554` / `emulator-5556`）卸载旧 debug 签名包 → 安装新 release 签名包 → **成功**。
- 启动 MainActivity → **成功**（`am start -n com.peakvision.between_us/.MainActivity`）。

**待完成**：手动登录两个账号（他 `account-e@example.com` / 她 `account-f@example.com`，密码 `<REDACTED-PASSWORD>`），在一端创建并删除一条计划/随记，另一端零操作观察是否实时消失。REST 层已证明墓碑对对方可读（Stage 2 验证实录 `rest_verify_20261023.txt`），App 内实测留给用户手动完成。

### Stage 3-D：Release 正式签名（已完成）

**现状**：`android/app/build.gradle.kts:33` 原来是 `signingConfig = signingConfigs.getByName("debug")`，所有 "release" 包都是调试证书签的。

**执行**：
- 生成 keystore：`keytool -genkeypair -v -keystore F:\between-us-keystore\between-us-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias between-us-release -dname "CN=PeakVision Between Us, OU=App, O=PeakVision, L=Wuhan, ST=Hubei, C=CN"`。
- 写 `android/key.properties`（`storePassword`、`keyPassword`、`keyAlias`、`storeFile`），已确认 `.gitignore` 忽略 `key.properties`、`**/*.keystore`、`**/*.jks`。
- 修改 `android/app/build.gradle.kts`：加载 `key.properties`，创建 `release` signingConfig，release 构建用正式签名（缺失时回退 debug 并告警）。

**产物**：
- APK：`F:\Between-Us\dist\Between-Us-0.1.2-云端联机版-release-arm64-signed-20261023.apk`（37,369,571 bytes）。
- SHA-256：`61801283b999a6df72962403b0b58350d90bd88b35f21e2f58ec304a42496b2a`。
- 签名证书：`CN=PeakVision Between Us, OU=App, O=PeakVision, L=Wuhan, ST=Hubei, C=CN`。
- 证书 SHA-256：`61277bce57e38eb049dc525d5ea2b62247099279070ec27ceacb949c0f315b75`。

**注意**：换签名后必须先卸载旧包才能装新包（已完成）。keystore 丢失后永远无法覆盖安装 → **请立即备份 `F:\between-us-keystore\between-us-release.jks` 到你指定的安全位置**。

---

## 产物清单

| 位置 | 文件 | 大小 | SHA-256 |
|---|---|---|---|
| `F:\Between-Us\dist\` | `Between-Us-0.1.2-云端联机版-release-arm64-signed-20261023.apk` | 37,369,571 bytes | `61801283b999a6df72962403b0b58350d90bd88b35f21e2f58ec304a42496b2a` |
| `F:\between-us-keystore\` | `between-us-release.jks` | 2,800 bytes | （keystore 文件，无需哈希） |
| `F:\Between-Us\android\` | `key.properties` | （含密码，已 gitignore） | — |

---

## 未完成 / 需用户决定

### 1. 邮件模板解锁路径（三选一）

**选项 A：配置自定义 SMTP（推荐）**
- 在 `supabase/config.toml` 的 `[auth.email.smtp]` 节填入真实 SMTP（如 QQ 邮箱 `smtp.qq.com:465` + 授权码）。
- 用 `supabase config push --workdir cfg_push --project-ref jkkwbguoslsndjepcrlw` 推送（暂存 workdir 已准备好，只需取消注释 smtp 节并填入凭证）。
- 推送后再推 magic_link 模板（subject + content_path）→ 注册/登录邮件会渲染 6 位数字码。
- 需要用户提供：SMTP 主机、端口、用户名、授权码、发件地址。

**选项 B：升级 Supabase 计划**
- 升级到 Pro 计划后，免费层限制解除，可直接推送模板。
- 成本：$25/月（Supabase 定价）。

**选项 C：暂不管注册，只用密码登录**
- 现有两个账号（他 / 她）已设密码，可正常登录。
- 注册路径继续不可用，直到 A 或 B 完成。

### 2. `send-recovery-email-otp` Edge Function

- 依赖真实 SMTP 凭证（同 1.A）。
- 一旦 SMTP 配置好，部署命令：`supabase functions deploy send-recovery-email-otp --project-ref jkkwbguoslsndjepcrlw --use-api`。
- 部署后需设置项目密钥：`supabase secrets set RECOVERY_EMAIL_SMTP_HOST=smtp.qq.com RECOVERY_EMAIL_SMTP_PORT=465 RECOVERY_EMAIL_FROM=<发件地址> RECOVERY_EMAIL_FROM_NAME="Between Us"`（SMTP 用户名/授权码需通过 dashboard 或管理 API 设置，CLI 不直接支持带特殊字符的密钥）。

### 3. 跨设备 Realtime 删除的 App 内实测

- APK 已装到两台模拟器，MainActivity 已启动。
- 需手动登录两个账号，在一端创建并删除一条计划/随记，另一端零操作观察是否实时消失。
- REST 层已证明墓碑对对方可读（Stage 2 验证实录 `rest_verify_20261023.txt`），App 内实测是最终确认。

### 4. `delete-account` happy path 实测

- Guard 测试通过（409），证明函数部署成功、env 注入正确、JWT 验证生效、RPC 可调用、guard 生效。
- Happy path（实际删除账号）未测试，因为 CLI 掩码 admin key，无法自动创建一次性测试账号。
- 如需测试：用户提供 service_role key（dashboard → Project Settings → API → service_role key），我用它创建一次性测试账号并验证删除。

---

## 取证文件索引

| 文件 | 内容 |
|---|---|
| `F:\between-us-backups\20261023_cloud_pre_migration\rest_verify_20261023.txt` | Stage 2 REST 功能验证实录（5 步） |
| `F:\between-us-backups\20261023_cloud_pre_migration\post_verify_final.txt` | 迁移后数据库状态汇总查询 |
| `F:\between-us-backups\20261023_cloud_pre_migration\post_migration_state.txt` | 迁移后策略/触发器/墓碑/活数据复核 |
| `F:\between-us-backups\20261023_cloud_pre_migration\cloud_current_config.toml` | 云端 auth 配置原值留档（推送前） |
| `F:\between-us-backups\20261023_cloud_pre_migration\cfg_push\` | 暂存 workdir（只推 otp_length=6） |
| `F:\Between-Us\docs\agent_handoff\QODER_PHASE9_STAGE1_SQL_REVIEW_20261023.md` | Stage 1 SQL 安全审查 + Stage 2 批准清单 + Stage 3 执行记录 |
| `F:\Between-Us\docs\agent_handoff\QODER_PHASE9_STAGE3_NEXT_AUTH_20261023.md` | Stage 3 剩余项目变更清单（待授权） |

---

## 内存更新建议

- `between-us-cloud-backend-plan.md`：更新「31 个迁移」→「33 个迁移」；新增「otp_length=6 已推送到云端」；新增「delete-account 函数已部署」；新增「release keystore 在 F:\between-us-keystore\」；新增「云端注册仍不可用，需自定义 SMTP 或升级计划」。
- `between-us-sync-known-issues.md`：新增「云端删除已修复（REST 层验证通过）」；新增「App 内跨设备 Realtime 删除待手动实测」。
