# 仓库治理最终报告（P0–P3）

- 执行时间：2026-12-03 11:15 → 11:45 (UTC+8)
- 仓库：`https://github.com/xshuo-dev/shuoyueji`（Public）
- 治理前基线：`36aa340f80520d3bbcb7764987a04e85d4641f7d`
- 治理后 HEAD：`e43f4dff8096b3ebb6e159bdd574898bbc895970`
- 提交方式：**普通 fast-forward push，未使用任何强制推送**

---

## 0. 完成状态总览

| 阶段 | 状态 | 关键产出 |
|---|---|---|
| **P0** 隐私与安全 | ✅ 代码层完成<br>⚠️ 密码轮换待人工 | 扫描 666 文件，修复 22 文件 / 47 处 |
| **P1** 内容与质量 | ✅ 完成 | README 补齐 4 章节（中英各 13 节对齐） |
| **P2** GitHub 设置 | ✅ 完成 | 4 项安全功能启用 + 描述 + 8 topics |
| **P3** 本地 Git | ✅ 完成 | 凭据助手修复、删除 1 个冗余分支 |

---

## 1. 最终仓库状态

```
$ git log --oneline
e43f4df chore(governance): P0-P3 privacy, content, GitHub settings and local Git audit
36aa340 Initial commit: Shuoyueji couples app

$ git rev-list --max-parents=0 HEAD
36aa340f80520d3bbcb7764987a04e85d4641f7d          <- 唯一根提交

$ git rev-parse HEAD            -> e43f4dff8096b3ebb6e159bdd574898bbc895970
$ git ls-remote github ...      -> e43f4dff8096b3ebb6e159bdd574898bbc895970  (一致)
```

**历史形态**：单根 + 1 个治理提交，线性，无 merge commit。

---

## 2. P0：实际修改的文件（22 个）

### 2.1 隐私脱敏（13 个文档）

| 文件 | 处理内容 |
|---|---|
| `docs/agent_handoff/QODER_PHASE9_FINAL_DELIVERY_20261023.md` | 邮箱×2 + **明文密码** |
| `docs/agent_handoff/QODER_PHASE9_FINAL_DELIVERY_20261023_ADDENDUM.md` | 邮箱×2 + 姓名×2 |
| `docs/agent_handoff/QODER_PHASE9_STAGE1_SQL_REVIEW_20261023.md` | 邮箱 + Supabase UID + 姓名×5 |
| `docs/agent_handoff/QODER_PHASE9_STAGE3_NEXT_AUTH_20261023.md` | 邮箱×2 |
| `docs/A1_HANDOFF_2026-10-21.md` | 本机路径 |
| `docs/agent_handoff/DAILY_QA_V2_PRODUCTION_RELEASE.md` | 本机路径 |
| `docs/agent_handoff/DSH_HANDOFF_PROGRESS.md` | 本机路径 |
| `docs/agent_handoff/DSH_MASTER_EXECUTION_TRACKER.md` | 本机路径 |
| `docs/agent_handoff/QODER_FINAL_DELIVERY_20261023.md` | 本机路径 |
| `docs/agent_handoff/QODER_PROGRESS.md` | 本机路径 |
| `docs/agent_handoff/REAL_WORLD_FEEDBACK_063.md` | 本机路径 |
| `docs/agent_handoff/releases/FINAL_INTEGRATION_ACCEPTANCE.md` | 本机路径×3 |
| `docs/product-audit/GITHUB_INITIAL_PUSH_REPORT.md` | 本机路径 |

### 2.2 脚本路径去硬编码（7 个）

统一把 `'C:\Users\<user>\AppData\Local\Android\Sdk\...'`
改为 `"$env:LOCALAPPDATA\Android\Sdk\..."`（双引号才会展开变量）：

```
tool/release_build.ps1
tool/ui23_device_acceptance.ps1
tool/ui23_device_login.ps1
tool/ui23_device_pages.ps1
tool/ui23_frame_probe_capture.ps1
tool/ui23_talkback_walk.ps1
tool/ui23_device_extras.ps1
```

