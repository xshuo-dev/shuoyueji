# P2 GitHub 仓库设置与公开展示审计

- 审计时间：2026-12-03 11:28–11:31 (UTC+8)
- 认证身份：`xshuo-dev`（token scopes: `gist, repo, workflow`）
- 仓库权限：`admin / maintain / push / triage / pull` 全部为 `true`
- 仓库：`xshuo-dev/shuoyueji`，**Public**

---

## 1. 仓库基础配置

### 1.1 修改前

| 字段 | 值 |
|---|---|
| `full_name` | `xshuo-dev/shuoyueji` |
| `description` | `Private couples app built with Flutter.` |
| `homepage` | `null` |
| `private` | `false` |
| `visibility` | `public` |
| `default_branch` | `ui23/premium-redesign` |
| `topics` | **`[]`（空）** |
| `license` | MIT |
| `has_issues` | `true` |
| `has_wiki` | `false` |
| `has_projects` | `true` |
| `has_discussions` | `false` |
| `archived` | `false` |
| `size` | 506,152 KB |
| `forks` | 0 |
| `open_issues` | 0 |
| `branches` | 1 |
| `tags` | 0 |
| `releases` | 0 |
| `pull requests` | 0 |

**发现的 2 个问题**：

1. 描述 `Private couples app` 有歧义 —— 易被读作「私有仓库」，且未体现技术栈
2. Topics 完全为空，不利于发现与分类

### 1.2 修改后

| 字段 | 新值 |
|---|---|
| `description` | `Shuoyueji (烁悦纪) - a privacy-first shared life space for two people. Flutter mobile app with Supabase, PostgreSQL and Row Level Security.` |
| `topics` | `["couple-app", "dart", "flutter", "material3", "mobile-app", "postgresql", "row-level-security", "supabase"]` |

**实际 API 调用与返回**：

```http
PATCH /repos/xshuo-dev/shuoyueji
{"description": "Shuoyueji (烁悦纪) - a privacy-first shared life space ..."}
-> 200

PUT /repos/xshuo-dev/shuoyueji/topics
{"names": ["flutter","supabase","dart","couple-app","mobile-app",
           "material3","postgresql","row-level-security"]}
-> 200 {"names":[...8 项...]}
```

### 1.3 未改动项（按任务要求）

| 项 | 状态 | 原因 |
|---|---|---|
| Public → Private | **未改** | 任务明确禁止 |
| 仓库所有权 | **未改** | 任务明确禁止 |
| 默认分支 | **未改** | 保持 `ui23/premium-redesign` |
| `homepage` | 未设置 | 无公开部署站点可填；填假链接比留空更差 |
| `has_wiki` / `has_discussions` | 保持关闭 | 无实际使用，开启会产生空页面 |

---

## 2. 安全配置

### 2.1 修改前状态

| 配置项 | 状态 | 判定 |
|---|---|---|
| 分支保护（`ui23/premium-redesign`） | **404 Branch not protected** | ⚠️ 无保护 |
| Repository rulesets | `count = 0` | 无规则 |
| Secret scanning | **404 disabled** | ⚠️ 未启用 |
| Secret scanning push protection | `disabled` | ⚠️ 未启用 |
| Dependabot alerts | **404 Vulnerability alerts are disabled** | ⚠️ 未启用 |
| Dependabot security updates | `enabled: false` | ⚠️ 未启用 |
| Actions 权限 | `enabled: true`, `allowed_actions: all` | 无 workflow，暂无风险 |
| Actions 默认 token 权限 | `default_workflow_permissions: read` | ✅ 已是只读，安全 |
| GitHub Pages | **404 Not Found** | ✅ 未启用，无公开部署入口 |

### 2.2 已启用的配置

| 配置项 | 操作 | 验证结果 |
|---|---|---|
| **Secret scanning** | `PATCH security_and_analysis.secret_scanning=enabled` | ✅ `{"status":"enabled"}` |
| **Push protection** | `PATCH secret_scanning_push_protection=enabled` | ✅ `{"status":"enabled"}` |
| **Dependabot alerts** | `PUT /vulnerability-alerts` → 204 | ✅ 204 |
| **Dependabot security updates** | `PUT /automated-security-fixes` → 204 | ✅ `{"enabled": true, "paused": false}` |

**实际 API 返回（脱敏）**：

```json
{
  "secret_scanning": {"status": "enabled"},
  "secret_scanning_push_protection": {"status": "enabled"},
  "dependabot_security_updates": {"status": "enabled"},
  "secret_scanning_non_provider_patterns": {"status": "disabled"},
  "secret_scanning_validity_checks": {"status": "disabled"}
}
```

### 2.3 未启用项及原因

| 配置项 | 原因 |
|---|---|
| 分支保护（Branch protection） | **需你决策**。当前是单人开发、直接向 `ui23/premium-redesign` 提交。开启后每次改动都需要 PR，会阻断当前 workflow。见 §4 建议方案 |
| Repository rulesets | 同上。且 ruleset 与 branch protection 功能重叠，二选一即可 |
| `secret_scanning_non_provider_patterns` | 需 GitHub Advanced Security（**付费**），当前账号无此套餐 |
| `secret_scanning_validity_checks` | 同上，需付费 |
| GitHub Pages | 无需启用。这是移动端 App，无静态站点需求 |
| Actions 收紧 `allowed_actions` | 仓库当前**无任何 workflow**，收紧无实际收益。若未来引入 CI 再配置 |

