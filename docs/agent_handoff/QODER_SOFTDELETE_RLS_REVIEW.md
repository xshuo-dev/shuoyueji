# 软删除 RLS 安全评审（P1 · 只读，未应用任何迁移）

> 授权边界：`QODER_MASTER_EXECUTION.md` 明确「未经授权不得应用数据库迁移」。
> 本轮**没有**创建、修改或应用任何 migration，**没有**改动任何 policy，**没有**触碰云端。
> 全部结论来自对本机 Docker Supabase 栈的只读查询与一次可回收的 HTTP 层探针。

---

## 1. 评审对象

| 表 | RLS 开启 | FORCE RLS | 有 DELETE policy | 软删除列 |
| --- | --- | --- | --- | --- |
| `calendar_events` | ✅ | ❌ |  | `deleted_at` |
| `notes` | ✅ | ❌ |  | `deleted_at` |
| `plans` | ✅ | ❌ | ❌ | `deleted_at` |
| `anniversaries` | ✅ | ❌ |  | 无 |
| `cycle_records` | ✅ | ❌ |  | `deleted_at` |

`relforcerowsecurity = f` 是 Supabase 默认（表属主为 `postgres`）。含义：**任何以属主 / service-role 身份执行的路径（Edge Function、`supabase db execute`、psql）完全绕过这些 policy**。这是后面所有「服务端兜底」建议的前提。

## 2. 实测证据（本机栈，账号 C↔D 同处空间 `fb1f28bb…1dd7`）

探针脚本 `dist/smoke/rls_softdelete_probe.sh`（gitignore 内，短时 JWT 由 `dist/smoke/mint_jwt.js` 用本机 `GOTRUE_JWT_SECRET` 现签，600s 过期，未落盘）。

| 步骤 | 结果 |
| --- | --- |
| C 建一条 `calendar_events` | `201` |
| 删除前 C 读 | `[{"title":"RLS-PROBE-SOFTDELETE"}]` |
| 删除前 D 读 | `[{"title":"RLS-PROBE-SOFTDELETE"}]` → 同样可见 ✅ |
| C 软删除（PATCH `deleted_at`） | `204`，行确实被写（psql 复核 `deleted_at = 2026-10-22 15:00:00+00`） |
| **删除后 C 读** | **仍看得到该行**（含 `deleted_at`） |
| **删除后 D 读** | **`[]` —— 完全不可见** |
| D 试图软删除 C 的行 | HTTP `204`，但 psql 复核 `deleted_at` **未变** → 实际 0 行命中 |
| C / D 试图硬删除 | 均 `204`，psql 复核行**仍在** → 被 RLS 默认拒绝 |
| 收尾 | 探针行由属主 `DELETE 1` 清除；`calendar_events / notes / plans` 计数回到 0 |

> ⚠️ **PostgREST 的 `204` 是静默成功陷阱**：0 行命中也返回 204。客户端只看状态码会把「被权限挡掉」当成「删除成功」。本轮所有否定结论都用 psql 复核过实际行状态，不是只看 HTTP 码。

## 3. 发现清单

### R-1 · 删除事件对另一半不可见 —— 「删除不实时」的根因（高）

Supabase Realtime 的 Postgres-Changes 会按订阅者的 **SELECT policy** 过滤事件。§2 已实测：软删除后，创建者仍能看到该行、伴侣看到 `[]`。因此伴侣端**收不到那条 UPDATE 事件**，被删的项目在对方界面上一直留到下次全量刷新。

这不是订阅代码的 bug，是 policy 的必然结果：`calendar_events_select_active_couple` 的
`deleted_at is null OR created_by = auth.uid()` 只给创建者留了口子。

对应迁移：`supabase/migrations/20260606133009_fix_calendar_events_soft_delete_rls.sql`。
它当年是为了让「软删除这个写操作能通过 WITH CHECK」而放宽的，副作用就是现在的单向可见。**它是可用的权宜之计，不是终态。**

### R-2 · 共享日历项只有创建者能删（中）

