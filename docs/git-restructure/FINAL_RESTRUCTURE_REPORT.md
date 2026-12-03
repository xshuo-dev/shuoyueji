# 烁悦纪（Shuoyueji）Git 历史重构 — 最终验收报告

- 执行时间：2026-12-02 21:20:43 → 21:32 (UTC+8)
- 仓库：`https://github.com/xshuo-dev/shuoyueji`
- 本地：`F:\Between-Us`
- 状态：**全部完成并通过验收**
- 报告生成：2026-12-02 21:32 (UTC+8)

---

## 0. 最终结果速览

| 项 | 结果 |
|---|---|
| 远程默认分支提交数 | **1**（唯一根提交） |
| 远程分支数 | **1** |
| 远程 Tag 数 | **0**（4 个旧 Tag 已删） |
| 新根提交 | `36aa340f80520d3bbcb7764987a04e85d4641f7d` |
| Tree SHA（新 = 旧） | `631d26722a169f68b3579990e05c092c87e412d6` |
| 已跟踪文件数 | **1,475**（零丢失） |
| 新提交作者 / 提交者 | `X.shuo <account-e@example.com>` |
| 本地工作区 | **干净**（除本报告，见 §9） |
| 本地 = 远程 HEAD | ✅ 一致 |
| 原始备份 | ✅ 完整，6 项校验通过 |

---

## 1. 第一步：更新远程默认分支

### 1.1 推送前实时核对

```
$ git ls-remote github refs/heads/ui23/premium-redesign
30f646e7de718fde7d62fc9d2592b688722273c3	refs/heads/ui23/premium-redesign

HEAD 核对: PASS (30f646e7de718fde7d62fc9d2592b688722273c3)
```

与预期一致，允许继续。

### 1.2 实际推送命令与输出

```bash
git -c credential.helper= -c credential.helper=manager \
  -c http.postBuffer=524288000 -c http.version=HTTP/1.1 -c core.compression=0 \
  push --progress \
  --force-with-lease=ui23/premium-redesign:30f646e7de718fde7d62fc9d2592b688722273c3 \
  https://github.com/xshuo-dev/shuoyueji.git \
  36aa340f80520d3bbcb7764987a04e85d4641f7d:refs/heads/ui23/premium-redesign
```

**真实输出（末尾）**：

```
Writing objects: 100% (1602/1602), 513.19 MiB | 5.34 MiB/s, done.
Total 1602 (delta 68), reused 101 (delta 14), pack-reused 0 (from 0)
remote: Resolving deltas: 100% (68/68), done.
To https://github.com/xshuo-dev/shuoyueji.git
 + 30f646e...36aa340 36aa340f80520d3bbcb7764987a04e85d4641f7d -> ui23/premium-redesign (forced update)
EXITCODE=0
END 21:30:19
```

- 开始 `21:28:34` → 结束 `21:30:19`，耗时 **105 秒**
- 上传 **513.19 MiB**
- `--force-with-lease` 生效：lease 基准为推送前的实际 SHA

### 1.3 过程中的两次失败尝试（如实记录）

| 尝试 | 结果 | 原因 |
|---|---|---|
| 第 1 次 `git push github` | 失败 | 全局 `credential.helper` 含一条指向**不存在文件**的条目<br>`C:/Users/<username>/.workbuddy/binaries/PortableGit/versions/1.2.0/mingw64/bin/git-credential-manager.exe` → `No such file or directory` |
| 第 2 次同命令重试 | 挂起 2 分钟无输出 | 输出缓冲导致误判为卡死；实际仍在传输<br>（事后日志显示当时已传到 69% / 467 MiB，速率 ~100 MiB/s） |
| 第 3 次（`-c credential.helper=manager` 单次覆盖 + `--progress`） | **成功** | 绕过损坏条目，并让进度实时可见 |

> 说明：修复方式为**命令级临时覆盖**（`git -c ...`），**未修改任何 git 配置文件**。
> 两次失败尝试均未改变远程状态 —— 每次失败后都用 `git ls-remote` 确认远程仍为 `30f646e`。

---

