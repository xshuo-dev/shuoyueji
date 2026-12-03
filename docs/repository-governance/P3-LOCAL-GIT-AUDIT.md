# P3 本地 Git 环境与分支治理审计

- 审计时间：2026-12-03 11:31–11:34 (UTC+8)
- 本地仓库：`F:\Between-Us`
- 基线 HEAD：`36aa340f80520d3bbcb7764987a04e85d4641f7d`

---

## 1. 本地分支审计

### 1.1 完整清单（15 个）

基线：`ui23/premium-redesign` = `36aa340`（新根提交）

| 分支 | SHA | Ahead | Behind | 独有提交 | 已合并 |
|---|---|---|---|---|---|
| `agent/opencode` | `b545b933` | 167 | 1 | **167** | NO |
| `archive/opencode-20261023` | `d5dafe95` | 175 | 1 | **175** | NO |
| `backup/ui21-pre-recovery-20261123` | `20126646` | 295 | 1 | **295** | NO |
| `feat/daily-qa-late-answer` | `e0a6972f` | 293 | 1 | **293** | NO |
| `feat/ui-redesign-v0.8` | `dcc8f12a` | 294 | 1 | **294** | NO |
| `fix/home-perf-063` | `edb97a22` | 288 | 1 | **288** | NO |
| `initial-clean` | `36aa340f` | 0 | 0 | 0 | **yes** |
| `integration/opencode-20261023` | `e2dc81c8` | 183 | 1 | **183** | NO |
| `master` | `dcc8f12a` | 294 | 1 | **294** | NO |
| `release/v0.7.0` | `e0a6972f` | 293 | 1 | **293** | NO |
| `ui21/recovery-v0.1.3` | `3c53ae91` | 194 | 1 | **194** | NO |
| `ui21/redesign-2.1` | `b9b3010d` | 299 | 1 | **299** | NO |
| `ui22/ambient-background-3` | `227a0364` | 300 | 1 | **300** | NO |
| `ui22/premium-quality-upgrade` | `0f2f4f9a` | 302 | 1 | **302** | NO |
| `ui23/premium-redesign` | `36aa340f` | 0 | 0 | 0 | **yes**（当前） |

### 1.2 关键判定

> [!IMPORTANT]
> **13 个旧分支全部含有独有提交（167–302 个），全部未合并到新根提交。**
>
> 原因：Git 历史重构建立了 orphan 根提交 `36aa340`，与旧历史 `30f646e` **没有共同祖先**。
> 因此所有旧分支相对新 HEAD 都表现为「unique > 0, NOT merged」——
> 不是分支有问题，而是它们本就属于另一条历史线。

### 1.3 删除候选评估

删除条件（任务要求，需**同时**满足）：

1. 与目标分支内容完全一致
2. 无独有提交
3. 无未保存工作
4. 备份已验证可恢复

| 分支 | 条件 1 | 条件 2 | 条件 3 | 结论 |
|---|---|---|---|---|
| `initial-clean` | ✅ 同为 `36aa340` | ✅ unique=0 | ✅ 无改动 | **可删（仅为重构时的临时别名）** |
| 其余 13 个 | ❌ | ❌ unique 167–302 | — | **必须保留** |

### 1.4 处理结果

**仅删除 `initial-clean`**（与 `ui23/premium-redesign` 完全同一提交，纯冗余）。

13 个旧分支**全部保留**：
- 它们是旧历史的唯一本地访问路径之一
- `master` / `release/*` 具有版本恢复价值
- `archive/*` / `backup/*` 具有实验留存价值

**未做批量删除。**

### 1.5 其他检查

| 项 | 结果 |
|---|---|
| 重复分支（指向同一 SHA） | `feat/ui-redesign-v0.8` 与 `master` 同为 `dcc8f12a`；`feat/daily-qa-late-answer` 与 `release/v0.7.0` 同为 `e0a6972f`。属于正常的分支别名，**保留** |
| 未推送的工作 | 当前分支工作区有在途改动（见 §3），已单独备份 |
| worktree | 3 个，见 §3.3 |

---

## 2. Git 凭据助手治理

### 2.1 修复前配置

```
$ git config --show-origin --get-all credential.helper

file:C:/Program Files/Git/etc/gitconfig      -> manager
file:C:/Users/<username>/.gitconfig               -> !"C:/Users/<username>/.workbuddy/binaries/PortableGit/versions/1.2.0/mingw64/bin/git-credential-manager.exe"
file:.git/config                             -> manager
```

### 2.2 问题定位

