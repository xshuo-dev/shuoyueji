# v0.6.3 私密备份加密报告（SECURE_EXPORT_063_REPORT）

基线：v0.6.2+6602 → 交付：v0.6.3+6603
日期：2026-11-02
结论：**加密导出已实现并通过全部本地门禁；真机运行时与生产联调仍未验证 → RELEASE PARTIAL**

---

## 1. 加密算法与库

| 项目 | 取值 | 依据 |
| --- | --- | --- |
| AEAD | AES-256-GCM（128-bit tag） | 行业标准认证加密，篡改可检测 |
| KDF | Argon2id（`ARGON2_VERSION_13`） | 抗 GPU 的内存硬 KDF，RFC 9106 推荐 |
| 随机源 | `dart:math` 的 `Random.secure()`（OS CSPRNG） | salt 16 B、nonce 12 B 每次随机 |
| 实现库 | `pointycastle ^4.0.0`（`AESEngine`、`GCMBlockCipher`、`Argon2BytesGenerator`） | 经过审查的成熟纯 Dart 密码库；不自写 AES、不自设计算法 |
| 哈希 | `crypto ^3.0.7`（SHA-256） | 仅用于 manifest/entries/附件的完整性摘要，**不用于口令派生** |

显式**未做**：固定密钥、固定 nonce、`SHA-256(password)` 当密钥、口令写日志、口令硬编码、把口令上传服务端。

## 2. KDF 参数与选型

生产默认（`kDefaultArgon2*`）：**m = 19456 KiB（19 MiB）、t = 2、p = 1**，salt 16 B 随机。

- 参考 OWASP 对 Argon2id 的最低建议（19 MiB / t=2 / p=1），在移动端约数百毫秒量级，兼顾安全与可用。
- 参数随文件保存并被认证：`header.kdf = {name, m, t, p, salt}` 参与 AAD，改动任一字段 → 解密失败（已实测，见 §6）。
- 单元测试用弱参数（64 KiB / t=1）以保持毫秒级；另有 1 条“生产默认参数”往返测试覆盖真实参数。
- 解码校验 `assertSane()`：memory 8 KiB…1 MiB、t 1…32、p 1…16，拒绝异常头。

## 3. 备份格式（`.syjbackup`，version 1）

```
magic       9 B   "SYJBACKUP"
version     1 B   0x01
headerLen   4 B   大端
header      N B   UTF-8 JSON（唯一明文部分）
payloadLen  4 B   大端
ciphertext + tag        （AES-256-GCM）
```

header 仅包含：`format`、`version`、`kdf{name,m,t,p,salt(b64)}`、`cipher{name,nonce(b64),tagBits}`。

- **AAD = magic‖version‖headerLen‖header**：任何 KDF/算法/nonce 元数据篡改都会导致认证失败。
- 外部明文不含情侣姓名、空间 ID、照片路径、正文或记录条数。
- 敏感内容（manifest、entries.json、图片与附件字节）**全部位于密文内**。

密文内的载荷（`SecureBackupPayload`）：

```
{ format:"syjbackup-inner", version:1, app_version, exported_at, couple_space_id,
  manifest:{...}, entries:[...], entries_json:"<原始 entries.json 文本>",
  attachments:[{path, sha256, bytes(base64)}] }
```

`entries_json` 携带**原始**的漂亮格式文本，因为 manifest 的 `checksum.entries.json` 是在那份字节上算的；重编码后必然不同，否则会造成假 `checksumMismatch`。

## 4. 口令处理机制

- 进入路径：设置 → 数据与隐私 → **加密导出**（`secure-export-entry`）。
- 两个 `TextField`（`obscureText`，禁用 autocorrect/suggestions）：口令 + 确认。
- 校验顺序：空/全空白 → `emptyPassword`；长度 < 10 → `weakPassword`；两次不一致 → `passwordMismatch`。**任一失败都不触碰文件系统**（已用 widget 测试断言目录内无任何文件）。
- 口令只存在于内存（`String` 局部变量），导出结束/失败后立刻 `clear()` 两个 controller。
- 口令不写日志、不进 SharedPreferences、不进文件名、不上传。
- UI 明确提示：「密码不会上传，也不会被保存。忘记密码将无法恢复这份备份。」