`calendar_events_update_active_couple` 的 USING 里带 `created_by = auth.uid()`，而这张表是**情侣共享**表（`plans`、`notes` 同构）。结果是：一方无法删除双方都看得见的约会/提醒，只能自己「眼不见」。产品语义与权限语义不一致。

### R-3 · 软删除行永久留存，且创建者可无限期读回原文（中，隐私/合规）

无任何 DELETE policy → 客户端永远无法物理删除。`title` / `description` / `body` 全文长期留在库里，创建者本人随时可读回。与 `account_deletion_requests` 的注销流程叠加时，**注销后这些正文由谁清除、何时清除，目前没有任何 policy 层保证**（只有绕过 RLS 的属主路径能做）。

### R-4 · `anniversaries` 的成员判定明显弱于其它表（中，**静态发现，未实测**）

```
anniversaries_select_active_couple:
  exists (select 1 from couple_memberships cm
          where cm.couple_space_id = ... and cm.profile_id = auth.uid()
            and cm.status = 'active')
```

其它表走 `is_active_couple_member()`，它额外要求：`is_active_profile(auth.uid())`、`memberships.left_at is null`、`spaces.status='active'`、`spaces.closed_at is null`、且该空间**活跃成员数 ≥ 2**。

`anniversaries` 这五条一个都不检查。因此理论上：已提交注销（profile 被标 `deleted_at`）但 membership 行仍是 `active` 的账号、或空间已 `closed` 后残留的 membership，都还能读对方的纪念日。

**诚实标注**：本机栈当前 5 个 profile 全部 `deleted_at is null`、2 个空间全部 `active`，**无法在不伪造注销状态的前提下复现该缺口**，所以这条只到「policy 静态比对」层级，不算实测通过/失败。要证实需要：把一个冒烟 profile 置 `deleted_at`，再用其 JWT 读 `anniversaries`。该动作会改动共享栈状态，未做。

### R-5 · 五张表 policy 语义互不一致（低，但会持续制造意外）

`notes` / `plans`：软删除后**连创建者都看不见** → 删除事件对双方都被过滤，且创建者无法做「撤销删除」。
`calendar_events`：创建者看得见，伴侣看不见。
`cycle_records`：owner 无 `deleted_at` 过滤，partner 有 → 与 `calendar_events` 同型不对称。
`anniversaries`：根本没有软删除概念。
同一个产品里三种语义，前端只能各自打补丁（`app_controller.dart` 与 `anniversaries_screen.dart` 各自手写了 `deleted_at` 过滤）。

## 4. 候选方案（**均未实施**）

| 方案 | 做法 | 优点 | 代价 / 风险 |
| --- | --- | --- | --- |
| **A. 墓碑化（推荐）** | 加 `before update` trigger：当 `deleted_at` 由 null 变非 null 时，把 `title`/`description`/`body` 置 null、清 `image_paths` 并删对应 Storage 对象；SELECT policy 放宽为「活跃成员即可见（含 `deleted_at` 非空的行）」 | 一次解决 R-1（双方都收到事件）、R-3（正文即刻销毁）、R-5（语义统一）；伴侣只看到「某项已被删除」的空壳，不泄露内容 | 需要 trigger + policy + 客户端改为按 `deleted_at` 过滤（客户端**已经**在过滤，见 `app_controller.dart:1538`、`home_screen.dart:212/218`、`anniversaries_screen.dart:306/318`）；Storage 清理在 trigger 里做要走受控路径 |
| B. 只放宽 SELECT | 把 `deleted_at is null OR created_by = auth.uid()` 改成对活跃成员一律可见，靠客户端过滤 | 改动最小，R-1 立刻消失 | R-3 恶化：被删正文对**双方**长期可读；等于用隐私换同步 |
| C. 改硬删除 + 监听 DELETE 事件 | 加 DELETE policy，UI 直接 `delete()`，Realtime 收 `delete` 事件（`old` 只含主键） | 语义最干净，R-3 顺带解决 | 放弃「撤销删除」；`old` payload 只有 PK，客户端要按 id 移除；迁移要同时改 5 张表；已上线的软删除历史行需回填 |
| D. 什么都不改 | 保持现状，UI 继续隐藏删除入口 | 零风险 | 「删除不实时」作为已知缺陷挂着；用户不能删任何东西 |

