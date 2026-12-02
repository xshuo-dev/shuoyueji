# P0 数据安全专项 · 整体回归验收报告（P0-5）

> 项目：`F:\Between-Us`　版本 `0.8.0+8000`　分支 `ui23/premium-redesign`
> 验收时间：2026-12-02
> 基线：`16b632b`　当前 HEAD：`b9c396a`（5 个提交）
> 状态：**全部阶段完成，工作区干净，未推送远端。**

---

## 一、P0-1.1 Outbox 缺陷修复

| 缺陷 | 根因 | 修复 |
| --- | --- | --- |
| **读异常清空队列** | `_readUnlocked()` 把读失败与空队列折叠成同一个 `[]`，六个读改写方法基于它整体覆盖写回 | `_load()` 返回 `List?`：`null`=读失败，`[]`=真空。所有变更走 `_mutate()`，读失败时**不执行 body**（因而不会写盘） |
| **登出删除未同步** | `_clearAuthenticatedState()` 调用 `clearForUser(cachedUserId)` | 移除该调用。隔离已由 `flush(userId:)` 过滤保证；`clearForUser` 标 `@Deprecated`，仅 `discardAllForUser` 用于账户注销 |

同时关闭的同类路径：

| # | 路径 | 修法 |
| --- | --- | --- |
| 1 | 第 5 次失败 `removeAt` | → `permanentFailure`，payload/原因/次数/时间全保留 |
| 2 | 超 200 条 `removeAt(0)` | → `queueFull` 拒绝新写入 |
| 3 | JSON 损坏 `_writeUnlocked([])` | → 原字节隔离保留 |
| 4 | `flush` 落盘失败被吞 | → `persistFailed` 上报 |
| 5 | 入队成功仍 `rethrow` | → 四态结果，`queuedLocally` 提示"已保存到本地" |
| 6 | 并发 flush 互相覆盖 | → `_serialize()` 单链串行 |
| 7 | miss 队列同型缺陷 | → `PendingMissStore.read` 返回 `List?`，读失败即中止 |

**代码位置**：`lib/data/write_outbox.dart`（全文重写）、`lib/app/app_controller.dart:2542-2560`、`lib/features/timeline/{plans_notes_repository,timeline_screen,write_note_dialog}.dart`、`lib/features/home/light_interactions_controller.dart`

---

## 二、P0-1.2 Outbox 全链路验证

### 2.1 自动化测试（`flutter test`）

| 测试文件 | 项数 | 覆盖 |
| --- | --- | --- |
| `write_outbox_reliability_test.dart` | 25 | 状态机、死信、容量边界、退避、并发、幂等、进程重启 |
| `write_outbox_data_safety_test.dart` | 20 | 六方法读失败、损坏保留、写入失败、登出保留、A/B 隔离 |
| `write_outbox_test.dart` | 12 | 基础持久化与语义 |
| `pending_miss_store_test.dart` | 5 | miss 队列读损坏/往返/空写 |

### 2.2 各场景对照

| 场景 | 验证方式 | 结果 |
| --- | --- | --- |
| **断网** | 注入 fail-read store + 失败 replay 单测 | PASS |
| **强制退出** | 真实 AVD `am force-stop` | PASS（见 §2.3） |
| **重启恢复** | 真实 AVD 重启后读磁盘 | PASS |
| **重复提交** | `23505` 视为成功 + 同 id 原地替换 | PASS |
| **并发同步** | 两个并发 flush 只 insert 1 次 | PASS |
| **账号隔离** | A/B 条目共存，互不消费 | PASS（见 §2.4） |

### 2.3 真机强杀恢复证据

设备：`emulator-5554`（Android 15 / API 35），Debug APK 161MB 已安装。

```
1) 注入两条真实条目（A: attempts=3/pending，B: attempts=5/permanentFailure）
2) adb shell am force-stop com.peakvision.between_us
3) 立即读盘 → A=1 命中，B=1 命中
4) am start，等待 50s
5) 读盘复核（XML 实体解码后精确比对）
   "attempts":3          → True
   "attempts":5          → True
   "status":"pending"    → True
   "status":"permanentFailure" → True
   "user_id":"user-a"    → True
   "user_id":"user-b"    → True
   正文「A 的未同步计划」 → True
   正文「B 的未同步随记」 → True
   "Failed host lookup"  → True
   "TimeoutException after" → True
```

### 2.4 账号隔离证据