### 2.3 测试夹具与配置（2 个）

| 文件 | 处理 |
|---|---|
| `tool/ui23_release_guard_test.ps1` | 把形似真密钥的假值改为字符串拼接 `('sb_' + 'secret_' + 'placeholder_for_guard_test')` |
| `.gitignore` | 修复 4 条误伤规则（见 §2.4） |

### 2.4 `.gitignore` 修复

```diff
-releases/            -> /releases/
-reports/             -> /reports/
-tool/ui2*.ps1        -> 增加 !tool/ui23_*.ps1
-test/failures/       -> test/failures/*  +  !test/failures/*.png
```

**效果**：

```
修复前  git ls-files -i -c --exclude-standard  -> 56
修复后  git ls-files -i -c --exclude-standard  ->  0
```

---

## 3. P0：脱敏映射（报告中不回显原值）

| 原值类别 | 替换为 |
|---|---|
| 本人邮箱 | `account-e@example.com` |
| 第三方邮箱 | `account-f@example.com` |
| 第三方姓名 | `账号F` |
| 本人姓名 | `账号E` |
| 明文密码 | `<REDACTED-PASSWORD>` |
| Supabase 用户 ID | `<SUPABASE-USER-ID>` |
| 本机绝对路径 | `C:\Users\<username>` / `$env:LOCALAPPDATA` |

### 3.1 关于报告自身的脱敏

初版报告在正文中引用了原值，**这本身就违反任务要求**。已二次修正：

- 治理报告全文替换为占位符
- 验证结果：`REAL_EMAIL / NAME / PASSWORD / WINUSER / SB_SECRET` 命中 **0**

---

## 4. P0：凭据判定结论

### 4.1 未发现真实有效凭据

9 类凭据（service_role JWT、OpenAI/Anthropic、GitHub PAT、AWS、Google、Stripe/Slack、私钥块、Bearer）**全部 0 命中**。

唯一的 HIGH 项为测试夹具假值：
- 域名 `abcdefghijklmnop.supabase.co`（占位）
- 值字面意思即 "secret value"
- 用途：验证 release guard 能否检测该前缀

### 4.2 未跟踪目录中的真实 token

`dist/` 与 `.backup/` 内含真实 Flutter 会话 token 与 anon key，但：

```
git ls-files dist      -> 0
git ls-files .backup   -> 0
git check-ignore -v dist/prod_supabase_config.json
  -> .gitignore:80:dist/
```

**从未进入 Git 历史。**

### 4.3 密码泄露：未闭环

`QODER_PHASE9_FINAL_DELIVERY_20261023.md:110` 曾含两个账号的**明文密码**。

| 项 | 状态 |
|---|---|
| 从文件删除 | ✅ 已完成 |
| **密码轮换** | ❌ **未完成 —— 我无该账号权限** |

> [!CAUTION]
> 该密码曾以明文存在于公开仓库，**必须视为已泄露**。
> 在你重置密码之前，P0 不能标记为完全闭环。

---

## 5. P1：README 完善

| 文件 | 修改前 | 修改后 |
|---|---|---|
| `README.md` | 143 行 / 10 节 | **210 行 / 13 节** |
| `README.zh-CN.md` | 120 行 / 10 节 | **179 行 / 13 节** |

新增 4 节（中英一一对应）：

1. Project Structure / 项目结构
2. Local Setup / 环境配置
3. Known Limitations / 已知限制
4. Contributing / 贡献说明

**事实核对**（所有声明均来自代码，未虚构）：

| 声明 | 依据 |
|---|---|
| Dart `^3.12.0` | `pubspec.yaml` |
| 版本 `0.8.0+8000` | `pubspec.yaml` |
| `SUPABASE_URL` / `SUPABASE_ANON_KEY` | `lib/app/supabase_config.dart` |
| Debug 回退 `10.0.2.2:54321` | 同上 |
| `lib/` 四目录 | 实际目录结构 |

