# 烁悦纪 A1 · 本轮最终交付报告（Qoder）

> **本报告已被 `QODER_FINAL_DELIVERY_20261023.md` 取代**（2026-10-23）：其中的「软删除不同步」缺陷已修复并双机实测，「不出 Release 包」的结论也已推翻（云端 release arm64 已构建，但标为未测试）。保留本文作为 A1 视觉阶段与数据安全矩阵的明细存档。

> 总控文档：`QODER_MASTER_EXECUTION.md`。
> 交付标准（原文）：「以应用实际可安装、可使用、数据安全、视觉和交互质量达标为完成标准。」
> 本轮结论：**Debug 包达到「可安装、可使用、视觉与交互质量达标」；「数据安全」有一项已定性的遗留缺陷（软删除同步），因授权边界未修。Release 签名包未交付。**
> 全文只写实测过的内容；跑不了的一律标 `未测试`。

---

## 1. 交付物

### 1.1 可安装 APK

| 路径 | 大小 | SHA-256 | 用途 |
| --- | --- | --- | --- |
| `F:\Between-Us\dist\Between-Us-A1-0.1.1-debug-arm64-v8a.apk` | 104,119,681 B | `65b60fd0d8a7ccdc10c2b0bdf0e47b5a72adef7019322503818cd8dee2574110` | arm64 真机（**默认指向开发机后端，见 §5.1**） |
| `F:\Between-Us\dist\Between-Us-A1-0.1.1-debug-x86_64.apk` | 90,137,036 B | `91a2cebbdd1832a268bbaf5c8405f6cb17e1a53991c4268c1b899553153e97b1` | 模拟器；已实际安装到两台 AVD 并回读校验 |

构建时 HEAD `143adf2`（源码与 `d09e698` 零差异，`143adf2` 之后均为文档提交）。
详情与安装/启动证据：`docs/agent_handoff/QODER_PHASE8_APK.md`。

### 1.2 文档

| 文件 | 内容 |
| --- | --- |
| `docs/agent_handoff/QODER_PHASE7_QA.md` | Phase 7 九张目标图逐项对照 + 逐屏结果 + 数据链路实测 + QA 数据清理记录 |
| `docs/agent_handoff/QODER_PHASE8_APK.md` | 产物哈希、构建溯源、安装回读、启动与四页冒烟、Release 签名结论 |
| `docs/agent_handoff/QODER_UI_BLOCKERS.md` | QD-UI-001 / 002 / 003 缺陷单 + QD-UI-004 误报复核 |
| `docs/agent_handoff/QODER_SOFTDELETE_RLS_REVIEW.md` | 软删除 RLS 只读安全评审（含实测探针） |
| `docs/agent_handoff/QODER_OPENCODE_INTEGRATION.md` | QD-05 集成评审（只读，未合并） |
| `docs/agent_handoff/QODER_PROGRESS.md` | QD-00～04 台账与提交记录 |
| `docs/agent_handoff/patches/QD-UI-001-avatar-initial.patch` | 供参考的最小补丁（**不要整包 apply**，内含无关 `dart format` 重排） |

### 1.3 Git 提交（全部在 `master`，未推送）

| 哈希 | 说明 |
| --- | --- |
| `c3237cd` | `fix: make partner avatar initials distinguishable` |
| `d09e698` | `docs: open agent_handoff with QD-UI-001 avatar defect for OpenCode` |
| `779051d` | `docs: close Phase 7 visual QA and file the plan-dialog validation defect` |
| `143adf2` | `docs: review soft-delete RLS against the live local policies` |
| `16dda2f` | `docs: record Phase 8 APK delivery and the OpenCode integration review` |
| 本报告 | 紧随其后的 `docs:` 提交（哈希见 `git log -1`） |

工作树刻意保留两项未跟踪：`ShuoYueJi_A1_Codex_Kit/`、`docs/design_kit/` —— 非本轮产出、未逐项审阅，按「不做未审阅的批量 add」原则**不入库**。

---

## 2. 自动化与静态质量（实测）

