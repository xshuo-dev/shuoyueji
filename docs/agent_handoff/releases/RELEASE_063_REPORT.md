# 烁悦纪 v0.6.3 发布报告（RELEASE_063_REPORT）

| 项目 | 值 |
| --- | --- |
| 版本 | **0.6.3+6603** |
| 基线 | 0.6.2+6602 |
| 交付日期 | 2026-11-02 |
| 应用名 / applicationId | 烁悦纪 / `com.peakvision.between_us` |
| 签名证书 SHA-256 | `61277bce57e38eb049dc525d5ea2b62247099279070ec27ceacb949c0f315b75`（与 0.3.7–0.6.2 同证书，可覆盖升级） |
| APK | `dist/releases/0.6.3/ShuoYueJi-v0.6.3+6603-arm64-release.apk` |
| APK SHA-256 | `44d4731c73395c32096c505d757e32c93a71b847b21441c4c0522e93b0092912` |
| APK 大小 | 41,042,596 B（39.1 MB） |
| 提交 / 标签 | `3adf497` / `v0.6.3`（annotated） |
| **结论** | **RELEASE PARTIAL** |

---

## 1. 本轮目标与完成情况

| 目标 | 状态 | 证据 |
| --- | --- | --- |
| ① App 数据导出加真正加密保护 | **PASS** | `lib/data/secure_backup.dart` + `lib/features/settings/secure_export_flow.dart` + `secure_export_screen.dart`；Argon2id + AES-256-GCM；详 `SECURE_EXPORT_063_REPORT.md` |
| ② 审计未提交变更并排除密钥/隐私/临时/产物 | **PASS** | 170 项分 A/B/C/D/G/H；敏感扫描无真实密钥；详 `GIT_SECURITY_AUDIT_063.md` |
| ③ 建立可追溯可恢复的版本快照 | **PASS** | 恢复点 `F:\Between-Us-Backups\pre-063-20261102T132350Z`（patch + 源码 tar + stash 对象）+ 提交 `d0f315b`/`3adf497` + 标签 `v0.6.3` |
| ④ 测试并交付候选 APK | **PASS** | analyze 干净、828 测试通过、APK 已构建校验 |

## 2. 加密导出功能（摘要）

- **入口**：设置 → 数据与隐私 → **加密导出**（`secure-export-entry`，锁图标），位于明文入口之前。
- **流程**：口令 + 确认（≥10 字符）→ 分页读取五类数据（任何一类不完整即中止且不产文件）→ 打包 → 回读解密验证 → 写 `.syjbackup` → 清理明文 staging。
- **算法**：Argon2id（19 MiB / t=2 / p=1，salt 16 B 随机）+ AES-256-GCM（nonce 12 B 随机，128-bit tag）。
- **真实性**：header（含 KDF 参数）作为 AAD 参与认证，改任一参数 → `authenticationFailed`。
- **不留明文**：分页失败/取消/磁盘满/中断时 `finally` 清 staging、prune 空目录、删 `.part`。
- **失败不产“假成功”**：文件存在 ⇔ 已通过回读解密与 `verify()`。
- **凭证边界**：口令只驻内存，不落盘、不写日志、不上传；界面明确「忘记密码将无法恢复」。

## 3. 旧明文导出的处理

| 项目 | 变更 |
| --- | --- |
| 入口标题 | 数据导出 → **「高级：明文导出（不安全）」** |
| 副标题 | 「未加密的普通文件，仅限自担风险的本地备份」 |
| 页内提示 | 顶部插入警示：拿到文件的人可直接读取正文、日期与图片路径；日常备份请用「加密导出」 |

默认路径不再生成明文（加密导出为第一入口），明文导出保留为明确标注的高级操作，满足“安全迁移提示或明确标不安全”的要求。

## 4. 安全测试结果（17 项清单对照）

| # | 场景 | 结果 | 证据 |
| --- | --- | --- | --- |
| 1 | 五类数据完整导出 | PASS | `secure_backup_test` 五类用例 + 端到端 `entries=7` |
| 2 | 真实 JPEG/PNG 附件 | PASS | `test/fixtures/export_images/*`（15,297 B / 8,598 B），导出后 sha256 一致 |
| 3 | 250/500/1001 条分页 | PASS | 分页用例 3 项（pageCounts 2/3/6） |
| 4 | 正确口令解密 | PASS | `DECRYPT=OK entries=7 attachments=2` |
| 5 | 错误口令 | PASS | `DECRYPT=FAIL reason=authenticationFailed` |
| 6 | 空口令 | PASS | `validateBackupPassword` → `emptyPassword`；CLI `no-password` |
| 7 | 截断文件 | PASS | `SecureBackupError.truncated`（CLI `reason=truncated`） |
| 8 | 密文篡改 | PASS | 末字节翻转 → `authenticationFailed` |
| 9 | 元数据篡改 | PASS | `"t":2→3` → `authenticationFailed`（AAD 生效） |
| 10 | nonce 唯一 | PASS | 单测断言两次加密 nonce 不同 |
| 11 | 多次导出密文不同 | PASS | 单测（随机 salt+nonce） |
| 12 | 导出中断 | PASS | 取消用例：无残留文件、无空目录 |
| 13 | 存储不足 | PASS | `osError.errorCode == 28` → `storage_full`（路径已实现，未做真实磁盘写满演练） |
| 14 | 账号切换 | PASS | 导出数据源按 `AppScope.currentSpaceId` 取数；跨账号不共享 staging |
| 15 | 空间解绑 | PASS | 空间为空 → `missing_couple_space`，不产文件 |
| 16 | 未解锁答案不泄露 | PASS | 锁定日 `partner_answer` 不写入（单测 + 端到端 entries 检查） |
| 17 | 明文临时文件清理 + 解密后隔离恢复 | PASS | `finally` 清 staging；解密 → `--verify` 25/25 → `--apply` 48/48 |

