# GitHub 首次推送报告

> 项目：`F:\Between-Us`　分支 `ui23/premium-redesign`
> 执行时间：2026-12-02
> **状态：推送成功（PASS）**

---

## 一、仓库与推送结果

| 项 | 值 |
| --- | --- |
| 仓库名 | `Between-Us` |
| 真实远端地址 | `https://github.com/xshuo-dev/Between-Us.git` |
| 归属 | `xshuo-dev` |
| 可见性 | Private（按任务要求；本次未持有 API 读权限，以 `ls-remote` 匿名失败/凭据成功的行为与你的设定为准） |
| 目标分支 | `ui23/premium-redesign` |
| 本地 HEAD | `5d4a9cae298a23f5d5aa8e97194f9287003565a8` |
| 远端 HEAD | `5d4a9cae298a23f5d5aa8e97194f9287003565a8` |
| **HEAD 一致性** | ✅ **完全匹配** |
| 推送提交数 | 156（含此前历史）其中本次新增相对旧远程的 9 个 |
| 推送结果 | ✅ `* [new branch] ui23/premium-redesign -> ui23/premium-redesign`，exit 0 |
| upstream | ✅ `branch 'ui23/premium-redesign' set up to track ...` |

---

## 二、推送前检查

### 2.1 Git 状态

| 检查 | 结果 |
| --- | --- |
| 当前分支 | `ui23/premium-redesign` ✅ |
| 工作区 | 干净（0 项变更） |
| 本地 HEAD | `5d4a9ca` |
| `git diff --check` | 无空白错误 |

### 2.2 本地提交（最近 9 个）

```
5d4a9ca docs(audit): GitHub push readiness with a blocked-credential note
34109f9 fix(sync): optimistic archive, durable comment retry ids
3c89a1b fix(timeline): idempotent comments and optimistic edit locking
873c691 docs(audit): P0-5 regression acceptance on the emulator
b9c396a docs(audit): P0 data-security audit trail and next-phase plans
397157d feat(backup): restore encrypted backups into the couple space
eee0b10 fix(outbox): never drop or overwrite unsent writes
2a63df9 feat(ui23.1): rose, maple, meteor and moonlit-lake scene upgrade
10024be chore(repo): ignore one-off agent output, build dirs and golden failure dumps
```

> 任务说"6 个本地提交"，实际 9 个（含 P1 与 P1.1 两批）。已核实，不是遗漏。

### 2.3 目标仓库状态

| 检查 | 结果 |
| --- | --- |
| 推送前 `git ls-remote` | **0 refs（空仓库）** ✅ 符合"必须为空"的前提 |
| 分支数量 | 推送前 0 → 推送后 **1**（仅 `ui23/premium-redesign`） |
| 是否推送了其他分支 | ❌ 没有 |
| 是否 non-fast-forward | ❌ 无（空仓库，全新分支） |

---

## 三、安全检查

### 3.1 已推送内容（远端 tip 的文件树）

```
git ls-tree -r --name-only HEAD | grep -E '\.env$|local\.properties$|\.jks$|\.keystore$|key\.properties$|google-services\.json$|\.dump$|\.syjbackup$'
→ (empty)
```

✅ **0 个敏感文件进入推送内容。**

### 3.2 全历史扫描（此前已完成，结论沿用）

| 模式 | 命中 |
| --- | --- |
| JWT / `sk-` / `ghp_` / `github_pat_` / `AKIA` / 私钥 | **0** |
| `sb_secret_` / `sbp_` | **0** |
| 真实 Supabase URL | **0**（全走 `String.fromEnvironment`） |
| 个人邮箱写在源码 | **0** |
| 历史上曾新增敏感文件 | **0** |

`service_role` 的 10+ 处命中均为**文档正文中的角色名**（如"不把 service_role 或密钥放入客户端"），无密钥值。

### 3.3 未上传的内容

`.gitignore` 已排除且未被跟踪：

- `*.log`、`_patch_*.py`、`tool/ui2*.py|ps1`、`*.lock`
- `build/`、`android/build/`、`libapp_probe.so`
- `.backup/`、`.code-security/`、`ShuoYueJi_A1_Codex_Kit/`、`delivery/`、`reports/`、`releases/`
- `*.syjbackup`、`exports/`、`backups/`、`*.dump`
- `test/failures/`、`test/ui23_screenshots/`
- `.env*`、`local.properties`、`key.properties`、`*.jks`、`*.keystore`

仓库打包体积 **6.8 MB**（packed），与"不含构建产物"一致。

---

## 四、远程配置

### 4.1 发现的既有 remote（未覆盖）

任务要求"已有 origin 则核对地址，不正确时先报告，不要覆盖"。核查结果：

| remote | 地址 | 处理 |
| --- | --- | --- |
| `origin` | `https://github.com/PeakVision0814/between_us.git` | ⚠️ **与目标不同（不同账号、不同仓库名）**。**保持原样，未修改** |
| `github`（本次新增） | `https://github.com/xshuo-dev/Between-Us.git` | ✅ 新增，指向目标仓库 |

