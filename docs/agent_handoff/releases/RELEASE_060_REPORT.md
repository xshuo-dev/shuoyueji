# v0.6.0 数据长期保障版 发布报告

* 版本：`0.6.0+6600`
* 基线：`0.5.0+6500`（784 项测试全绿，APK SHA-256 `8bf8fed4…5af7`）
* 结论：**RELEASE READY（本地门禁 + 独立 APK + 导出独立校验全部通过；真机 = NOT TESTED；无生产迁移）**

## 一、目标与本版边界

m02380 对 v0.6.0 的要求：用户主动触发的私密数据导出与导出安全、恢复验证、同步健康中心、迁移兼容。

三条硬边界：

1. **零数据库变更**：没有新表/字段/索引，因此没有迁移文件，也没有需要审批的生产迁移阻断项；
2. **零第三方依赖**：`pubspec.yaml` 依赖未变（无 `archive`/`crypto`/`share_plus`），导出全部在本机、用既有包完成；
3. **零上传**：导出与健康中心都不发网络请求（健康中心的重试复用仓库层 outbox 重放，走既有 RLS）。

## 二、导出设计

| 维度 | 设计 |
| --- | --- |
| 触发 | 设置 →「数据与隐私」→「导出数据」，先弹确认框说明「包含私密数据 / 不上传第三方 / 可随时删除」 |
| 数据来源 | `PlansNotesRepository.fetchNotes/fetchPlans`（已受 RLS 与当前空间约束），每类上限 200 条 |
| 产物 | `<应用文档目录>/exports/<yyyyMMdd-HHmmss>/manifest.json` + `entries.json` |
| manifest 字段 | `format_version`(1.0)、`product`、`exported_at`、`couple_space_id`、`counts`、`image_references`、`checksum_algorithm`(fnv1a64)、`checksum`、`files`、`includes`、`excludes`、`privacy_notice` |
| 完整性 | `entries.json` 的 FNV-1a/64 写入 manifest；页面上显示校验值；可用独立脚本复算 |
| 排除项 | 未解锁的每日问答伴侣答案、图片二进制（只有对象路径）、登录凭证/token/密钥 |
| 界面反馈 | 条数、图片引用数、文件与总字节、校验值、完整路径（可选中复制）；失败显示 `ErrorState` + 重试 |

**为什么不做 zip / 加密**：依赖中没有 `archive`（不引入新包是本任务的既有约束），自己实现压缩/加密属于「自制密码学」，明确禁止。因此导出为两个 UTF-8 JSON 文件，并在 manifest 的 `privacy_notice` 中提示用户自行妥善保管。

## 三、恢复验证（隔离执行）

1. 用例 `test/data_export_test.dart` 中的样例导出把真实文件写到仓库外目录；
2. `F:\Between-Us-QA-V2-Work\release\verify_export.py`（Python 独立实现 FNV-1a/64，与 App 无共享代码）校验该目录：

```
[PASS] manifest exists / entries exists / format_version 1.0 / space id / exported_at
[PASS] files list complete / entries is a list
[PASS] counts match entries ({'plan': 1, 'note': 2} vs {'plan': 1, 'note': 2})
[PASS] image references match (1 vs 1)
[PASS] checksum matches bytes (c32bb8e26978d70d vs c32bb8e26978d70d)
[PASS] no sensitive fields / no signed urls / entries sorted newest first
TOTAL 13 checks, 13 passed, 0 failed
VERIFY=OK
```

**注意**：这是「导出文件可被独立解析且内容自洽」的验证，不是「生产数据恢复演练」。生产恢复需要独立权限与回滚设计，本版未执行、也不应执行。

## 四、同步健康中心

* 数据来源全部是本地状态：`WriteOutbox.shared.entries()`（按当前账号 + 当前空间过滤）、草稿计数、图片上传计数（可注入）。
* 展示：待同步记录数、多次失败数（`attempts >= 3`）、本地草稿、图片上传（待传/失败）、最近同步时间（相对时间）。
* 「立即重试」：调用仓库层 `fetchPlans(limit: 1)` 触发 outbox 重放——**重放会重新经过 RLS 授权**，因此离开空间后队列中的写入不可能落到新空间。
* 隐私：只显示计数与相对时间，不显示正文、token、签名 URL。

## 五、迁移兼容

| 起版本 | 目标 | 依据 |
| --- | --- | --- |
| 0.3.7 / 0.3.8 / 0.3.9 | 0.6.0 覆盖升级 | versionCode 6600 > 6018/6019/…；同一签名证书；0.4.0–0.6.0 期间**没有任何数据库结构变更** |
| 0.4.0 / 0.4.1 / 0.5.0 | 0.6.0 覆盖升级 | versionCode 递增（6400 < 6401 < 6500 < 6600）；同证书；无 schema 变更 |

「覆盖升级不清数据」由两点保证：Android 覆盖安装本身保留应用数据目录；本版没有删除/清空任何本地存储（`WriteOutbox`、`ComposerDraftStore`、`MediaCache`、快照缓存均只在账号切换/退出登录时按键清理）。**真机覆盖安装未执行 → NOT TESTED**。

## 六、门禁与 APK

| 项 | 结果 |
| --- | --- |
| `flutter analyze` | `No issues found! (17.2s)` |
| `flutter test -j 1` | **798 passed, 1 skipped**（skip 为需要 `EXPORT_SAMPLE_DIR` 的样例导出用例） |
| 导出独立校验 | 13/13 PASS，`VERIFY=OK` |
| APK | `dist/releases/0.6.0/ShuoYueJi-v0.6.0+6600-arm64-release.apk`，40,911,524 B |
| SHA-256 | `2956443b4d4a2679739bbdc22af9f4796ab580f5b60b9393c81541e54efc981a` |
| versionCode / versionName | 6600 / 0.6.0 |
| APK 标识 | `com.peakvision.between_us`、label 烁悦纪、targetSdk 36、abi arm64-v8a/armeabi-v7a/x86_64 |
| 签名 | apksigner `Verifies`，v2 scheme；证书 SHA-256 `61277bce…15b75`（与前六版一致） |
| 旧包 | 未覆盖（0.4.0/0.4.1/0.5.0 与 `release-delivery/*` 的 mtime 未变） |

## 七、剩余风险与未完成项

1. **导出范围有限**：评论、纪念日、每日问答历史未纳入导出。原因：评论需按每条 entry 拉取（成本高）、纪念日与问答分别在不同仓库，纳入会显著扩大回归面。建议后续版本引入统一的导出数据源接口。
2. **校验非密码学**：FNV-1a/64 只能发现意外损坏，不能防篡改。若需防篡改，必须引入成熟依赖（`crypto`）而非自制实现。
3. **无压缩/无加密归档**：无 `archive` 依赖；export 是明文 JSON，manifest 已明示「含私密数据」。
4. **图片未随导出**：只有对象路径；对象路径在 Storage 内的可见性仍受 RLS 约束，脱离 App 无法直接打开。
5. **同步健康中心图片上传计数**依赖注入源；默认可注入但生产路径暂未接入 `CoverUploadQueue`，页面显示 0（诚实标注，不伪造数据）。
6. **真机**：vivo / Redmi 未连接 → **NOT TESTED**。

## 八、下一步

四版本（0.4.0 → 0.6.0）已全部产出独立 APK 与报告；最终集成验收见 `FINAL_INTEGRATION_ACCEPTANCE.md`（结论 `RELEASE PARTIAL`：唯一缺口是真机验收与生产网络联调）。
