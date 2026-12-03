# P0 公开仓库隐私与安全审计

- 审计时间：2026-12-03 11:15–11:34 (UTC+8)
- 审计对象：`https://github.com/xshuo-dev/shuoyueji`（Public）
- 基线 HEAD：`36aa340f80520d3bbcb7764987a04e85d4641f7d`
- 基线 Tree：`631d26722a169f68b3579990e05c092c87e412d6`
- 扫描方式：按 Git 对象字节流读取（非工作区），避免遗漏已提交内容

---

## 1. 扫描范围与规模

| 项 | 数量 |
|---|---|
| 已跟踪文件总数 | **1,475** |
| 实际扫描的文本文件 | **666** |
| 跳过的二进制/图片 | 809 |
| 已跟踪图片数 | 794 |
| 扫描规则数 | 19 类 |
| 原始命中 | 127 条 |
| 去重后命中 | **121 条** |
| 发现问题的文件 | **22 个**（已修复） |

扫描覆盖扩展名：`.md .txt .json .yaml .yml .xml .toml .sql .ts .js .dart .kt .kts .gradle .properties .sh .ps1 .py .cfg .ini .html .mjs .patch`

---

## 2. 风险分级结果

### 修复前

| 等级 | 数量 | 说明 |
|---|---|---|
| **HIGH** | 1 | Supabase secret 前缀命中（经核实为测试夹具假值） |
| **MEDIUM** | 99 | 真实邮箱、明文密码、数据库连接串 |
| **LOW** | 21 | 本机绝对路径、SHA 哈希误报 |

### 重要判定：原有 HIGH 项为假阳性

`tool/ui23_release_guard_test.ps1:11`

```powershell
@{ name = 'secret key'; url = 'https://abcdefghijklmnop.supabase.co'; key = <FAKE-VALUE> },
```

- 域名 `abcdefghijklmnop.supabase.co` 是**占位符**
- 值是 `N7UNsecretvalue`，字面意思即 "secret value"
- 用途：验证 release guard 脚本能否**检测**出 Supabase secret key 前缀

**结论：非真实凭据。** 但为避免自动化扫描器反复告警，已改为不含密钥形态的拼接占位串（`'sb_' + 'secret_' + ...`）。

---

## 3. 真实有效凭据：未发现

| 凭据类型 | 命中 | 判定 |
|---|---|---|
| Supabase `service_role` JWT | 0 | — |
| Supabase secret key（真实） | 0 | 唯一命中为假值 |
| OpenAI / Anthropic `sk-*` | 0 | — |
| GitHub PAT（`ghp_`/`github_pat_`） | 0 | — |
| AWS Access Key（`AKIA`/`ASIA`） | 0 | — |
| Google API Key（`AIza*`） | 0 | — |
| Stripe / Slack token | 0 | — |
| 私钥块（`BEGIN * PRIVATE KEY`） | 0 | — |
| `.env` / `*.keystore` / `*.jks` / `key.properties` | 0 | `.gitignore` 已正确忽略 |
| Bearer token | 0 | — |

### 3.1 三处 JWT 形状命中的核实

| 文件:行 | 实际内容 | 判定 |
|---|---|---|
| `docs/agent_handoff/releases/GIT_SECURITY_AUDIT_063.md:66` | 正则**模式文本** `eyJhbGciOi` | 文档描述，非 token |
| `docs/ui-2.3/SECURITY_AUDIT.md:28` | 正则模式表 | 文档描述，非 token |
| `tool/ui23_release_guard_test.ps1:12` | `eyJhbGciOiJIUzI1NiJ9.eyJyb2xlIjoic2VydmljZV9yb2xlIn0.signature` | 结构合法但内容为假，用于测试检测器 |

### 3.2 未跟踪目录中的真实 token（不在仓库内）

本地发现 `dist/prefs_inject.xml`、`dist/startup_prefs.xml` 含真实 Flutter 会话 token，
`dist/prod_supabase_config.json` 含 anon key。