## 5. 明文清理机制

导出流程（`EncryptedExportFlow.run`）：

1. 分页读取五类记录（`fetchAll` 到 `complete`），任何一类 `failure/end` 不完整 → 立刻返回 `incomplete`，**不写任何文件**。
2. 在 `<documents>/exports/.staging-<stamp>/` 生成明文包（`manifest.json`、`entries.json`、`attachments/*`）。
3. 组装 payload 并 `verify()`（entries 摘要 + 每个附件 sha256）。
4. 加密 → 写 `<documents>/backups/between-us-<stamp>.syjbackup.part`。
5. **回读 `.part` 并用同一口令解密 + `verify()`**，通过后才 `rename` 为最终文件。
6. `finally`：删除 staging 目录、prune 掉空的 `exports/`（失败时同样执行）、清理 `.part`。

因此：文件存在 ⇒ 完整且已验证；失败/取消/中断/磁盘满 ⇒ 不留下明文，也不留下“成功的坏备份”。磁盘满通过 `osError.errorCode == 28` 识别为 `storage_full`。

## 6. 解密与篡改测试（CLI 级，真实文件）

样本：`export-sample-v6`（五类记录 + 真实 JPEG/PNG 两张）；密文 39,412 B，SHA-256 `ec828f98660edc220a2f0073eb88de2282643e69ff48fc29cde90408f9fd24e8`。

| 场景 | 命令 | 结果 |
| --- | --- | --- |
| 正确口令 | `dart run tool/decrypt_backup.dart` | `DECRYPT=OK entries=7 attachments=2 kdf=argon2id m=19456 t=2 p=1 cipher=aes-256-gcm` |
| 错误口令 | 同上（错口令） | `DECRYPT=FAIL reason=authenticationFailed` |
| 空口令 | 同上（空 stdin） | `DECRYPT=FAIL reason=no-password` |
| 密文篡改（末字节翻转） | 篡改副本 | `DECRYPT=FAIL reason=authenticationFailed` |
| KDF 元数据篡改（`"t":2`→`"t":3`） | 篡改副本 | `DECRYPT=FAIL reason=authenticationFailed` |
| 文件截断（保留前 50%） | 截断副本 | `DECRYPT=FAIL reason=truncated` |
| 其他文件混入 | 任意文本 | `SecureBackupError.notABackup`（单测） |
| 版本不兼容 | 改写 version 字节 | `SecureBackupError.unsupportedVersion`（单测） |

单元层面另覆盖：salt/nonce 每次随机、两次导出密文不同、改空间 ID 密文不同、`entries.json` 与附件摘要不一致时 `checksumMismatch`。

## 7. 隔离恢复结果

解密出的明文目录交给既有五类恢复链路（不接触生产库）：

```
dart run tool/decrypt_backup.dart --in sample.syjbackup --out decrypted
node tools/restore_verify.mjs --verify decrypted
  → TOTAL 25 checks, 25 passed, 0 failed  VERIFY=OK

node tools/restore_verify.mjs --verify decrypted \
  --apply --container qa-v2-test --db qa_with032 --allow-db qa_with032
  → TOTAL 48 checks, 48 passed, 0 failed  VERIFY=OK
```

48 项关键证据：目标库身份校验 6 项（`qa_test` schema 存在、库名白名单、题库 365、空间存在且活跃成员 2、非生产库名）、五类逐项比对（note=2 plan=1 comment=2 anniversary=1 daily_qa=1）、两次重放后行数一致（幂等）、`restored reply points at a restored parent`、`restored reply keeps its reply-to author`、`attachment bytes match manifest sha256 | 2 files`、`restored notes keep their image paths | 2 references`、`database unchanged after rollback`。

工具默认只允许 `qa_nov032`/`qa_with032`；任何不在白名单的库名直接 FAIL，**生产库无法被该工具写入**。

## 8. 未验证项

- vivo / Redmi 真机上的加密导出与解密（设备未连接）→ NOT TESTED
- 生产 Supabase 联调（本机对 `*.supabase.co` 的 TLS 被阻断）→ BLOCKED
- 超低端设备上的 Argon2id 耗时（未做设备基准）
- 导出 1 万+ 条记录的峰值内存（当前按页读取 + 一次性组装载荷，属已知边界）