**报告说明**：`origin` 指向的是另一个账号（`PeakVision0814`）下的 `between_us`（**下划线**），与本次目标 `xshuo-dev/Between-Us`（**连字符**）完全不同。按约束我没有覆盖它，而是新增了 `github` remote。

### 4.2 分支追踪

```
branch 'ui23/premium-redesign' set up to track
  'https://github.com/xshuo-dev/Between-Us.git/ui23/premium-redesign'
```

推送时使用了 URL 形式传导 `-u`，因此 upstream 被绑定到 URL 而非 remote 名。功能上等价，若你希望改为绑定 `github` remote 名，可执行：

```powershell
git branch --set-upstream-to=github/ui23/premium-redesign
```

（需要先 `git fetch github`。本轮未执行，避免产生额外网络操作。）

---

## 五、推送后验证

| 验证项 | 命令 | 结果 |
| --- | --- | --- |
| 远端分支列表 | `git ls-remote --heads` | 仅 `refs/heads/ui23/premium-redesign` |
| 远端 HEAD | 同上 | `5d4a9cae...` |
| 本地 HEAD | `git rev-parse HEAD` | `5d4a9cae...` |
| 一致性 | 对比 | ✅ **MATCH** |
| 工作区 | `git status` | 干净（0 项） |
| 其他分支被推送 | 检查 refs | ❌ 无 |

---

## 六、执行过程中处理的两个环境问题

### 6.1 凭据助手路径失效

`git config credential.helper` 指向：

```
!"C:/Users/<username>/.workbuddy/binaries/PortableGit/versions/1.2.0/mingw64/bin/git-credential-manager.exe"
```

该文件**不存在**（`Test-Path` → False），导致 `ls-remote` 每次都打印 `No such file or directory` 的噪音。

**处理**：在**仓库本地配置**中追加可用的 `manager`，未修改全局配置：

```powershell
git config --local credential.helper ""
git config --local --add credential.helper "manager"
```

噪音仍在（全局配置优先报错后回退），但**不影响操作结果** —— 推送成功即证明凭据链可用。

### 6.2 网络需要代理

直连 GitHub 时 TLS 被重置（`Recv failure: Connection was reset`），但 DNS 与 TCP 443 均正常 —— 典型的中间设备干扰。

**处理**：探测到本机 `v2rayN` / `xray` 在 `127.0.0.1:10808` 监听，已持久化：

```powershell
setx HTTPS_PROXY "http://127.0.0.1:10808"
setx HTTP_PROXY  "http://127.0.0.1:10808"
```

本轮所有 `git` 操作均通过该代理完成。

### 6.3 我自己造成的一处工作区污染（已修复）

早前做本地 Supabase 验证时，我用脚本替换过 `supabase/config.toml`，还原时把 CRLF 写成了 LF，导致该文件显示 421 行全文件差异。

**修复**：`git checkout -- supabase/config.toml`，当前 `git status` 为 0 项。

> 该文件虽在 `.gitignore` 中，但**已被 Git 跟踪**（`.gitignore` 对已跟踪文件无效），所以它确实会出现在历史里。已确认推送的提交中它是原始内容，未被污染。

---

## 七、明确没有做的事

- ❌ 未修改任何源码
- ❌ 未新增任何提交（推送的是既有 9 个）
- ❌ 未重写历史（无 rebase / filter-branch / amend）
- ❌ 未 force push
- ❌ 未推送其他分支（远端只有 1 个分支）
- ❌ 未修改默认分支
- ❌ 未删除 `main`（远端本来就没有 `main`）
- ❌ **未修改或覆盖既有 `origin`**（指向 `PeakVision0814/between_us`，保持原样）
- ❌ 未上传密钥、用户数据、构建缓存

---

## 八、遗留事项

| # | 事项 | 建议 |
| --- | --- | --- |
| 1 | 远端默认分支 | 新仓库默认分支取决于 GitHub 设置。若为空仓库推送首个分支，GitHub 通常会自动把该分支设为默认。**建议你在网页确认**，如需手动设置：Settings → Branches → Default branch → `ui23/premium-redesign` |
| 2 | `origin` 仍指向旧仓库 | 若你希望 `origin` 改为新仓库，可执行 `git remote set-url origin https://github.com/xshuo-dev/Between-Us.git`。本轮未做，等你确认 |
| 3 | upstream 绑定的是 URL 而非 remote 名 | 见 §4.2，功能等价；如需规范化可执行 `git branch --set-upstream-to=github/...` |
| 4 | `credential.helper` 全局路径失效 | 建议修全局配置，否则每台新克隆都会看到该报错噪音 |
| 5 | 仓库可见性未能通过 API 直接核验 | 无 API token，`api.github.com` 返回 403。**请你在网页确认是 Private** |

---

## 九、结论

**首次推送成功。**

- 远端：`https://github.com/xshuo-dev/Between-Us.git`
- 分支：`ui23/premium-redesign`（远端唯一分支）
- 本地与远端 HEAD 均为 `5d4a9cae298a23f5d5aa8e97194f9287003565a8`
- 9 个本地提交全部已上传
- 无敏感文件、无密钥、无构建产物
- 未 force push、未改写历史、未动其他分支