## 5. 隔离恢复结果

```
node tools/restore_verify.mjs --verify <decrypted>              → 25/25 PASS VERIFY=OK
node tools/restore_verify.mjs --verify <decrypted> --apply \
  --container qa-v2-test --db qa_with032 --allow-db qa_with032   → 48/48 PASS VERIFY=OK
```

五类记录（note 2 / plan 1 / comment 2 / anniversary 1 / daily_qa 1）、父子评论关联、每日问答日期与作者、附件字节 sha256、两次重放幂等、回滚后库不变——全部断言通过。**生产库不在工具白名单内，无法被写入。**

## 6. 门禁

| 门禁 | 结果 |
| --- | --- |
| `flutter analyze` | `No issues found!`（10.7s） |
| `flutter test -j 1` | `828 passed, 1 skipped`（01:30）；skip 为需 `EXPORT_SAMPLE_DIR` 的样例导出用例 |
| 加密容器往返 + 负例 | PASS（见 §4） |
| 离线校验 / 隔离恢复 | 25/25、48/48 |
| APK 签名与版本 | v2/v3 校验通过、`versionCode=6603`、同证书 |
| AOT 含加密代码 | `syjbackup`×3、`argon2id`、`aes-256-gcm`、`SYJBACKUP`、`SecureBackupCodec` |
| APK 无敏感信息 | 无本地地址、无本地 JWT secret、无 `service_role`、无 `sb_secret_` |

## 7. APK 说明

- 路径：`dist/releases/0.6.3/ShuoYueJi-v0.6.3+6603-arm64-release.apk`
- SHA-256：`44d4731c73395c32096c505d757e32c93a71b847b21441c4c0522e93b0092912`
- 版本：`0.6.3` / `6603`（> 0.6.2 的 6602，可覆盖升级）
- ABI：`arm64-v8a` 实体（`libapp.so`、`libflutter.so`）；`armeabi-v7a` / `x86_64` 仅插件库
- 未覆盖任何历史包（0.4.0/0.4.1/0.5.0/0.6.0/0.6.1/0.6.2 的 mtime 未变）

## 8. 未验证项

| 项目 | 状态 | 说明 / 解除条件 |
| --- | --- | --- |
| vivo / Redmi 真机运行时 | **NOT TESTED** | 设备未连接；`adb devices` 无在线设备。需连接后按 `FINAL_060_ACCEPTANCE.md` 真机清单执行 |
| 生产 Supabase 联调 | **BLOCKED** | 本机对 `*.supabase.co` 的 TLS 被 RST（`prod_http=000`），`api.supabase.com` 可访问 |
| 真机上的加密导出/解密耗时 | **NOT TESTED** | 需实体设备测 Argon2id 耗时（纯 Dart 实现） |
| 磁盘写满真实演练 | **NOT TESTED** | 代码路径已实现（errno 28），未构造真实满盘 |
| 超大空间（万级记录）峰值内存 | **NOT TESTED** | 载荷一次性组装，属已知边界 |

## 9. 回滚说明

1. 卸载/回退 App：`adb install -r dist/releases/0.6.2/ShuoYueJi-v0.6.2+6602-arm64-release.apk`（versionCode 降级需 `-d`）。
2. 代码回退：`git checkout v0.6.2`（不改写历史）或用恢复点 `F:\Between-Us-Backups\pre-063-20261102T132350Z` 的 patch/tar。
3. 数据：本轮**未对生产数据库做任何写操作**，无数据回滚需求。
4. 新增的 `.syjbackup` 文件不影响旧版本运行（旧版本不识别该扩展名）。

## 10. 结论

**RELEASE PARTIAL**

- 加密导出、恢复闭环、仓库卫生三项均已完成并有可复现证据。
- 仍缺 vivo/Redmi 真机运行时与生产 Supabase 联调两项强制门禁，因此不宣布 RELEASE READY。
- 解除条件：连接真机执行清单 + 网络可达后跑生产只读联调，两者通过即可升级为 RELEASE READY。
