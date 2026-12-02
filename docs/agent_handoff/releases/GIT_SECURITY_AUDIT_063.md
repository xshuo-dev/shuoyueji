# v0.6.3 Git 安全审计报告（GIT_SECURITY_AUDIT_063）

仓库：`F:\Between-Us`　分支：`master`　审计前 HEAD：`e7ca7da`
审计时间：2026-11-02
结论：**无真实密钥被暂存或提交；提交后新增标签 `v0.6.3`；4 项无关内容与 `docs/design_kit/` 刻意留在工作区待确认。**

---

## 1. 审计前工作区状态

| 项目 | 值 |
| --- | --- |
| 分支 | `master` |
| HEAD | `e7ca7da release(d1): deliver 0.3.7 candidate…` |
| 变更总数 | **170 项**（122 `??` 未跟踪 + 42 `M` 已修改 + 6 删除计入 42 内） |
| 暂存区 | 空 |
| worktree | 主工作区 + `F:/Between-Us/dist/verify_rt`（detached，prunable）+ `F:/Between-Us-OpenCode [agent/opencode]`，均未改动 |
| 远端 | 未推送、未改写历史 |

## 2. 恢复点（Phase 1）

目录：`F:\Between-Us-Backups\pre-063-20261102T132350Z`（仅当前用户可访问，`icacls /inheritance:r /grant:r <user>:(OI)(CI)F`）

| 文件 | 大小 / 说明 |
| --- | --- |
| `status.txt` | 完整 `git status --porcelain` |
| `status-counts.txt` | 分类计数（122/42/0） |
| `stash-sha.txt` | `git stash create` 对象 `68f2fda3d62f147f3a99bc5df22d2cca6c1b3da1`（不改动工作区） |
| `tracked-changes.patch` | 174,782 B，全部已跟踪修改的 diff |
| `untracked-files.txt` | 170 条未跟踪路径清单 |
| `untracked-source.tar.gz` | 79,643,147 B / 170 entries，未跟踪文件原样打包 |
| `git-metadata.tar.gz` | 40,653 B / 17 entries（HEAD、refs、index） |
| `acl.txt` | 恢复点目录权限快照 |

`git stash create` 产生的对象仍可从该 SHA 恢复；**未执行 `git stash`/`reset`/`clean`/`checkout`**。

## 3. 变更分类（A–H）

| 类别 | 含义 | 数量 | 处理 |
| --- | --- | --- | --- |
| A | 产品源码（`lib/**`） | 83 | 提交 |
| B | 测试与工具（`test/**`、`tool/**`、`tools/**`） | 42 | 提交 |
| C | 迁移与构建配置（`pubspec.yaml`、`pubspec.lock`、`supabase/migrations/20261027120000/…v031`、`20261028120000/…v032`、`20261029000000/…v033`） | 5 | 提交（迁移仅为文件入库，**未执行任何生产迁移**） |
| D | 文档与证据（`docs/agent_handoff/**`） | 35 | 提交 |
| G | 临时文件（`.dsh-ops-update-*.lock`） | 1 | 加入 `.gitignore`，不提交 |
| H | 归属待确认 | 4 | **不提交**，见 §7 |

分类产物：`F:\Between-Us-QA-V2-Work\release\git-audit-063.json`。

## 4. 敏感材料检查

### 4.1 已跟踪文件与暂存候选

| 检查项 | 结果 |
| --- | --- |
| `git ls-files` 中的 `.env` / `.env.*` | 0 命中 |
| `*.jks` / `*.keystore` / `key.properties` | 0 命中 |
| `*.pem` / `*.p12` / `*.pfx` | 0 命中 |
| `*.apk` / `*.aab` | 0 命中（`dist/` 已忽略） |
| `*.syjbackup` / 备份 / 导出样本 | 0 命中（新增忽略规则） |

签名相关落点均在仓库外：`F:/between-us-keystore/between-us-release.jks`；`android/key.properties`（176 B，含 `storePassword/keyPassword/keyAlias/storeFile`）被 `android/.gitignore:12` 忽略，从未入库。

### 4.2 暂存内容的关键字扫描

对 `git diff --cached` 全文匹配 `service_role`、`sb_secret_`、`eyJhbGciOi`、`BEGIN (RSA|EC)? PRIVATE KEY`、`storePassword`、`keyPassword`、`SUPABASE_DB_PASSWORD`、`postgres://user:pass@`：

- 命中项**全部是文档/迁移正文中的说明性文字**（例如「撤销 authenticated 直接执行，收敛到 `service_role`」「anon / service_role key 取自 `supabase status`」）。
- **未命中任何真实密钥值、连接串口令、JWT 片段。**

### 4.3 二进制与体积

暂存 126 个文件 / 26,110 插入 / 272 删除 / **12.8 MiB**。最大文件为设计参考截图（2.1 MiB）—— 只出现在已排除的 `docs/design_kit/` 之外的历史证据目录中，均为既有文档资产。

## 5. `.gitignore` 增补

```
*.syjbackup
*.syjbackup.part
exports/
backups/
.export-sample*/
*.dump
*.sql.gz
qa-artifacts/
.dsh-ops-update-*.lock
.agent-backup/
```

逐条 `git check-ignore -v` 验证生效。**未**粗暴忽略 `lib/`、`test/`、`tools/`、`docs/`。

## 6. 提交与标签

| 项目 | 值 |
| --- | --- |
| 提交 1 | `d0f315bde9fa7c6586d9cba6cb2895f1858adfa8` — `feat(0.6.3): encrypted private backups, restore closure and repo hygiene` |
| 提交 2 | `3adf4971c6ae00bb6f37ca5cf05eec78d2efbb14` — `chore(0.6.3): mark crypto and pointycastle as direct dependencies` |
| 标签 | `v0.6.3`（annotated，固定在发布提交 `3adf497`；不含紧随其后的纯文档提交） |
| 暂存方式 | 显式 `git add -- <100+ 条路径>`，**未使用 `git add .`** |
| 推送 | 未推送（按任务要求不推远端） |

标签注释包含：算法与 KDF 参数、门禁数字、APK SHA-256、`RELEASE PARTIAL` 声明。

## 7. 未提交内容（待确认清单）

| 路径 | 分类 | 原因 |
| --- | --- | --- |
| `ShuoYueJi_A1_Codex_Kit/` | H | 外部工具包，归属不明 |
| `assets/icons/app_icon_couple_v2.png` | H | 图标替换素材，未见对应改动任务 |
| `whale-pet-official-balance.patch` | H | 补丁文件，来源不明 |
| `.agent-backup/` | H/G | 本地代理备份，已加入忽略但文件仍在工作区 |
| `docs/design_kit/` | 排除 | 属另一设计工作流的参考稿（含 4 张 2.1 MiB 截图），本次不并入 0.6.3 提交 |

提交后 `git status --porcelain` 仅剩上述 4 项未跟踪，**无 `M`**。

## 8. 历史密钥风险

对现有历史执行 `git log -p` 的关键字扫描只在文档正文中出现说明性文字，**未发现被提交过的真实密钥**。因此本次不改写历史、不轮换凭据。

若后续发现历史中确有密钥：改为记录风险 + 给出轮换方案（Supabase 控制台轮换 anon/service key、重新生成 keystore 影子副本），**不使用 `filter-repo` 等改写历史的操作**。
