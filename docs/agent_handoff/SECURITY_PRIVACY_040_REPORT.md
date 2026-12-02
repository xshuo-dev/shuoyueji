# 烁悦纪 0.4.0 安全与隐私报告

- 日期：2026-11-02
- 目标版本：`0.4.0+6040`
- 生产项目：`jkkwbguoslsndjepcrlw`（本轮**只读**，未执行迁移、未写入、未删除数据）
- 结论口径：`PASS` / `PARTIAL` / `NOT TESTED`

---

## 1. 数据库权限矩阵（生产实测 + 本地栈实测一致）

生产验证方式：`supabase db query --linked`（Management API），在事务内 `set local role authenticated` + `set local request.jwt.claims='{"sub":"<uuid>"}'`，**全部 `rollback`，零写入**。脚本 `F:\Between-Us-QA-V2-Work\release\rls_verify.py`，结果 **25/25 PASS**。

### 1.1 函数 ACL（v033 之后）

| 函数 | anon | authenticated | service_role | 说明 |
| --- | --- | --- | --- | --- |
| `qa_today()` | ❌ | ❌ | ✅ | 内部函数，客户端不得直调 |
| `pick_daily_question(uuid,date)` | ❌ | ❌ | ✅ | 选题器内部化（P0 修复项） |
| `qa_candidate_question(uuid,date,int)` | ❌ | ❌ | 未用 | 内部候选排序 |
| `emit_couple_qa_event(uuid,date,text)` | ❌ | ❌ | ✅ | 只允许服务端触发 |
| `qa_entry_comments_available()` | ❌ | ❌ | 未用 | 兼容性探测 |
| `delete_closed_space(uuid)` | ❌ | ❌ | ✅ | 高危操作仅服务端 |
| `get_daily_question` / `submit_daily_answer` | ❌ | ✅ | ✅ | 应用面 RPC |
| `list_daily_qa_history` / `list_daily_qa_history_page` | ❌ | ✅ | ✅ | 应用面 RPC |
| `get_daily_qa_day` / `list_daily_qa_month` | ❌ | ✅ | ✅ | 应用面 RPC |
| `get_today_together` | ❌ | ✅ | ✅ | 应用面 RPC |
| `daily_answers_unlocked` | ❌ | ✅ | ✅ | 只读判定，非成员恒 false |

### 1.2 表策略（关键项）

| 表 | 策略 | 效果 |
| --- | --- | --- |
| `couple_daily_answers` | `couple_daily_answers_read_unlocked` | 作者本人可见；或「双活跃成员且两人均已答」且作者在 `active_partner_profile_ids` 内 |
| `couple_daily_questions` | `read_active_members` | 仅当前活跃成员 |
| `entry_comments` | `insert_own` / `read_active_members` / `soft_delete_author_or_owner` | `daily_question` 类评论必须**已解锁**才能插入/读取（否则 `42501 daily_qa_comments_locked`） |
| `couple_qa_events` | `read_active_members` | 只读信号表；authenticated 无 insert/update/delete，anon 无 select |
| `couple_spaces` / `couple_memberships` / `couple_invites` | 生命周期成员可读，无客户端 INSERT | 建空间必须走 RPC |

### 1.3 Realtime publication

生产实测 18 张表在 publication 中：包含 `couple_qa_events`、`couple_daily_questions`、`entry_comments`，**不包含 `couple_daily_answers`** —— 未解锁答案不再通过 WebSocket 广播。

---

## 2. 越权与数据泄露实测

| 测试 | 方法 | 结果 |
| --- | --- | --- |
| 非成员读取答案 | 另一空间 owner 的 JWT 查 `couple_daily_answers` | 0 行 |
| 非成员调用 RPC | `get_daily_question` | `42501: not an active couple member`（`PL/pgSQL function public.get_daily_question(uuid,date) line 17`） |
| 非成员读评论 | `entry_comments` | 0 行 |
| 未解锁时读伴侣答案 | A 已答、B 未答 | `partner_answer` 为 null；直查 0 行 |
| 未来日期探测 | 请求明天 | 不返回未来题目（`question_date_in_future` / 服务端拒绝） |
| 退出成员 | 将成员置 `left` | 双方均 403；历史数据保留不删 |
| 关闭空间 | 服务端关闭 | 读取 0 行、写入 42501、无事件 |
| 通知泄露 | 全表扫描 `target_type='daily_question'` | `body` 不含答案文本（0 命中） |
| 评论锁定绕过 | 未解锁日发评论 | `42501 daily_qa_comments_locked` |