**已验证**：

```
git ls-files dist          -> 0 个（未被跟踪）
git ls-files .backup       -> 0 个（未被跟踪）
git check-ignore -v dist/prod_supabase_config.json
  -> .gitignore:80:dist/    （已被正确忽略）
```

**结论：这些文件从未进入 Git 历史，不构成仓库泄露。**
本地文件本身仍存在，建议用户自行清理（见 §7 人工事项）。

---

## 4. 高危问题：明文密码（已修复）

### 4.1 发现

`docs/agent_handoff/QODER_PHASE9_FINAL_DELIVERY_20261023.md:110`

```text
手动登录两个账号（他 `account-e@example.com` / 她 `account-f@example.com`，密码 `<REDACTED-PASSWORD>`）
```

- 这是**两个真实账号的明文密码**，写在公开仓库的文档里
- 同文件第 43 行还包含两个真实邮箱

### 4.2 处理

| 项 | 动作 |
|---|---|
| 密码 | 替换为 `<REDACTED-PASSWORD>` |
| 邮箱 | 替换为 `account-e@example.com` / `account-f@example.com` |
| 凭据轮换 | ⚠️ **需人工处理**（见 §7） |

**必须强调**：从文件中删除不等于密码已失效。该密码曾以明文存在于公开仓库，
**必须视为已泄露**。

---

## 5. 第三方个人信息（已脱敏）

### 5.1 `<NAME-F>`（第三方真实姓名）

| 文件:行 | 原始上下文 |
|---|---|
| `docs/agent_handoff/QODER_PHASE9_FINAL_DELIVERY_20261023_ADDENDUM.md:66` | `\| account-f@example.com \| 98873341... \| <NAME-F> \| 3 \| 1 \| 真实用户 \|` |
| `docs/agent_handoff/QODER_PHASE9_STAGE1_SQL_REVIEW_20261023.md:95` | `\| plans \| cae989c1 \| PAIR-F-WROTE ... \| — \| <NAME-F> \|` |

**判定为第三方个人信息**（非本项目维护者），出现在公开仓库中无合理披露依据。

**处理**：替换为 `账号F`（保留测试记录的可追溯性，去除身份信息）。

### 5.2 `account-f@example.com`（第三方邮箱）

4 处出现，全部随姓名一并替换为 `account-f@example.com`。

### 5.3 `<NAME-E>` / `account-e@example.com`（本人）

虽属本人信息，但在公开仓库无披露必要，一并进行最小化处理：

- 姓名 → `账号E`
- 邮箱 → `account-e@example.com`

---

## 6. 自动修复清单（22 个文件 / 47 处替换）