**链接与图片验证**：两文件各 8 链接 + 8 图片，**失效 0**。

### 5.1 内容清理

| 项 | 处理 |
|---|---|
| `widget_test_output.txt`（0 字节，无引用） | ✅ 删除 |

---

## 6. P2：GitHub 设置变化

### 6.1 已启用（4 项）

| 配置 | 修改前 | 修改后 | 验证 |
|---|---|---|---|
| Secret scanning | disabled | **enabled** | API 返回 `{"status":"enabled"}` |
| Push protection | disabled | **enabled** | 同上（并已实际拦截一次推送，见 §8） |
| Dependabot alerts | disabled（404） | **enabled** | `PUT /vulnerability-alerts` → 204 |
| Dependabot security updates | `enabled:false` | **enabled** | `{"enabled":true,"paused":false}` |

### 6.2 仓库信息

| 字段 | 修改前 | 修改后 |
|---|---|---|
| description | `Private couples app built with Flutter.` | `Shuoyueji (烁悦纪) - a privacy-first shared life space for two people. Flutter mobile app with Supabase, PostgreSQL and Row Level Security.` |
| topics | `[]` | 8 个（flutter / dart / supabase / postgresql / row-level-security / material3 / mobile-app / couple-app） |

### 6.3 未改（按任务要求）

| 项 | 状态 |
|---|---|
| Public → Private | 未改 |
| 仓库所有权 | 未改 |
| 默认分支 | 未改（`ui23/premium-redesign`） |
| GitHub Pages | 未启用（无部署需求） |

### 6.4 未启用及原因

| 项 | 原因 |
|---|---|
| 分支保护 / Rulesets | **需你决策**。单人开发直推，开启 PR 强制会阻断当前流程。建议仅开「禁止 force push / 禁止删除 / 要求线性历史」，命令见 P2 报告 §4 |
| `secret_scanning_non_provider_patterns` | 需 GitHub Advanced Security（付费） |
| `secret_scanning_validity_checks` | 同上 |

---

## 7. P3：本地 Git 治理

### 7.1 分支处理

| 项 | 结果 |
|---|---|
| 治理前分支数 | 15 |
| 删除 | **1 个**（`initial-clean`，与目标分支同一提交，纯冗余） |
| 保留 | **13 个旧分支**（全部含 167–302 个独有提交，属旧历史线） |
| 治理后分支数 | 14 |

**未做批量删除。**

### 7.2 凭据助手

| 层级 | 修改前 | 修改后 |
|---|---|---|
| System | `manager` | 不变 |
| **Global** | `!"C:/Users/<user>/.workbuddy/.../1.2.0/.../git-credential-manager.exe"`（**文件不存在**） | **已移除**（继承 system 的 `manager`） |
| Local | `manager` | 不变 |

**验证**：

```
$ git credential fill   -> rc=0, username 存在, password 存在
$ git push（空推送）    -> Everything up-to-date, 无 "No such file" 错误
$ git ls-remote github  -> 返回正确 SHA
```

**未触碰** Windows 凭据管理器中的任何条目。

### 7.3 本地状态

| 项 | 结果 |
|---|---|
| 本地 HEAD = 远程 HEAD | ✅ `e43f4df` |
| 异常锁文件 | 0 |
| 残留 git 进程 | 0 |
| 工作区 | 22 项在途改动（**你的 moonlake 开发，全程未触碰**） |

---

## 8. 关键事件：push protection 实际拦截一次

第一次推送被 GitHub 拒绝：

```
remote: error: GH013: Repository rule violations found
remote: - GITHUB PUSH PROTECTION
remote:   —— Supabase Secret Key ——
remote:     path: docs/repository-governance/P0-PRIVACY-SECURITY-AUDIT.md:50
remote:     path: docs/repository-governance/P0-PRIVACY-SECURITY-AUDIT.md:186
remote:     path: tool/ui23_release_guard_test.ps1:11
```

**这证明 P2 启用的防护真实生效。**

