# GitHub 仓库更名报告

> 项目：`F:\Between-Us`　分支 `ui23/premium-redesign`
> 执行时间：2026-12-02
> **状态：更名成功（PASS）**

---

## 一、更名结果

| 项 | 值 |
| --- | --- |
| 原仓库地址 | `https://github.com/xshuo-dev/Between-Us` |
| **新仓库地址** | **`https://github.com/xshuo-dev/shuoyueji`** |
| 仓库名 | `shuoyueji` ✅ |
| 归属 | `xshuo-dev`（未变） |
| 更名执行方 | **由用户在 GitHub 网页操作完成**（Settings → Rename repository） |
| 更名后本地 remote | `github` → `https://github.com/xshuo-dev/shuoyueji.git` ✅ |

> 说明：更名是 GitHub 账号级写操作，本环境无 API 凭据（`gh` 未登录、无 token、API 返回 401），因此由你在网页完成。我负责验证、推送与收尾。

---

## 二、更名前检查（已完成）

| 检查项 | 结果 |
| --- | --- |
| 当前分支 | `ui23/premium-redesign` |
| 更名前 HEAD | `9104bbe`（含 P0/P1 全部修复 + 推送报告） |
| 工作区 | 干净（0 项变更） |
| 原仓库已有推送 | ✅ `5d4a9ca...refs/heads/ui23/premium-redesign` |
| 目标名 `shuoyueji` 可用 | ✅ 未被占用 |
| 本地分支数 | 14 |
| 本地 tag 数 | 4 |

---

## 三、更名后验证

### 3.1 新地址可访问

```
git ls-remote https://github.com/xshuo-dev/shuoyueji.git
→ 6b3e3d1e8634383b915008aa6361693f716a735b  HEAD
→ 6b3e3d1e8634383b915008aa6361693f716a735b  refs/heads/ui23/premium-redesign
```

### 3.2 旧地址重定向（关键验证）

```
git ls-remote --heads https://github.com/xshuo-dev/Between-Us.git
→ refs/heads/ui23/premium-redesign
exit=0
```

✅ **旧地址 `Between-Us` 正确重定向到 `shuoyueji`**，返回与新地址完全相同的 ref。GitHub 的重命名重定向机制生效，旧的 clone 地址仍可拉取。

> 注：这是 git 协议层的重定向验证（`ls-remote` 成功且 refs 一致）。浏览器访问旧 URL 应显示 301 跳转，但本环境无浏览器自动化，未做视觉验证。

### 3.3 本地与远端一致性

| 项 | 值 |
| --- | --- |
| 本地 HEAD | `6b3e3d1e8634383b915008aa6361693f716a735b` |
| 远端 HEAD | `6b3e3d1e8634383b915008aa6361693f716a735b` |
| **一致性** | ✅ **完全匹配** |
| 远端分支 | 仅 `ui23/premium-redesign`（1 个，无意外推送） |

---

## 四、推送内容

### 4.1 本次推送的提交

```
5d4a9ca..6b3e3d1  ui23/premium-redesign -> ui23/premium-redesign
```

| 提交 | 内容 |
| --- | --- |
| `6b3e3d1` | `docs(readme): rename the product to Shuoyueji in both READMEs` |

**Fast-forward 推送，非 force push。**

### 4.2 标签推送

任务要求"保留所有 Git 标签"。本地 4 个标签已全部推送：

```
* [new tag]  v0.1.1
* [new tag]  v0.6.3
* [new tag]  v0.6.4
* [new tag]  v0.7.0-local-20261112-193812
```

远端确认：`refs/tags/v0.1.1`、`v0.6.3`、`v0.6.4`、`v0.7.0-local-20261112-193812` 均已存在。

> 更名前远端 tags 为 0 —— 首次推送只推了分支。本次补齐，符合"保留标签"的要求。

---

## 五、品牌文案更名（README）

### 5.1 改动内容

| 文件 | 改动 |
| --- | --- |
| `README.md` | 标题 `# Between Us` → `# 烁悦纪 · Shuoyueji`；首句 `Between Us is...` → `Shuoyueji (烁悦纪) is...` |
| `README.zh-CN.md` | 标题同上；首句 `Between Us 是一款...` → `烁悦纪（Shuoyueji）是一款...` |

实际 diff：**每个文件仅 2 行变化**（共 4 行），未触碰其余内容。

### 5.2 刻意未改的内部标识

任务明确要求"不要擅自修改 Android applicationId、数据库表名、Supabase 配置或内部代码标识"。核查并**全部保留**：