| 命令 | 结果 |
| --- | --- |
| `flutter analyze` | **No issues found!**（38.4s） |
| `flutter test` | **`+268 ~3: All tests passed!`**（268 通过 / 3 跳过 / 0 失败） |

3 项跳过是 `test/widget_test.dart` 既有的 `skip:true`，未删未改。日志里的 `[PlansNotes] … supabase not ready` 是单测故意不初始化 Supabase 的既有降级输出，对应用例仍通过。

---

## 3. 视觉与交互质量（Phase 7）

`A1_DESIGN_SPEC.md` §8 要求的 9 张目标画面 **全部 PASS**，含 360dp / 411dp 浅色 / 深色 / 带封面（明确标注为合成 fixture）/ 日历 / 计划 / 随记 / 我们 / 封面操作链。

补充通过项：1.3× 系统文字缩放三页 **0 处 RenderFlex overflow**（未钳制 `textScaler`）、深色模式、360dp 窄屏、封面裁剪手势（拖动 + 1.0×→1.5× 缩放）、退出二次确认、各弹窗空值校验拒绝。

**未达成项（属 OpenCode 所有权，已提单未越权修改）**：
- QD-UI-001 首页与随记卡头像仍渲染 `X`（我们页/纪念日页已正确显示 `C`/`D`）—— 两台设备、两个身份均复现。
- QD-UI-003 计划弹窗把「标题为空」「未配对」说成「创建失败，请重试」。

---

## 4. 数据安全（实测）

| 验证 | 结论 |
| --- | --- |
| Storage 读权限矩阵（4 身份 × 同一私有对象） | ✅ 仅本空间两名成员 200；其余为不泄露存在性的 404 包裹拒绝 |
| Storage 写隔离（`<space>/<user>/<note>/` 前缀） | ✅ 跨成员 / 跨空间 / 非成员写入全部 403（RLS） |
| 图文随记发布回滚（PostgREST 故障注入） | ✅ 3 次失败提交 → 0 孤儿对象、0 半截行；恢复后重试成功 |
| 跨账号图片随记同步 | ✅ C 的私有图在 D 端渲染；双向实时 ≤2s |
| 封面持久化 | ✅ 与文案一致：仅内存、冷启动即清除、徽标标注「本机预览 · 尚未同步」 |
| 软删除可见性 | ❌ **缺陷已定性**：创建者仍能读回软删除行、伴侣读不到 → Realtime 按 SELECT policy 过滤，删除事件对伴侣永久丢失 |
| 硬删除 | ❌ 五张表均无 DELETE policy，客户端物理删除被默认拒绝（HTTP 仍回 204，是静默成功陷阱） |
| `anniversaries` 成员判定 | ⚠️ 静态发现：其 SELECT policy 未走 `is_active_couple_member()`，缺 `is_active_profile` / `left_at` / 空间状态 / 成员数≥2 四项校验。**未实测复现**（需伪造注销状态，未做） |

Service Role Key 未进入 APK；APK 内只有本机开发栈的 publishable/anon key（`lib/app/supabase_config.dart:9`），且默认 URL 指向 `10.0.2.2`。

---

## 5. 遗留风险清单

### 5.1 阻断「直接分发」的
1. **Debug 包 + 指向开发机**：默认后端 `http://10.0.2.2:54321` 只在模拟器内可达。装到真机连不上任何后端。要给别人用，必须重新构建并传云端 `--dart-define`。
2. **无发布签名**：`android/app/build.gradle.kts:33` 写死 debug signingConfig，`android/key.properties` 不存在。按约束不得用 Debug 签名冒充正式发布签名 → **本轮不出 Release 包**。10-21 遗留的 `dist/Between-Us-arm64-release.apk` 同样是 debug 签名且对应更早源码，**不作为交付物**。
3. **云端 APK 非最新**：云端 release 候选需要 `jkkwbguoslsndjepcrlw`（Tokyo）的 publishable key，仓库内没有 → 需用户提供才能重建。