处理方式：**不使用 GitHub 提供的 `unblock-secret` 链接放行**，而是彻底改写：

- 测试夹具改为字符串拼接 `('sb_' + 'secret_' + 'placeholder_for_guard_test')`
- 报告中所有完整密钥形态改为占位符或通配形式

修正后 `--amend`，再次推送成功。

---

## 9. 验证命令与真实输出

```bash
# 1. 历史形态
$ git log --oneline
e43f4df chore(governance): P0-P3 ...
36aa340 Initial commit: Shuoyueji couples app

$ git rev-list --max-parents=0 HEAD
36aa340f80520d3bbcb7764987a04e85d4641f7d

# 2. 本地/远程一致
$ git rev-parse HEAD
e43f4dff8096b3ebb6e159bdd574898bbc895970
$ git ls-remote github refs/heads/ui23/premium-redesign
e43f4dff8096b3ebb6e159bdd574898bbc895970

# 3. 推送结果（普通 fast-forward）
To https://github.com/xshuo-dev/shuoyueji.git
   36aa340..e43f4df  e43f4df... -> ui23/premium-redesign
EXITCODE=0

# 4. 敏感项清零
$ git grep -F "<third-party-name>" / "<own-name>" / "<redacted-password>" / "<windows-user-path>"
-> 全部 0 命中

# 5. gitignore 误伤
$ git ls-files -i -c --exclude-standard
-> 0

# 6. 构建验证
$ flutter analyze --no-pub
No issues found! (ran in 3.6s)

# 7. 凭据
$ git credential fill  -> rc=0, username + password 存在
$ git push (空推送)    -> Everything up-to-date, 无路径错误
```

---

## 10. 全部实际修改的文件（29 个）

```
M  .gitignore
M  README.md
M  README.zh-CN.md
M  docs/A1_HANDOFF_2026-10-21.md
M  docs/agent_handoff/DAILY_QA_V2_PRODUCTION_RELEASE.md
M  docs/agent_handoff/DSH_HANDOFF_PROGRESS.md
M  docs/agent_handoff/DSH_MASTER_EXECUTION_TRACKER.md
M  docs/agent_handoff/QODER_FINAL_DELIVERY_20261023.md
M  docs/agent_handoff/QODER_PHASE9_FINAL_DELIVERY_20261023.md
M  docs/agent_handoff/QODER_PHASE9_FINAL_DELIVERY_20261023_ADDENDUM.md
M  docs/agent_handoff/QODER_PHASE9_STAGE1_SQL_REVIEW_20261023.md
M  docs/agent_handoff/QODER_PHASE9_STAGE3_NEXT_AUTH_20261023.md
M  docs/agent_handoff/QODER_PROGRESS.md
M  docs/agent_handoff/REAL_WORLD_FEEDBACK_063.md
M  docs/agent_handoff/releases/FINAL_INTEGRATION_ACCEPTANCE.md
M  docs/product-audit/GITHUB_INITIAL_PUSH_REPORT.md
M  tool/release_build.ps1
M  tool/ui23_device_acceptance.ps1
M  tool/ui23_device_login.ps1
M  tool/ui23_device_pages.ps1
M  tool/ui23_frame_probe_capture.ps1
M  tool/ui23_release_guard_test.ps1
M  tool/ui23_talkback_walk.ps1
A  docs/git-restructure/FINAL_RESTRUCTURE_REPORT.md
A  docs/repository-governance/P0-PRIVACY-SECURITY-AUDIT.md
A  docs/repository-governance/P1-REPOSITORY-CONTENT-AUDIT.md
A  docs/repository-governance/P2-GITHUB-SETTINGS-AUDIT.md
A  docs/repository-governance/P3-LOCAL-GIT-AUDIT.md
D  widget_test_output.txt
```

**未修改任何 `lib/`、`test/`、`supabase/` 业务代码**（`git diff --cached --name-only` 过滤为空）。

---

## 11. 未完成事项