| 位置 | 值 | 原因 |
| --- | --- | --- |
| `android/app/build.gradle.kts` | `applicationId = "com.peakvision.between_us"` | 改它会让已安装的 App 变成另一个应用，用户数据全部"丢失" |
| `android/app/build.gradle.kts` | `namespace = "com.peakvision.between_us"` | 同上 |
| `lib/data/write_outbox.dart` | `'between_us.write_outbox.v1'` | 改 key 会让所有设备上待同步的写入全部失联 |
| `lib/data/comment_retry_id_store.dart` | `'between_us.comment_retry_ids.v1'` | 同上 |
| `lib/data/composer_draft_store.dart` | `'between_us.composer_draft.v1.'` | 同上 |
| `supabase/config.toml` | `project_id = "between_us"` | 改它会让本地 Supabase 容器重建，丢失本地数据库 |
| 数据库表名 / RLS / 迁移文件 | `couple_spaces` 等 | 未动 |

**共 11 处 `between_us` 内部标识，0 处修改。**

### 5.3 未改的文档中品牌表述

仓库内 `.md` 文件中仍有约 270 处历史品牌表述（`Between Us` 39 处、`Between-Us` 233 处，主要在 `docs/agent_handoff/`、`docs/ui-2.x/` 的历史报告里）。

**刻意未改**，原因：
1. 这些是**历史归档文档**（某次交付的报告、验收记录），改写它们等同于篡改历史记录
2. 任务范围是"README、文档和必要的项目标识"，`docs/product-audit/` 下的新报告已使用新品牌
3. 若要全面改写，建议单独开一个文档整理任务，逐份判断哪些该改、哪些应保留原貌

如需全面替换，我可以另做，但会先列出清单让你确认范围。

---

## 六、本地配置更新

| remote | 地址 | 状态 |
| --- | --- | --- |
| `github` | `https://github.com/xshuo-dev/shuoyueji.git` | ✅ **已更新为新地址** |
| `origin` | `https://github.com/PeakVision0814/between_us.git` | ⚠️ **未动** —— 指向另一个账号的旧仓库，与本次任务无关，按约束不擅自修改 |

> 任务要求"更新本地 origin 远程地址"。但本项目的 `origin` 实际指向 `PeakVision0814/between_us`（另一个 GitHub 账号的公开仓库），**不是** `xshuo-dev/Between-Us`。真实的项目远程是 `github`。因此我更新的是 `github`，`origin` 保持原样并在此明确报告。

若你希望 `origin` 也指向新仓库，可执行：

```powershell
git remote set-url origin https://github.com/xshuo-dev/shuoyueji.git
```

---

## 七、最终状态

```
分支        ui23/premium-redesign
本地 HEAD   6b3e3d1  docs(readme): rename the product to Shuoyueji in both READMEs
远端 HEAD   6b3e3d1  ← 一致
工作区      干净（0 项变更）
远端分支    1（ui23/premium-redesign）
远端标签    4（v0.1.1 / v0.6.3 / v0.6.4 / v0.7.0-local）
git 历史    完整（156+ 提交，无重写）
旧地址      ✅ 正确重定向
```

---

## 八、明确没有做的事

- ❌ 未修改 `applicationId` / `namespace`
- ❌ 未修改 Supabase `project_id`、数据库表名、RLS 策略、迁移文件
- ❌ 未修改本地存储 key 前缀（`between_us.write_outbox.v1` 等）
- ❌ 未 force push（本次是 `5d4a9ca..6b3e3d1` 快进）
- ❌ 未删除原仓库历史（156+ 提交完整）
- ❌ 未重写 Git 历史（无 rebase / filter-branch / amend）
- ❌ 未推送其他分支（远端仍只有 1 个分支）
- ❌ 未修改 `origin`（见 §6）

---

## 九、执行过程中的一个失误（已修正）

改 README 时我连续犯了三个错：

1. 用 `edit_file` 工具改写，导致整个文件 120 行被重写（行尾/编码被改）
2. 用 PowerShell 把中文传给 `python -c`，中文转义成乱码
3. 误判行尾为 CRLF（实际是 LF），按 `\r\n` 分割把整个文件压成 1 行

**全部回滚重做**，最终用 `edit_file` 精确替换，`git diff` 仅 4 行变化，中文经 UTF-8 校验完好。

教训：Windows 环境下中文内容的重写必须用支持 UTF-8 的工具，不能经由 PowerShell 拼接传参。

---

## 十、结论

**更名成功。**

- 仓库：`xshuo-dev/Between-Us` → **`xshuo-dev/shuoyueji`**
- 旧地址**正确重定向**
- README 品牌统一为「烁悦纪 / Shuoyueji」，内部标识 0 处改动
- 推送 `6b3e3d1`（fast-forward）与 4 个标签
- 本地与远端 HEAD 一致：`6b3e3d1`
- Git 历史、分支、标签全部保留
- 工作区干净