### 5.2 数据与后端
4. **软删除不同步**（§4）：根因在 `20260606133009` 放宽的 SELECT policy。修复方案 A/B/C/D 已评审并推荐「墓碑化 trigger + 放宽 SELECT」，**需授权才能应用迁移**。当前靠「UI 已移除删除入口」降低触达，不是修复。
5. **本地 `schema_migrations` 落后物理 schema**：`note_images` 等在本地栈是手工补的，`supabase db reset` 会丢；与云端不一致。
6. **软删除行永久留存**：无 DELETE policy ⇒ 正文无限期保留，与账号注销流程叠加时没有 policy 层清除保证。

### 5.3 质量与体积
7. **APK 体积**：x86_64 Debug 90MB；`Noto Serif SC` 约 25.1MB 是主因。Release 分 ABI 约 21.5MB（10-21 旧数据，需在新源码上重测）。
8. **Flutter 弃用警告**：插件需迁移到 Built-in Kotlin（上游问题，非本轮引入）。
9. **QD-UI-001 / QD-UI-003 未修**。

### 5.4 未测试（不得当作通过）
- 计划卡右上角 ⋯ 溢出菜单（猜测坐标点击无响应，未继续盲试）
- 真机（非模拟器）双机联机
- 云端后端下的 A1 全部界面
- `anniversaries` policy 缺口的实际利用
- 账号注销端到端（`account_deletion_requests` 流程）
- 弱网/断连重连下的图片随记渲染

---

## 6. 本轮明确**没有**做的事

| 项 | 状态 |
| --- | --- |
| `git push` 到任何远端 | ❌ 未执行 |
| `git add -A` / `git add .` / 未审阅批量 add | ❌ 未执行（每次只 `git add` 指定文件） |
| `git reset --hard` / `git clean -fd` / 强推 / 删分支 | ❌ 未执行 |
| 修改 `F:\Between-Us-Desktop`（OpenCode 目录） | ❌ 未执行（仅对其做过只读 `git fetch`） |
| 自动合并 OpenCode 代码 / 创建 integration 分支 | ❌ 未执行 |
| 修改 OpenCode 所有权的 UI 文件 | ❌ 未执行（`home_screen.dart` / `timeline_screen.dart` / `anniversaries_screen.dart` 全程只读） |
| 应用任何数据库迁移到本机或云端 | ❌ 未执行 |
| 部署/修改云端 Supabase | ❌ 未执行 |
| 删除既有 Git 历史或交付文档 | ❌ 未执行 |
| 安装 Android 模拟器 / 修改系统代理 / 全局环境变量 / 换依赖镜像 | ❌ 未执行 |
| 把 Service Role Key 或真实凭据写入代码、APK、提交 | ❌ 未发生 |
| 伪造/夸大任何测试结论 | ❌ 无；QD-UI-004 这一条我自己提错了，已在 `QODER_UI_BLOCKERS.md` 公开撤回并写明复核方法 |

## 7. QA 数据清理

本机栈 `notes=0 / plans=0 / calendar_events=0 / note-images 对象=0`；两台模拟器上的合成测试图（`qa_note_fixture.png`、`a1_cover_test_fixture.png`、`BetweenUsTest/*`）已删除并触发媒体重扫。
保留：4 条 `is_custom=false` 的自动纪念日（删掉会让冒烟账号天数归零）与冒烟账号骨架。
Storage 对象无法用 SQL 删（`storage.protect_delete()` 触发器拦截），改由 Storage API + 为上传者现签的 600 秒短时 JWT 完成；密钥与令牌均未落盘、未提交。
详见 `QODER_PHASE7_QA.md` §7。

---

## 8. 下一步建议（按性价比排序，均需用户点头）

1. **让 OpenCode 先提交 QD-UI-001 / QD-UI-003 的修复**（他们正在改这三个文件），再一次性集成、一次回归 —— 现在合 `b690678` 对可见行为零影响。
2. **批准「墓碑化」方案 A 的第一步**（只加 trigger 销毁正文，不动 policy、不改同步行为），可单独回退。
3. **提供云端 publishable key + keystore**，才能出「别人能装能用」的签名包。
4. 补 `未测试` 清单里的真机双机联机与云端界面回归。
