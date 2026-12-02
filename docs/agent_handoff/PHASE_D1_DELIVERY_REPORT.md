# Phase D1 交付报告

日期：2026-10-26
项目：`F:\Between-Us`
执行记录：`docs/agent_handoff/PHASE_D1_EXECUTION.md`

## 1. 执行日期

2026-10-26 14:55–15:05（Asia/Shanghai）

## 2. Git Commit

`master` / `0a24543`（Phase D1 未修改业务代码）

## 3. 生产项目

`jkkwbguoslsndjepcrlw` / `between-us` / Northeast Asia (Tokyo)

## 4. 生产迁移台账

**43/43**；评论迁移 `20261026100000` 与通知迁移 `20261026130000` 均已应用；无新增迁移。
本阶段生产只读，无 SQL 写入、无 RLS/函数/Publication 修改。

生产只读数据核对（`pg_dump` 数据快照）：

| 表 | 当前行数 |
|---|---:|
| profiles | 4 |
| couple_spaces | 2 |
| couple_memberships | 4 |
| plans | 12 |
| notes | 16 |
| entry_comments | 17（0 已删除） |
| anniversaries | 5 |
| notifications / preferences / tokens / logs | 0 / 0 / 0 / 0 |

结构直查：通知四表存在；`notifications` 14 列 + RLS；9 条通知相关策略；5 个通知触发器；
`create_partner_notification` 对 authenticated EXECUTE=false；`notify_entry_comment` 无
`left(new.body,300)` 正文复制；评论表 parent/reply/deleted 三列存在。

## 5. Production Publication 查询结果

直接只读查询 `pg_publication_tables`：

```
supabase_realtime | public | notifications
```

**PASS。** notifications 已在 Realtime publication 中。

## 6. 隔离环境通知端到端测试

使用本地隔离 Supabase 和虚构用户 A/B/C（A/B 情侣，C 非成员），真实 REST + Realtime：

| 项目 | 结果 |
|---|---|
| A 评论 B 的计划 → B 收到评论通知 | PASS；`body=""` |
| B 回复 A → A 收到回复通知 | PASS；`body=""` |
| 新计划通知 | PASS |
| 新随记通知 | PASS |
| B Realtime 收到通知 INSERT | PASS；事件 body 为空 |
| 未读数增加 | PASS（2 条未读） |
| 单条标记已读 | PASS（未读 2→1） |
| 全部已读 | **NOT TESTED** |
| 分页 limit/offset | PASS |
| C 非成员读取评论/通知 | `[]` / `[]` PASS |
| 删除评论后通知仍存在且无正文 | PASS |
| 删除父评论后回复保留 | PASS |
| 通知目标被删除后的点击 | **NOT TESTED** |
| 离线偏好同步/断线重连 | **NOT TESTED** |

证据：`dist/phase_d1_e2e_output.txt`、`dist/phase_d1_e2e_results.json`

## 7. 评论隐私回归

- 评论/回复通知不持久化正文（REST/Realtime/SQL 实际结果 body 为空）；
- 父评论删除后 body=`[deleted]`，回复保留且 parent 关系保留；
- 消息中心与 Realtime UPDATE 不出现原文（前轮与隔离 E2E）；
- 删除后刷新/重启不恢复旧正文由 Widget 测试 + 本地 tombstone 逻辑覆盖；
- 生产无测试评论/通知写入，生产隐私行为未做写入型验证。

状态：**PASS（隔离与自动化）；生产运行时 NOT TESTED。**

## 8. Realtime 验证

- 合法成员 B 收到通知 INSERT，payload `body=""`；
- 非成员 C 无事件；
- UPDATE.old 不包含正文（前轮实测）；
- 断线重连/重放：**NOT TESTED**。

## 9. Flutter analyze/test

- `flutter pub get`：完成
- `flutter analyze`：No issues
- `flutter test -j 1`：**635 PASS / 0 SKIP / 0 FAIL**
- 未删除有效断言，未跳过测试。

## 10. APK 版本

**0.3.7+4017**（旧 0.3.6+4016 保留未覆盖）