| 层级 | 值 | 文件是否存在 | 判定 |
|---|---|---|---|
| System | `manager` | — | ✅ 可用（走 Git 自带 GCM） |
| **Global** | `!"C:/Users/<username>/.workbuddy/binaries/PortableGit/versions/1.2.0/mingw64/bin/git-credential-manager.exe"` | **`False`** | ❌ **失效** |
| Local | `manager` | — | ✅ 可用 |

**失效原因**：该路径指向 `.workbuddy` 下 PortableGit 的旧版本 `1.2.0`，实际已不存在。

**实际报错**：

```
"C:/Users/<username>/.workbuddy/binaries/PortableGit/versions/1.2.0/mingw64/bin/git-credential-manager.exe" store:
line 1: C:/Users/<username>/.workbuddy/.../git-credential-manager.exe: No such file or directory
```

**影响**：`git push` 在 `store` 阶段报错并中止（本次重构过程中的两次推送失败即由此引起）。

### 2.3 可用的 GCM 位置

```
C:\Program Files\Git\mingw64\bin\git-credential-manager.exe   -> 存在 ✅
C:\Program Files\Git\mingw64\bin\git-credential-helper-selector.exe -> 存在
```

### 2.4 修复动作

先备份 `.gitconfig`：

```
F:\Between-Us-backup-20261203-governance\gitconfig.before  (307 bytes)
```

执行（**仅改 global，未动 system / local，未动 Windows 凭据管理器**）：

```bash
git config --global --replace-all credential.helper \
  '"C:/Program Files/Git/mingw64/bin/git-credential-manager.exe"'
```

### 2.5 修复后配置

```
$ git config --show-origin --get-all credential.helper

file:C:/Program Files/Git/etc/gitconfig  -> manager
file:C:/Users/<username>/.gitconfig           -> C:/Program Files/Git/mingw64/bin/git-credential-manager.exe
file:.git/config                         -> manager
```

### 2.6 认证验证

```
$ git credential fill   (protocol=https, host=github.com)
rc = 0
username = xushuo1229
password present = True
stderr = (空)
```

真实网络验证（**不再使用 `-c` 覆盖**）：

```
$ git ls-remote github refs/heads/ui23/premium-redesign
36aa340f80520d3bbcb7764987a04e85d4641f7d	refs/heads/ui23/premium-redesign
```

✅ **认证正常，无需再手工传 `-c credential.helper=manager`。**

### 2.7 未做的操作

| 操作 | 状态 | 原因 |
|---|---|---|
| 删除 Windows 凭据管理器中的条目 | **未做** | 任务禁止；且会导致需要重新登录 |
| 修改 system 级 `manager` | **未做** | 该条有效，无需改动 |
| 修改仓库级 `manager` | **未做** | 该条有效 |

---

## 3. 本地仓库状态

### 3.1 基本状态

| 项 | 值 | 判定 |
|---|---|---|
| 当前分支 | `ui23/premium-redesign` | ✅ |
| 本地 HEAD | `36aa340f80520d3bbcb7764987a04e85d4641f7d` | ✅ |
| 远程 HEAD | `36aa340f80520d3bbcb7764987a04e85d4641f7d` | ✅ **一致** |
| 异常锁文件 | **0 个** | ✅ |
| 残留 git 进程 | **0 个** | ✅ |

### 3.2 工作区：存在在途改动（已保护）

审计开始时发现 **15 项**未提交改动，属于 moonlake 场景升级的在途工作：

**已修改（5 个）**：

```
 M lib/shared/scenes/moonlit_lake_plate.dart          (+395/-78)
 M lib/shared/scenes/scene_art_assets.dart            (+11)
 M lib/shared/widgets/dreamy_scene_backdrop.dart      (+56)
 M test/goldens/moonlake/plate_dark.png               (Bin 651KB -> 836KB)
 M test/goldens/moonlake/plate_light.png              (Bin 691KB -> 879KB)
```

**未跟踪（10 项）**：

```
?? docs/ui-2.3/device/antigravity-4tabs/     (4 files, 5.8 MB)
?? docs/ui-2.3/device/moonlake-upgrade/      (7 files, 7.6 MB)
?? docs/ui-2.3/device/v4-plans/              (3 files, 1.0 MB)
?? docs/ui-2.3/device/session-resume-home.png  (1.85 MB)
?? docs/ui-2.3/device/session-resume-home2.png (1.84 MB)
?? lib/shared/scenes/moonlake_atmosphere.dart       (新建)
?? lib/shared/scenes/moonlit_lake_plate_v3.dart     (新建)
?? test/_v3_preview_test.dart                       (新建)
?? test/v3_preview/                          (2 files, 1.1 MB)
```