**推荐 A**，并且分两步落地：先只加 trigger（销毁正文，不动 policy，不改变同步行为），验证无误后再放宽 SELECT。这样任何一步出问题都能单独回退。

## 5. 需要用户批准才能做的事（本轮一律没做）

1. 新建并应用 migration（trigger / policy 变更）到**本机栈**。
2. 把同样的 migration 应用到**云端** `jkkwbguoslsndjepcrlw`（Tokyo）—— 生产数据。
3. 为验证 R-4 而临时把某个 profile 置为已注销状态。
4. 恢复 UI 上的删除入口（当前被隐藏，属于对外可见行为变更）。

## 6. 与本轮交付的关系

Phase 7 已确认：**删除入口在 UI 上已移除**，所以本评审列出的缺陷在交付的 Debug 包里**不会被普通用户触达**。它不阻断 APK 交付，但必须作为遗留风险写进最终交付报告，不能因为「UI 已完成」而被掩盖（`A1_DESIGN_SPEC.md` §8 明确要求这一点）。

## 7. 实施结果（2026-10-23，用户批准方案 A 后）

§5 的第 1、2、4 项已获授权并执行；第 3 项（伪造注销 profile 验证 R-4）**未做**，R-4 仍是未验证边界。

**已落地的两个迁移**（各自可单独回退，顺序与 §4 建议一致）：

| 文件 | 作用 |
| --- | --- |
| `20261023120100_destroy_deleted_entry_content.sql` | trigger：`deleted_at` 由 null 变非 null 时把正文换成 `[redacted]` 标记；并回填历史墓碑 |
| `20261023120000_show_plans_notes_tombstones.sql` | SELECT policy 放宽为 `is_active_couple_member(couple_space_id)`，墓碑对本空间活跃成员可见 |

用标记而不是空串，是因为 `plans_title_check` 要求 ≥1 个非空白字符、`notes_content_check` 要求「有正文或有图」；没有读路径会渲染墓碑，所以标记文本永不显示。

**§4 方案 A 里承诺的「删对应 Storage 对象」这一条没做**：`storage.protect_delete()` 触发器禁止 SQL 侧删除 Storage 行，trigger 清空 `image_paths` 只会留下孤儿对象。回收必须在调用侧用 Storage API 删，属于后续独立改动。

**本机栈实测（不是推断）**：

- 迁移前：`authenticated` 角色给 `plans` 打 `deleted_at` 直接 `42501 new row violates row-level security policy`，整条语句回滚 —— 这就是 `b5cff1b` 上线的删除按钮在真实后端上**永远不可能成功**的根因。
- 迁移后：`emulator-5554`(XiaoC) 新建 `QD-REALTIME-DEL-1/2`，`emulator-5556`(XiaoD) **零触控**情况下几秒内出现该计划；C 删除后 D 同样零触控实时消失。
- 放宽 SELECT 后 `[redacted]` 空壳**没有**出现在任何一端的时间线里，证明 `parsePlans`/`parseNotes` 的客户端过滤是真的在承重（因此被提取成顶层函数并补了断言）。
- 证据：`dist/smoke/qd/rs_baseline_*.png`、`rs_d_after_add.png`、`rs_c_menu.png`、`rs_c_confirm.png`、`rs_after_del_*.png`、`v2_c_created.png`、`v2_c_after_del.png`、`v2_d_after_del.png`。

**顺带查出的第二个缺陷**：删除成功后 C 自己弹出「删除失败，请重试」。根因与 RLS 无关 —— `plansNotesWriteCopy` 没有 success 分支，而两个删除处理函数无条件调用 `_showWriteFeedback`；另外三处反馈点本来就有 `outcome != success` 守卫。已按 TDD 修复（`42b1112`）。

**仍未完成**：两个迁移**尚未应用到云端** `jkkwbguoslsndjepcrlw`。云端在应用前，删除依旧会 42501 失败。