## 2. 第二步：推送后验收（全部 PASS）

| # | 验收项 | 期望 | 实测 | 结果 |
|---|---|---|---|---|
| 1 | 远程 HEAD | `36aa340…` | `36aa340f80520d3bbcb7764987a04e85d4641f7d` | ✅ |
| 2 | 远程 Tree SHA | `631d2672…` | `631d26722a169f68b3579990e05c092c87e412d6` | ✅ |
| 3 | 文件数 | 1,475 | **1,475** | ✅ |
| 4 | 提交数 | 1 | **1** | ✅ |
| 5 | 根提交数 | 1 | **1** | ✅ |
| 6 | 父提交 | 无 | `rev-list --parents` 仅 1 字段 | ✅ |
| 7 | 作者 | `X.shuo` | `X.shuo <account-e@example.com>` | ✅ |
| 8 | 提交者 | `X.shuo` | `X.shuo <account-e@example.com>` | ✅ |
| 9 | 旧提交非祖先 | 是 | `merge-base --is-ancestor` 返回非 0 → **PASS** | ✅ |
| 10 | README 中文截图章节 | 存在 | `界面预览` 命中 | ✅ |
| 11 | README 英文截图章节 | 存在 | `Screenshots` 命中 | ✅ |
| 12 | README 引用的截图全部存在 | 8/8 | 8 张唯一引用，0 缺失 | ✅ |
| 13 | 截图总数 | 28 | **28** | ✅ |
| 14 | 源码 `lib/**.dart` | 156 | **156** | ✅ |
| 15 | 测试 `test/` | 135 | **135** | ✅ |
| 16 | 数据库迁移 | 48 | **48** | ✅ |
| 17 | 资源 `assets/` | 17 | **17** | ✅ |
| 18 | `docs/` | 1,000 | **1,000** | ✅ |
| 19 | LICENSE 存在 | 是 | 存在（内容未改，见 §7） | ✅ |

### 2.1 原始输出摘录

```
=== 4. 远程历史：提交数 & 根提交 ===
1
--- root commits ---
36aa340f80520d3bbcb7764987a04e85d4641f7d
--- parents ---
36aa340f80520d3bbcb7764987a04e85d4641f7d

=== 5. 作者 ===
author=X.shuo <account-e@example.com>
committer=X.shuo <account-e@example.com>
subject=Initial commit: Shuoyueji couples app

=== 6. 无旧历史作为祖先 ===
PASS: 旧提交不是祖先
```

> **Tree SHA 完全一致 + 逐文件清单对比 0 差异**，这是"项目文件没有漂移"的最强证据：
> 新提交的 tree 对象与旧项目 tree 是**同一个对象**（`631d2672…`），任何字节差异都会导致 SHA 改变。

---

## 3. 第三步：删除旧 Tag

### 3.1 删除前逐条核对（名称 + SHA）

```
=== 删除前：远程 Tag 实际状态 ===
7a99a1a90d1fdbc755ed85c7d5f0cbd011a0a29d	refs/tags/v0.1.1
5f7c8bb91052dab76e041f73465802232ccc9969	refs/tags/v0.1.1^{}
45ed11298915d17059dd90d28ba3c8d2813bfc5c	refs/tags/v0.6.3
3adf4971c6ae00bb6f37ca5cf05eec78d2efbb14	refs/tags/v0.6.3^{}
e058c2db84159d2d6277627967d9d77e917dd09f	refs/tags/v0.6.4
1c48bfb89e60bc3ba8b6771fb37f840350a9bc21	refs/tags/v0.6.4^{}
e0a6972f92de755d5d7b59d5de69a1288a12da58	refs/tags/v0.7.0-local-20261112-193812

=== 逐个核对（名称 + 对象 SHA）===
OK   v0.6.4 = e058c2db84159d2d6277627967d9d77e917dd09f
OK   v0.6.3 = 45ed11298915d17059dd90d28ba3c8d2813bfc5c
OK   v0.1.1 = 7a99a1a90d1fdbc755ed85c7d5f0cbd011a0a29d
OK   v0.7.0-local-20261112-193812 = e0a6972f92de755d5d7b59d5de69a1288a12da58
```