**处理**：全部已备份（见 §4），**未提交、未丢弃、未修改**。

> [!IMPORTANT]
> 这些是**你正在进行的工作**，不属于本次治理范围。
> 我全程未 `git add`、未 `git checkout`、未 `git stash`、未 `git clean` 它们。

### 3.3 worktree

| 路径 | HEAD | 分支 | 状态 |
|---|---|---|---|
| `F:/Between-Us` | `36aa340` | `ui23/premium-redesign` | 主工作区 |
| `F:/Between-Us-ui21-baseline` | `3c53ae9` | `ui21/recovery-v0.1.3` | 未触碰 |
| `F:/Between-Us/.backup/ambient211` | `b9b3010` | detached | 未触碰 |

---

## 4. 备份与恢复能力

### 4.1 原有备份（重构前建立，未改动）

| 文件 | 大小 | SHA256（前 16 位） | 状态 |
|---|---|---|---|
| `F:\Between-Us-backup-20261202\dotgit\` | 1.58 GB | `b53c9336f7719b2d` | ✅ 完好 |
| `...\repo-all.bundle` | 519.2 MB | `6b1ce9852423d621` | ✅ 完好 |
| `...\worktree-30f646e.tar` | 559.2 MB | `899211f322263ab0` | ✅ 完好 |

### 4.2 本次新增备份

| 内容 | 位置 |
|---|---|
| 在途改动 patch（54,814 B） | `F:\Between-Us-backup-20261203-governance\unstaged-20261203.patch` |
| 工作区状态快照 | `...\status-20261203.txt` |
| 修改前 HEAD | `...\HEAD-before.txt` |
| 未跟踪文件（9 项，18 MB） | `...\untracked\` |
| P0 修复前 22 个文件 | `...\p0-before-fix\` |
| `.gitconfig` 修改前 | `...\gitconfig.before` |

### 4.3 恢复能力验证

```
$ git bundle verify F:\Between-Us-backup-20261202\repo-all.bundle
The bundle contains these 26 refs
The bundle records a complete history.
F:/Between-Us-backup-20261202/repo-all.bundle is okay

$ git bundle list-heads <bundle>
30f646e7de718fde7d62fc9d2592b688722273c3 refs/heads/ui23/premium-redesign
30f646e7de718fde7d62fc9d2592b688722273c3 refs/remotes/github/ui23/premium-redesign
(... 共 26 个 ref)
```

✅ **完整旧历史（326 提交、全部旧分支、4 个旧 Tag）可从 bundle 恢复。**

### 4.4 恢复在途工作

```powershell
# 恢复 5 个已修改文件
cd F:\Between-Us
git apply "F:\Between-Us-backup-20261203-governance\unstaged-20261203.patch"

# 恢复 9 项未跟踪文件
Copy-Item "F:\Between-Us-backup-20261203-governance\untracked\*" . -Recurse
```

---

## 5. P3 验收

| 验收项 | 结果 |
|---|---|
| 本地分支清单已列出 | ✅ 15 个，含 ahead/behind/unique/merged 四维指标 |
| 删除分支的依据 | ✅ `initial-clean` 与目标分支同一提交、unique=0，纯冗余 |
| 未批量删除分支 | ✅ 仅删 1 个，13 个保留 |
| Git 凭据助手修复前后配置 | ✅ 见 §2.1 / §2.5 |
| GitHub 认证验证 | ✅ `git credential fill` rc=0，`ls-remote` 成功 |
| 本地与远程 HEAD 对比 | ✅ 完全一致 `36aa340f` |
| 备份恢复能力验证 | ✅ `bundle verify` -> is okay，26 refs 完整 |
| 异常锁文件 | ✅ 0 |
| 残留 git 进程 | ✅ 0 |
| 工作区 | ⚠️ 有在途改动（属于你的开发工作，已备份，未触碰） |

---

## 6. 剩余建议（未执行）

| # | 建议 | 原因 |
|---|---|---|
| 1 | 处理 13 个旧分支 | 若确认不再需要，可在 bundle 验证后归档。当前建议**保留**，因为它们是旧历史的便捷访问路径 |
| 2 | 修复 `origin` 远程 | 仍指向 `PeakVision0814/between_us`（另一账号）。如不需要可 `git remote remove origin` |
| 3 | 定期验证备份 | 建议每季度跑一次 `git bundle verify` |