## 11. APK 路径

`F:\Between-Us\release-delivery\ShuoYueJi-Phase-D1-Release-Candidate.apk`

## 12. APK 大小

**40,648,484 bytes**

## 13. APK SHA256

`30DA6FB96EEC1BAD53E8541A1C00607AB4B3E616A21FD4BC35EB80CDAD1B19ED`

## 14. 签名证书 SHA256

`61277bce57e38eb049dc525d5ea2b62247099279070ec27ceacb949c0f315b75`

与既有正式证书一致；applicationId `com.peakvision.between_us`；App 名称「烁悦纪」；versionCode 4017。
APK 内未发现本地测试地址或 service_role 密钥；生产 URL 已核验。

## 15. 模拟器安装结果

- 新建干净 AVD `between_us_release_test`（API 35，x86_64）；
- 安装 x64 release 构建：**Success**；
- 启动：`topResumedActivity=com.peakvision.between_us/.MainActivity`；
- 无 FATAL EXCEPTION；
- 登录页布局正常，品牌/奶油玫瑰配色正常；
- 截图：`release-delivery/Phase-D1-emulator-launch.png`；
- 未登录，未进入消息中心；登录后的消息中心/通知权限/系统通知 **NOT TESTED**。

## 16. vivo/Redmi 真机测试状态

**NOT TESTED。** 本机没有 vivo/Redmi 真机连接；不得把模拟器结果当作真机结果。

真机清单见第 18 节。

## 17. 生产真实业务验收状态

**NOT TESTED（未获写入授权）。**
未在生产创建测试评论、计划、随记、通知或已读数据；未执行生产写入型 E2E。

## 18. vivo/Redmi 真机测试清单

在两台手机分别执行并记录：

1. 安装 APK；
2. 覆盖升级旧版（确认 versionCode 上升）；
3. 登录（使用用户自己的真实账号，不由发布方创建测试数据）；
4. 情侣绑定/确认当前空间；
5. 一方创建评论；
6. 另一方回复评论；
7. 打开首页铃铛进入消息中心；
8. 核对未读数量与 99+；
9. 单条/全部标记已读；
10. Android 13+ 通知权限允许/拒绝；
11. App 前台时收到本地系统通知并点击跳转；
12. App 后台时观察通知（远程推送未部署，不得要求 PASS）；
13. 锁屏时观察通知（同上）；
14. 强制停止/进程回收后观察通知（同上）；
15. 杀进程重启 App、断网恢复后检查消息中心与未读状态。

后台/锁屏/进程回收的远程通知当前**未实现**，只能标记 NOT TESTED/NOT SUPPORTED，不能标记 PASS。

## 19. 未完成事项

- 真机 vivo/Redmi 全流程；
- Android 13+ 权限、Channel、图标、点击/冷启动、通知重复抑制的真机验证；
- 生产真实账号写入型 E2E（需额外授权与清理方案）；
- 全部已读、离线偏好同步、断线重连、复杂分页；
- 后台/锁屏远程推送、Cron、FCM/厂商推送（未接入）；
- 本轮未发布 APK、未发送 QQ。

## 20. 下一阶段建议

1. 用户用两台真机执行第 18 节清单；
2. 如需生产写入型验收，单独提交最小测试方案（测试账号、数据范围、清理与审计）；
3. 在真机验收前不要把 0.3.6 旧候选包作为正式版；
4. Phase D2 再评估后台远程推送、Cron 与商店发布，不与本轮 D1 混淆。

## 最终完成标准

**Phase D1：PARTIAL。**

- 生产结构/Publication 只读验收：PASS；
- 隔离环境通知 E2E：PASS（未测项已列出）；
- 评论隐私回归：PASS（隔离/自动化）；
- Flutter analyze/test：PASS；
- 新版签名候选 APK：PASS；
- 模拟器安装/启动：PASS；
- vivo/Redmi 真机、Android 系统通知运行时、生产写入型 E2E：**NOT TESTED**。

候选包已生成，但不能表述为完整正式发布包。