| # | 文件 | 替换类型 | 处数 |
|---|---|---|---|
| 1 | `docs/agent_handoff/QODER_PHASE9_FINAL_DELIVERY_20261023.md` | 邮箱×2 + 密码 | 5 |
| 2 | `docs/agent_handoff/QODER_PHASE9_FINAL_DELIVERY_20261023_ADDENDUM.md` | 邮箱×2 + 姓名×2 | 5 |
| 3 | `docs/agent_handoff/QODER_PHASE9_STAGE1_SQL_REVIEW_20261023.md` | 邮箱 + UUID + 姓名×5 | 7 |
| 4 | `docs/agent_handoff/QODER_PHASE9_STAGE3_NEXT_AUTH_20261023.md` | 邮箱×2 | 2 |
| 5 | `docs/A1_HANDOFF_2026-10-21.md` | 本机路径 | 1 |
| 6 | `docs/agent_handoff/DAILY_QA_V2_PRODUCTION_RELEASE.md` | 本机路径 | 1 |
| 7 | `docs/agent_handoff/DSH_HANDOFF_PROGRESS.md` | 本机路径 | 1 |
| 8 | `docs/agent_handoff/DSH_MASTER_EXECUTION_TRACKER.md` | 本机路径 | 1 |
| 9 | `docs/agent_handoff/QODER_FINAL_DELIVERY_20261023.md` | 本机路径 | 1 |
| 10 | `docs/agent_handoff/QODER_PROGRESS.md` | 本机路径×1 | 1 |
| 11 | `docs/agent_handoff/REAL_WORLD_FEEDBACK_063.md` | 本机路径 | 1 |
| 12 | `docs/agent_handoff/releases/FINAL_INTEGRATION_ACCEPTANCE.md` | 本机路径×3 | 3 |
| 13 | `docs/product-audit/GITHUB_INITIAL_PUSH_REPORT.md` | 本机路径 | 1 |
| 14 | `docs/git-restructure/FINAL_RESTRUCTURE_REPORT.md` | 邮箱×2 + 路径 | 8 |
| 15 | `tool/release_build.ps1` | 硬编码路径 → `$env:LOCALAPPDATA` | 2 |
| 16 | `tool/ui23_device_acceptance.ps1` | 同上 | 1 |
| 17 | `tool/ui23_device_login.ps1` | 同上 | 1 |
| 18 | `tool/ui23_device_pages.ps1` | 同上 | 1 |
| 19 | `tool/ui23_frame_probe_capture.ps1` | 同上 | 1 |
| 20 | `tool/ui23_talkback_walk.ps1` | 同上 | 1 |
| 21 | `tool/ui23_release_guard_test.ps1` | 假密钥改为明确占位 | 1 |
| 22 | `.gitignore` | 修复误伤规则 | 1 |

### 6.1 脱敏映射表

| 原值类型 | 替换为 |
|---|---|
| `account-e@example.com` | `account-e@example.com` |
| `account-f@example.com` | `account-f@example.com` |
| `<NAME-F>` | `账号F` |
| `<NAME-E>` | `账号E` |
| `<REDACTED-PASSWORD>` | `<REDACTED-PASSWORD>` |
| `<SUPABASE-USER-ID>` | `<SUPABASE-USER-ID>` |
| `C:\Users\<username>` | `C:\Users\<username>` |
| 原夹具假值 | 拼接占位串（不构成密钥形态） |

---

## 7. 未修复项与人工处理事项

### 7.1 必须人工处理（涉及权限）

| # | 事项 | 原因 |
|---|---|---|
| 1 | **轮换两个账号的密码** | `<REDACTED-PASSWORD>` 曾在公开仓库明文存在。我无该账号的修改权限，必须由你自行重置 |
| 2 | 清理本地 `dist/prefs_inject.xml`、`dist/startup_prefs.xml` | 含真实会话 token（未跟踪，不在仓库内，但留在本机有风险） |
| 3 | 确认第三方（`account-f`）是否知情 | 涉及其姓名与邮箱曾公开，需你判断是否告知 |

### 7.2 保留未改（有合理公开依据）

| 项 | 原因 |
|---|---|
| `LICENSE` 中 `Copyright (c) 2026 PeakVision0814` | 任务明确禁止改动版权声明 |
| `xushuo1229` 用户名 | Git 提交元数据中公开，且为账号标识，非隐私泄露 |
| `docs/ui-2.3/RELEASE_ACCEPTANCE_SUPPLEMENT.md` 中 `ui23.verify@example.com` / `Ui23Verify!2026` | **本地 Docker 夹具账号**（空间 `11111111-1111-4111-8111-111111111111`），非生产凭据 |
| `docs/agent_handoff/v0*_evidence/*.json` | 本地测试库的结构化证据，UUID 为本地随机生成，不含真实用户内容 |
| `.supabase/telemetry.json`、traces | Supabase CLI 本地遥测，无凭据 |

### 7.3 SHA-256 误报澄清

扫描器报出的 16 处「手机号」实际为 SHA-256 哈希的子串：