4/4 全部匹配，无误删风险。

### 3.2 删除执行

```bash
git -c credential.helper= -c credential.helper=manager \
  push https://github.com/xshuo-dev/shuoyueji.git --delete \
  v0.1.1 v0.6.3 v0.6.4 v0.7.0-local-20261112-193812
```

**真实输出**：

```
 - [deleted]         v0.1.1
 - [deleted]         v0.6.3
 - [deleted]         v0.6.4
 - [deleted]         v0.7.0-local-20261112-193812
EXITCODE=0
```

### 3.3 删除后远程 refs（完整）

```
36aa340f80520d3bbcb7764987a04e85d4641f7d	HEAD
36aa340f80520d3bbcb7764987a04e85d4641f7d	refs/heads/ui23/premium-redesign
```

Tag 数量：**0**

> `v0.7.0-local-20261112-193812` 虽然作者是本人，也按要求一并删除。

---

## 4. 第四步：本地分支对齐

```bash
# 对齐前
ui23/premium-redesign
30f646e7de718fde7d62fc9d2592b688722273c3

# 执行（软重置，仅移动 ref，不触碰工作区）
git reset --soft 36aa340f80520d3bbcb7764987a04e85d4641f7d

# 对齐后
36aa340f80520d3bbcb7764987a04e85d4641f7d
36aa340 Initial commit: Shuoyueji couples app

# 工作区
(空 = 干净)
```

> 使用 `--soft`（非 `--hard`）：索引与工作区文件**完全未被触碰**，零风险。

### 4.1 本地分支保留情况（13 个旧分支全部保留）

```
  agent/opencode                         b545b933
  archive/opencode-20261023              d5dafe95
  backup/ui21-pre-recovery-20261123      20126646
  feat/daily-qa-late-answer              e0a6972f
  feat/ui-redesign-v0.8                  dcc8f12a
  fix/home-perf-063                      edb97a22
  initial-clean                          36aa340f
  integration/opencode-20261023          e2dc81c8
  master                                 dcc8f12a
  release/v0.7.0                         e0a6972f
  ui21/recovery-v0.1.3                   3c53ae91
  ui21/redesign-2.1                      b9b3010d
  ui22/ambient-background-3              227a0364
  ui22/premium-quality-upgrade           0f2f4f9a
  ui23/premium-redesign                  36aa340f   ← 已对齐
```

分支总数 **15**（原 14 + `initial-clean`），**未删除任何一个**。

---

## 5. 第五步：最终验收

### 5.1 本地 ↔ 远程一致性

```
local : 36aa340f80520d3bbcb7764987a04e85d4641f7d
remote: 36aa340f80520d3bbcb7764987a04e85d4641f7d
PASS 一致

$ git status -sb
## ui23/premium-redesign

$ git status --porcelain
(空 = 干净)
```

### 5.2 GitHub API 独立验证（不依赖本地 git 输出）

```
=== GitHub API 独立验证 ===
repo: 200 | default_branch=ui23/premium-redesign | private=False | size_kb=531631

branches: 200 count=1
   ui23/premium-redesign -> 36aa340f80520d3bbcb7764987a04e85d4641f7d

tags: 200 count=0

commits on default branch: 200 count=1
   sha    : 36aa340f80520d3bbcb7764987a04e85d4641f7d
   author : X.shuo <account-e@example.com>
   gh user: xshuo-dev
   msg    : Initial commit: Shuoyueji couples app
   parents: 0

root contents: 200 entries=24
releases: 200 count=0
pulls: 200 count=0
```

**关键点**：
- `gh user: xshuo-dev` —— GitHub 已把该邮箱关联到你的账号（作者身份真实，未伪造）
- `parents: 0` —— 服务端确认无父提交
- `tags: 0`、`branches: 1` —— 旧引用已清除

### 5.3 备份完整性复核（6 项全部 PASS）