---

## 3. 项目展示质量

### 3.1 首页展示要素核对

| 要素 | 状态 |
|---|---|
| 清晰的项目简介 | ✅ 已更新描述 |
| Topics 标签 | ✅ 8 个，覆盖语言/框架/后端/特性 |
| 技术栈可见 | ✅ 描述中含 Flutter / Supabase / PostgreSQL / RLS |
| 有效截图 | ✅ README 首屏 8 张 |
| 文档入口 | ✅ README 的 Working Docs 指向 `docs/architecture/`、`docs/guides/` |
| LICENSE | ✅ MIT（GitHub 已识别 `spdx_id: MIT`） |

### 3.2 Topics 选择依据

| Topic | 依据 |
|---|---|
| `flutter` | `pubspec.yaml` 依赖 Flutter |
| `dart` | 主语言，SDK `^3.12.0` |
| `supabase` | 后端平台 |
| `postgresql` | 通过 Supabase 使用 |
| `row-level-security` | 48 个迁移中大量 RLS 策略 |
| `material3` | README 明确声明 Material 3 app shell |
| `mobile-app` | 移动端 App |
| `couple-app` | 产品定位 |

---

## 4. 分支保护：建议（需你决策）

当前**未启用**分支保护，原因：单人开发、本地直接提交推送。

若希望启用，推荐最小配置：

| 选项 | 建议值 | 说明 |
|---|---|---|
| Require a pull request before merging | ❌ 关闭 | 单人项目会被自己阻断 |
| Require status checks | ❌ 关闭 | 无 CI |
| **Require linear history** | ✅ 开启 | 防止 merge commit 污染线性历史 |
| **Do not allow force pushes** | ✅ 开启 | 防止误覆盖 |
| **Do not allow deletions** | ✅ 开启 | 防止误删分支 |

这三项不会阻断正常 `git push`，只阻止破坏性操作，适合当前 workflow。

启用命令（**未执行，等你确认**）：

```bash
# 需要 admin 权限，当前 token 具备
gh api -X PUT repos/xshuo-dev/shuoyueji/branches/ui23/premium-redesign/protection \
  -f "required_status_checks=null" \
  -F "enforce_admins=false" \
  -f "required_pull_request_reviews=null" \
  -f "restrictions=null" \
  -F "required_linear_history=true" \
  -F "allow_force_pushes=false" \
  -F "allow_deletions=false"
```

---

## 5. P2 验收

| 验收项 | 结果 |
|---|---|
| 仓库名称正确 | ✅ `xshuo-dev/shuoyueji` |
| 描述准确 | ✅ 已更新（含品牌名与技术栈） |
| 默认分支正确 | ✅ `ui23/premium-redesign` |
| Public 状态未变 | ✅ 仍为 public |
| Topics 已设置 | ✅ 8 个 |
| LICENSE 已识别 | ✅ MIT |
| Releases / Tags | ✅ 均为 0（与重构后一致） |
| 分支数 | ✅ 1 |
| Secret scanning | ✅ **已启用** |
| Push protection | ✅ **已启用** |
| Dependabot alerts | ✅ **已启用** |
| Dependabot security updates | ✅ **已启用** |
| Actions 默认权限 | ✅ `read`（最小权限） |
| GitHub Pages | ✅ 未启用（无暴露面） |
| 分支保护 | ⚠️ **未启用 —— 需你决策**（§4） |

---

## 6. 修改前后对照汇总

| 配置 | 修改前 | 修改后 |
|---|---|---|
| description | `Private couples app built with Flutter.` | `Shuoyueji (烁悦纪) - a privacy-first shared life space for two people. Flutter mobile app with Supabase, PostgreSQL and Row Level Security.` |
| topics | `[]` | 8 个标签 |
| secret_scanning | disabled | **enabled** |
| secret_scanning_push_protection | disabled | **enabled** |
| dependabot_alerts | disabled | **enabled** |
| dependabot_security_updates | disabled | **enabled** |

---

## 7. 恢复方式

如需回滚到修改前设置：

```bash
# 恢复描述
gh api -X PATCH repos/xshuo-dev/shuoyueji -f description="Private couples app built with Flutter."

# 清空 topics
gh api -X PUT repos/xshuo-dev/shuoyueji/topics -f names=""

# 关闭 secret scanning
gh api -X PATCH repos/xshuo-dev/shuoyueji \
  -f 'security_and_analysis[secret_scanning][status]=disabled' \
  -f 'security_and_analysis[secret_scanning_push_protection][status]=disabled'

# 关闭 dependabot
gh api -X DELETE repos/xshuo-dev/shuoyueji/vulnerability-alerts
gh api -X DELETE repos/xshuo-dev/shuoyueji/automated-security-fixes
```

> 注：`gh` CLI 当前**未登录**。上述命令需先 `gh auth login`，
> 或改用带 `Authorization` 头的 REST 调用（本次审计即用此方式）。