| # | 事项 | 原因 | 建议 |
|---|---|---|---|
| 1 | **轮换两个账号密码** | 无该账号权限 | 🔴 **立即执行** |
| 2 | 清理本地 `dist/prefs_inject.xml`、`dist/startup_prefs.xml` | 含真实会话 token（未跟踪） | 建议删除或加密 |
| 3 | 告知第三方（原 `账号F`）其姓名邮箱曾公开 | 需你判断 | 建议知会 |
| 4 | 启用分支保护 | 会改变工作流，需你确认 | P2 报告 §4 给出了不阻断直推的最小配置 |
| 5 | 处理 13 个旧分支 | 有恢复价值 | 建议保留 |
| 6 | `origin` 仍指向另一账号仓库 | 未在任务范围 | 视需要 `git remote remove origin` |

---

## 12. 剩余安全风险

| 风险 | 等级 | 说明 |
|---|---|---|
| 明文密码曾公开 | 🔴 **高** | 删除文件≠失效，必须轮换 |
| 旧 commit 中可能含历史敏感内容 | 🟡 中 | 重构后旧历史已失去远程引用，但本地 13 个分支仍保留。bundle 中含完整旧历史 |
| 第三方个人信息曾公开 | 🟡 中 | 当前版本已脱敏；若曾被抓取/缓存则无法回收 |
| 分支无保护 | 🟡 中 | 误 force push 或误删分支的风险仍在 |
| 本地 `dist/` 含会话 token | 🟡 中 | 未进 Git，但留在本机 |

---

## 13. 恢复方式

### 13.1 工作区文件级恢复

```powershell
# 恢复 P0 修改前的 22 个文件
robocopy "F:\Between-Us-backup-20261203-governance\p0-before-fix" "F:\Between-Us" /E /XC /XN /XO

# 恢复 .gitconfig
Copy-Item "F:\Between-Us-backup-20261203-governance\gitconfig.before" "$env:USERPROFILE\.gitconfig" -Force
```

### 13.2 Git 级回滚（撤销治理提交）

```powershell
# ⚠️ 会重写历史，需 force push —— 本次任务禁止，仅作应急说明
git reset --soft 36aa340f80520d3bbcb7764987a04e85d4641f7d
```

更安全的做法：新建 revert 提交

```powershell
git revert --no-commit e43f4dff8096b3ebb6e159bdd574898bbc895970
git commit -m "revert: undo governance commit"
git push github HEAD:refs/heads/ui23/premium-redesign
```

### 13.3 在途开发工作恢复

```powershell
# 5 个修改文件
git apply "F:\Between-Us-backup-20261203-governance\unstaged-20261203.patch"
# 未跟踪文件（9 项，18 MB）
Copy-Item "F:\Between-Us-backup-20261203-governance\untracked\*" "F:\Between-Us\" -Recurse
```

### 13.4 完整旧历史恢复

```powershell
git clone F:\Between-Us-backup-20261202\repo-all.bundle restored-repo
# 含 326 个旧提交、全部旧分支、4 个已删除的 Tag
```

### 13.5 GitHub 设置回滚

```bash
gh api -X DELETE repos/xshuo-dev/shuoyueji/vulnerability-alerts
gh api -X DELETE repos/xshuo-dev/shuoyueji/automated-security-fixes
gh api -X PATCH repos/xshuo-dev/shuoyueji \
  -f 'security_and_analysis[secret_scanning][status]=disabled'
```

---

## 14. 备份清单

| 位置 | 内容 |
|---|---|
| `F:\Between-Us-backup-20261202\` | 重构前 `.git`(1.58G)、bundle(519M)、tar(559M)、manifest |
| `F:\Between-Us-backup-20261203-governance\p0-before-fix\` | P0 修改前 22 个文件 |
| `...\p0-scan\findings.json` | P0 扫描原始结果（121 条） |
| `...\unstaged-20261203.patch` | 在途改动 patch |
| `...\untracked\` | 9 项未跟踪文件 |
| `...\gitconfig.before` | 凭据配置修改前 |
| `...\reports\` | 本轮全部治理报告副本 |