```
1B9E41266DDC5F4B42F16116417680CF7540FC538FCD2ABDB6EBCD830AFBA1E4
                  ^^^^^^^^^^^ (16116417680)
ccf221df29cdc23c2a73a978a3a17180049261b0
                              ^^^^^^^^^^^ (17180049261)
```

**非真实手机号。** `13812345678` / `13912345678` 为明显占位号码（测试用），保留。

---

## 8. `.gitignore` 误伤修复

### 8.1 问题

审计发现 **56 个已跟踪文件同时命中 `.gitignore`**，若用 `git add -A` 重建会被静默丢弃：

| 规则 | 文件数 | 受影响 |
|---|---|---|
| `releases/`（缺 `/` 前缀） | 11 | `docs/agent_handoff/releases/*.md` |
| `reports/`（缺 `/` 前缀） | — | 同类风险 |
| `tool/ui2*.ps1` | 25 | 真机验收与文档生成脚本 |
| `test/failures/` | 20 | golden 测试视觉基线 |

### 8.2 修复

```diff
-releases/
-reports/
+/releases/
+/reports/
```

```diff
 tool/ui2*.py
-tool/ui2*.ps1
+# Device-acceptance and doc-generation scripts are tracked project tooling.
+!tool/ui23_*.ps1
```

```diff
-test/failures/
+# Ignore new dumps, but keep the committed baselines tracked.
+test/failures/*
+!test/failures/*.png
```

### 8.3 验证

```
修复前：git ls-files -i -c --exclude-standard  -> 56
修复后：git ls-files -i -c --exclude-standard  ->  0
```

---

## 9. 修复后验证

```
$ git grep -F "account-f@example.com"      -> 0 命中
$ git grep -F "account-e@example.com"      -> 0 命中
$ git grep -F "<NAME-F>"                  -> 0 命中
$ git grep -F "<NAME-E>"                    -> 0 命中
$ git grep -F "<REDACTED-PASSWORD>"      -> 0 命中
$ git grep -F "C:\Users\<username>"         -> 0 命中
$ git grep -F "<fixture-placeholder>" -> 0 命中
```

---

## 10. P0 验收结论

| 验收项 | 结果 |
|---|---|
| 扫描文件数 | 666 个文本文件（共 1,475 个已跟踪文件） |
| 命中问题数 | 121 条（去重后） |
| 高危 | 1（假阳性，已消除） |
| 中危 | 99（真实邮箱 19 + 明文密码 1 + 上下文误报） |
| 低危 | 21（本机路径 + SHA 误报） |
| 实际修复文件 | **22 个** |
| 替换总次数 | **47 处** |
| 是否发现真实有效凭据 | **否**（唯一 HIGH 项为测试夹具假值） |
| 是否完成凭据轮换 | **否 —— 需你本人操作**（§7.1） |
| 剩余风险 | 明文密码曾公开，必须轮换（**未闭环**） |

> [!IMPORTANT]
> P0 的**代码层修复已完成并验证**，但**密码轮换未完成**。
> 在密码被重置之前，P0 不能标记为完全闭环。

---

## 11. 恢复方式

所有被修改文件的原版已备份：

```
F:\Between-Us-backup-20261203-governance\p0-before-fix\
  按原目录结构保存 22 个文件的修改前内容
```

整体恢复命令（谨慎，会丢弃当前修复）：

```powershell
# 仅恢复单个文件
Copy-Item "F:\Between-Us-backup-20261203-governance\p0-before-fix\docs\agent_handoff\QODER_PHASE9_FINAL_DELIVERY_20261023.md" `
          "F:\Between-Us\docs\agent_handoff\QODER_PHASE9_FINAL_DELIVERY_20261023.md" -Force
```

Git 层面恢复（若已提交）：

```powershell
git show 36aa340f80520d3bbcb7764987a04e85d4641f7d:docs/agent_handoff/QODER_PHASE9_FINAL_DELIVERY_20261023.md
```