---

## 3. 存储与签名 URL

| 项目 | 现状 | 结论 |
| --- | --- | --- |
| Storage 桶策略 | `note_images`（`20261021100000_note_images.sql`，4 条策略：读写均限空间成员）、`couple_covers`（`20261023190000_couple_home_cover.sql`）、封面相册（`20261024120000_couple_cover_album.sql`） | PASS |
| 签名 URL | `kSignedMediaUrlTtlSeconds = 86400`、`refreshSkew = 10 min`、并发签名 4、内存 LRU 512 | PARTIAL：24 h 有效期偏长（ISSUE-09） |
| 原始图片 | Storage 保存原始字节；客户端缩略图只影响**解码尺寸**，不修改上传字节 | PASS |
| 缓存作用域 | 媒体 key = `<scope>/<bucket>/<path>`，scope = `u:<userId>` 或 `u:<userId>/s:<spaceId>` | PASS |
| 登出清理 | `SignedUrlCache.clear()` + `MediaCache.clearDecodedCache()/purgeAll()` + 快照缓存 `clearUser/clearSpace` + 封面色板 `purgeAllData()` | PASS |
| 换空间 | `setScope` 定向清理旧前缀（仅删该作用域，非全清） | PASS |

---

## 4. 客户端日志与凭据

| 检查 | 结果 |
| --- | --- |
| 裸 `print(` | 0 处 |
| `debugPrint` | 仅异常与一条公开配置 `SupabaseConfig.url`（`lib/app/app_controller.dart:762`）；无 token / 正文 / 签名 URL |
| 数据库密码 / service_role key | 仓库与 APK 中均无（APK 扫描 `service_role` 0、`sb_secret_` 0、`storePassword` 0） |
| 签名私钥 | `android/key.properties` + 外部 jks，自身已被 `.gitignore` 覆盖；本轮未提交 Git |
| APK 内本地环境残留 | `10.0.2.2:54321` 0 命中、本地 JWT secret 0 命中；生产 URL 7 命中、publishable key 1 命中（预期） |
| 明文流量 | Manifest 未声明 `usesCleartextTraffic`（targetSdk 36 默认禁止） |

---

## 5. 隐私面（数据最小化）

| 项目 | 现状 |
| --- | --- |
| 收集的数据 | 邮箱（认证）、昵称、情侣空间内容（计划/随记/纪念日/问答/评论/图片）、心情与想念 |
| 未收集 | 无第三方统计 SDK、无广告 SDK、无设备指纹上报（全仓 grep 无 analytics/firebase/crashlytics 依赖） |
| 权限 | 通知权限（本地通知）；相册/相机通过系统选择器（未见常驻存储权限声明） |
| 数据出境 | Supabase 托管区域固定（ap-northeast-1），无第三方转发 |
| 用户删除 | 内容为软删除（`deleted_at`）；账号级删除需服务端支持（当前为设置页登出） |

---

## 6. 未解决风险

| ID | 级别 | 风险 | 缓解 |
| --- | --- | --- | --- |
| ISSUE-08 | P2 | `LocalSnapshotCache` 明文落盘（SharedPreferences） | 设备丢失/取证场景可读；建议接平台加密存储 |
| ISSUE-09 | P2 | 签名 URL 24 h 有效 | 登出清缓存；可缩短 TTL 或改为按需签名 |
| — | P2 | 无重新认证/应用锁 | 建议增加生物识别锁（隐私优先产品应有） |
| — | P3 | 无速率限制的客户端重试 | 服务端已有 42501/23505 幂等兜底 |

---

## 7. 结论

**安全维度 PASS（生产只读 25/25 + 本地栈实测）**：越权路径全部被 RLS/ACL 拦截，Realtime 不再广播未解锁答案，通知不含答案正文，APK 不含本地环境与密钥。
**隐私维度 PARTIAL**：明文快照与 24 h 签名 URL 属可接受但可改进项；无应用锁。未发现高危漏洞。