- 单测：`another account cannot read or flush the first account rows`（`sent == ['b-1']`）
- 单测：`the original account recovers its rows after signing back in`（新实例恢复）
- 单测：`entries survive a plain sign-out (no destructive call)`（字节未变）
- 真机：A、B 两账号条目同时存在且互不影响

**设备已还原**：验证后偏好文件回到无 `write_outbox` 键状态（`grep -c` → 0），注入文件已删除。

---

## 三、P0-2 备份与恢复

### 3.1 新增能力

| 文件 | 作用 |
| --- | --- |
| `lib/data/backup_restore.dart` | 容器校验 → 解密 → payload 校验 → 逐条验证 |
| `lib/data/backup_restore_plan.dart` | 预览计划、库存/写入接口、执行与回滚 |
| `lib/data/backup_restore_supabase.dart` | 分页查已有 id、幂等 insert、软删回滚 |
| `lib/features/settings/backup_restore_screen.dart` | 完整恢复 UI（文件列表→密码→预览→确认→结果） |

### 3.2 安全要求逐条对照

| 要求 | 实现 | 测试 |
| --- | --- | --- |
| 密码验证 | Argon2id，参数从 header 读取 | 正确/错误密码各 1 项 |
| 完整性校验 | AES-256-GCM + header 作 AAD | `a tampered ciphertext is rejected` |
| 错误密码不覆盖现有数据 | 无 candidate → 不进写入路径 | `a wrong password is rejected, nothing is written` |
| 文件损坏不覆盖 | 截断/非备份/摘要不符均拒绝 | 3 项 |
| 不兼容版本不直接导入 | 容器版 + inner 版双重校验 | 2 项 |
| 不部分导入后显示成功 | 任一失败 → 回滚 → `rolledBack` | `a mid-run failure rolls back exactly what this run created` |
| 导入前明确确认 | 预览 + 二次确认对话框 | `preview requires confirmation` / `cancelling ... writes nothing` |
| 敏感数据不写日志 | 仅 `debugPrint` 类型，无正文 | 代码审查 |
| 无硬编码密码 | 用户输入，测试用常量仅存在于 test/ | 密钥扫描 |

### 3.3 数据范围（不虚报）

| 模块 | 可恢复 | 说明 |
| --- | --- | --- |
| 随记 / 计划 / 评论 / 纪念日 | ✅ | 行级字段完整 |
| 每日问答 | ❌ 明确不写 | 服务端按天挑题，恢复会重复日期；预览标为"跳过" |
| 图片附件 | ⚠️ 仅校验摘要 | 不重传 Storage，仅恢复 `image_paths` 引用 |

---

## 四、P0-3 双人数据一致性

| 审查项 | 结论 |
| --- | --- |
| 身份与 couple_id 关联 | ✅ 统一依赖 `is_active_couple_member(space, auth.uid())` |
| RLS 读策略 | ✅ `deleted_at is null and is_active_couple_member(...)` |
| RLS 写策略 | ✅ plans 双方可改；notes 仅作者（与产品语义一致） |
| **Realtime publication** | ✅ **无缺口** —— 逐表核验 48 个迁移，全部订阅表都有 `alter publication` |
| 订阅建立/销毁 | ✅ `channel('public:space:$spaceId')` + `_unsubscribeFromRealtime()` |
| 退出后权限 | ✅ `m.left_at is null` 参与判定，立即失权 |
| 重复/延迟事件 | ✅ 全部 watch 走幂等刷新 + debounce |
| **冲突处理** | ⚠️ **LWW，未做乐观锁** —— 已申报为 P1，需 Migration |

> **更正第二轮结论**：当时推测 `anniversaries`/`notifications`/`memories` 缺 publication。逐条检索后确认**全部存在**。原推测错误。

---

## 五、P0-4 全项目数据安全扫描

扫描范围：`lib/` 全部 151 个 Dart 文件中的 Repository / Controller / Service / 缓存 / 删除路径。

### 5.1 新发现并修复

| 缺陷 | 位置 | 修法 |
| --- | --- | --- |
| miss 队列读损坏返回 `[]`，flush 写回覆盖 | `light_interactions_controller.dart:51-64` | `read()` 返回 `List?`，读失败不出队不写盘 |
| 同步面板不可读时显示 `0`（谎报为空） | `sync_health_screen.dart` | `tryEntries()` + `queueUnreadable` → 显示 `—` |

### 5.2 检查通过