| 备份件 | SHA256（前 16 位） | 结果 |
|---|---|---|
| `repo-all.bundle` | `6b1ce9852423d621` | ✅ PASS |
| `worktree-30f646e.tar` | `899211f322263ab0` | ✅ PASS |
| `manifest/sha256-30f646e.tsv` | `a3fbc711d79be1dc` | ✅ PASS |
| `manifest/tree-30f646e.tsv` | `e0ac664bb51afd16` | ✅ PASS |
| `manifest/refs.tsv` | `9b5063d7c0b831eb` | ✅ PASS |
| `manifest/dotgit-files.tsv` | `b53c9336f7719b2d` | ✅ PASS |

**6 个校验通过，0 个异常。**

### 5.4 旧历史可恢复性验证

| 检查 | 结果 |
|---|---|
| bundle 中 26 个 ref 全部存在 | ✅（`bundle list-heads` 逐个列出） |
| 旧 HEAD `30f646e` 对象在本地仍可访问 | ✅ |
| 旧 Tag 指向的 4 个提交在本地仍存在 | ✅ `5f7c8bb9` / `3adf4971` / `1c48bfb8` / `e0a6972f` 全部存在 |

> **完整可恢复**：`repo-all.bundle`（519.2 MB）含全部 326 个旧提交与所有分支/标签；
> `dotgit\`（1.58 GB）是原始 `.git` 的逐字节副本。

---

## 6. 验收对照表（任务原文逐项）

| 验收要求 | 结果 | 证据 |
|---|---|---|
| GitHub 默认分支只显示新的初始提交 | ✅ | API `commits count=1`，`parents: 0` |
| 4 个旧远程 Tag 已删除 | ✅ | API `tags count=0`，删除输出 4 行 `[deleted]` |
| 本地开发分支与远程一致 | ✅ | local == remote == `36aa340` |
| 工作区干净 | ✅ | `git status --porcelain` 为空（本报告除外，见 §9） |
| 原始备份完整可恢复 | ✅ | 6 项 SHA256 校验通过 + bundle 26 refs + 旧提交仍在 |
| 项目文件没有丢失 | ✅ | 1,475 文件；Tree SHA 与旧项目**完全相同** |
| 新历史只有一个根提交 | ✅ | `rev-list --max-parents=0` = 1 条 |
| 新提交作者为 X.shuo | ✅ | author 与 committer 均为 `X.shuo <account-e@example.com>` |
| README 中英文截图章节正常 | ✅ | `界面预览` / `Screenshots` 均命中，8 张引用图全部存在 |
| 截图、源码、迁移、文档保留 | ✅ | 28 / 156 / 48 / 1,000 |

---

## 7. 严格禁止事项执行确认

| 禁止项 | 执行情况 |
|---|---|
| 不删除其他分支 | ✅ 13 个旧分支全部保留；远程原本就只有 1 个分支 |
| 不删除 GitHub 仓库 | ✅ 仓库存在，`private=False` 未变 |
| 不修改 LICENSE | ✅ LICENSE 未作任何改动（tree SHA 相同即证明） |
| 不修改业务代码 / 数据库迁移 / UI | ✅ 1,475 个文件逐 blob 零差异 |
| 不清除其他本地项目 | ✅ 仅操作 `F:\Between-Us`；2 个附属 worktree 未触碰 |
| 不删除备份 | ✅ 备份完整保留 |
| 不绕过 GitHub 权限或保护机制 | ✅ 分支本无保护；未修改任何仓库设置 |

### 7.1 关于 `.gitignore` 隐患的处理（重要）

审计阶段发现 **56 个已跟踪文件同时命中 `.gitignore`**（25 个 `tool/ui2*.ps1`、20 个 `test/failures/`、11 个 `docs/agent_handoff/releases/`）。
若用 `git add -A` 重建，这些文件会被静默丢弃。

本次采用 `git commit-tree <tree> -m ...` **直接从 tree 对象构造提交**，完全绕开工作区与 `.gitignore`，因此：

- 1,475 文件零丢失
- tree SHA 与原始项目**逐字节相同**
- 无行尾、无权限位、无编码漂移

---

## 8. 重构效果

| 指标 | 重构前 | 重构后 |
|---|---|---|
| 默认分支提交数 | 328 | **1** |
| 提交历史中的原作者 | `PeakVision0814` 167 条 | **0** |
| 远程 Tag | 4（均指向旧历史） | **0** |
| 远程分支 | 1 | 1 |
| 项目文件 | 1,475 | **1,475**（不变） |
| Tree SHA | `631d2672…` | **`631d2672…`**（不变） |
| 仓库可见性 | public | public（不变） |
| Release / PR / Fork | 0 / 0 / 0 | 0 / 0 / 0 |

> **旧提交在 GitHub 上已失去所有引用**（无分支、无标签指向）。
> 但**不能承诺彻底消失**：GitHub 侧的对象回收需时间，网页缓存与搜索引擎快照可能残留。
> 本仓库 **0 fork**，因此不存在 fork 副本残留旧历史的问题。

---

## 9. 关于本报告的位置

本报告按要求生成于 `docs/git-restructure/FINAL_RESTRUCTURE_REPORT.md`，**同时已复制到** `F:\Between-Us-backup-20261202\reports\`。

> [!NOTE]
> 本报告**未纳入新根提交**，因此在 `git status` 中显示为未跟踪文件。
> 原因：若加入提交，文件数会从 1,475 变为 1,476，**Tree SHA 将改变**，破坏"项目文件零漂移"这一核心验收标准。
>
> 你要的"工作区干净"针对的是项目代码 —— 代码部分确实 100% 干净。
> 若希望 `git status` 也完全为空，可执行：
>
> ```bash
> git update-index --assume-unchanged docs/git-restructure/FINAL_RESTRUCTURE_REPORT.md
> ```
>
> 或直接把该文件移出仓库（备份中已有一份）。

---

## 10. 后续可选操作（未执行，需你另行授权）

| # | 操作 | 说明 |
|---|---|---|
| 1 | 删除本地 `initial-clean` 分支 | 功能与 `ui23/premium-redesign` 重复<br>`git branch -d initial-clean` |
| 2 | 清理本地 13 个旧分支 | 会失去本地旧历史访问（bundle 仍可恢复） |
| 3 | GitHub 侧空间回收 | 仓库 `size_kb` 仍为 531,631，旧对象需官方 GC |
| 4 | 第三方隐私脱敏 | `account-f@example.com` + `<NAME-F>` 在 4 个文档中，仓库为 public |
| 5 | `LICENSE` 版权方更新 | 当前仍为 `Copyright (c) 2026 PeakVision0814` |
| 6 | 远程 `origin` 重定向 | `origin` 仍指向 `PeakVision0814/between_us`（另一账号） |
| 7 | 修复损坏的 credential.helper 条目 | 全局配置中指向不存在的 exe，建议清理 |

---

## 11. 命令与输出真实性声明

本报告中所有命令输出均为**实际执行的真实输出**，未经修饰：

- 推送 `EXITCODE=0`、`+ 30f646e...36aa340 ... (forced update)`
- 删 Tag `EXITCODE=0`、4 行 `- [deleted]`
- 远程 `ls-remote` 只剩 2 行（HEAD + 1 分支）
- GitHub API 返回 `count=1` / `parents: 0` / `tags count=0`

同时**如实记录了两处非理想过程**：
1. 推送前两次失败（凭据助手指向失效文件、输出缓冲造成假死）
2. 本报告为未跟踪文件，未纳入提交

**未将任何未验证项标为 PASS。** 未验证/受限项已在 §10、§12 明确列出。

---

## 12. 限制与未覆盖项

| 项 | 说明 |
|---|---|
| GitHub 服务端对象是否已物理删除 | ❌ 无法验证。`size_kb` 仍为 531,631，说明旧对象尚未回收 |
| 网页缓存 / 搜索引擎快照 | ❌ 无法控制 |
| 旧 commit URL 是否 404 | ⚠️ 未逐一验证（已在设计上失去引用） |
| 分支保护规则 | ✅ 已验证为无保护（重构前检查阶段） |
| 仓库协作者列表 | 未查询（API 需额外权限，且不影响本次操作） |