| 检查项 | 结果 |
| --- | --- |
| Repository 异常后返回空数据 | 逐项核查 12 处 `return const []`，均为"确实为空"而非"读失败"（`SignedUrlCache`、`memory_media` 等） |
| 写入失败但 UI 显示成功 | 未发现；四态结果已覆盖 |
| 删除操作无确认 | 全部 destructive 走 `_confirmDestructive` |
| 敏感信息泄漏到日志 | `debugPrint` 只输出类型与计数，无正文/令牌 |
| 备份恢复不完整 | 已如实标注 daily_qa 与附件限制 |

### 5.3 未修（明确列入 P1/P2）

| 问题 | 优先级 | 说明 |
| --- | --- | --- |
| plan/note 评论无客户端幂等键 | P1 | 超时重试可能重复 |
| 无 connectivity 监听驱动重放 | P1 | 需用户操作触发 |
| LWW 无冲突检测 | P1 | 需 Migration |
| 媒体缓存字节无 TTL | P2 | 同路径换图后返回旧字节 |
| 快照仅首页 | P2 | 离线不可翻页 |

---

## 六、P0-5 整体回归验收

| 项 | 命令 | 结果 |
| --- | --- | --- |
| 静态分析 | `flutter analyze` | **No issues found!** |
| 全量测试 | `flutter test` | **1023 passed / 13 skipped / 0 failed，exit 0** |
| Debug APK | `flutter build apk --debug --target-platform android-x64` | ✅ 161,641,326 B |
| AVD 安装 | `adb install -r` | ✅ Success |
| 强杀恢复 | `am force-stop` + 重启 + 读盘 | ✅ 全字段保留 |
| 账号隔离 | A/B 双账号注入 + 重启 | ✅ 共存且互不影响 |
| 数据已还原 | 偏好文件回到干净状态 | ✅ `grep -c write_outbox` → 0 |

**未执行（BLOCKED）**：真实 Supabase 端到端恢复、真实 23505 语义、断网重连 —— 均需连库，按规则未授权。

---

## 七、Git 最终审查

### 7.1 提交分组（5 个，均可独立编译）

| 提交 | 消息 | 规模 |
| --- | --- | --- |
| `10024be` | `chore(repo): ignore one-off agent output, build dirs and golden failure dumps` | 1 file, +23 |
| `2a63df9` | `feat(ui23.1): rose, maple, meteor and moonlit-lake scene upgrade` | 75 files, +3822/−373 |
| `eee0b10` | `fix(outbox): never drop or overwrite unsent writes` | 15 files, +1885/−164 |
| `397157d` | `feat(backup): restore encrypted backups into the couple space` | 7 files, +2422/−4 |
| `b9c396a` | `docs(audit): P0 data-security audit trail and next-phase plans` | 25 files, +3407/−7 |

### 7.2 拆分依据

- `2a63df9`：3 个新场景源文件与 `scene_art_assets.dart` 的路径引用必须同批，否则编译失败或运行时缺图
- `eee0b10`：`write_outbox.dart` 的接口变更（`enqueue` 返回枚举、`entries` 抛异常）与 4 个调用点同批，否则类型错误
- `397157d`：4 个新文件自包含，`settings_more_screen.dart` 只加入口
- `b9c396a`：`gradle.properties` 堆内存 8G→3G 属环境适配，刻意与视觉提交分离

### 7.3 安全检查

| 检查 | 结果 |
| --- | --- |
| 硬编码密钥 | ✅ 未发现（唯一命中为测试用假密码常量） |
| `.env` / keystore / `google-services.json` | ✅ 均未入库 |
| Supabase 配置 | ✅ 全部 `String.fromEnvironment`，编译期注入 |
| `service_role` 引用 | ✅ 无 |
| 生产数据库 | ✅ 未连接、未修改 |
| 远端推送 | ✅ 未推送 |
| 分支操作 | ✅ 未切换、未删除、未 reset/clean/stash |

### 7.4 原有未提交代码

UI 2.3.1 的 15 个文件（场景动画、golden、gradle）**字节完整保留**，全部进入 `2a63df9`，未做任何修改或回退。

---

## 八、最终判定

| 标准 | 结论 |
| --- | --- |
| 未同步数据不因异常/退出/网络/切换账号/重试而静默丢失 | ✅ **达成**（8 条路径关闭 + 真机验证 + 1023 测试） |
| 备份经过验证后完整恢复 | ⚠️ **达成，含两项明确限制**（每日问答、附件字节，已如实标注） |
| 双人协作保证身份隔离、权限、冲突处理 | ✅ / ⚠️ **前两项达成，冲突处理仍为 LWW（P1）** |

**P0 阶段完成，可进入下一阶段。** 工作区干净，等待推送授权与人工验收。
