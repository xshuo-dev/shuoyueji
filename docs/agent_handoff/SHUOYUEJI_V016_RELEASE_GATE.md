# 烁悦纪 v0.1.6 · 正式发布门禁

日期：2026-10-24 ｜ 阶段：v0.1.6 ｜ 根目录：`F:\Between-Us`

状态图例：PASS / FAIL / BLOCKED / NOT TESTED

---

## 1. 门禁目标

v0.1.6 的正式包必须满足：正式 release keystore 签名、包名与中文名正确、versionCode 递增、可覆盖安装、云端可用性明确。生产迁移不在本门禁内执行（见 `PRODUCTION_MIGRATION_APPROVAL_20261024.md`）。

## 2. 签名与产物

| 项 | 结果 |
|---|---|
| keystore | 仓库外 `F:\between-us-keystore\between-us-release.jks`（存在，未提交） |
| `android/key.properties` | 存在且被 `.gitignore` 忽略；构建脚本在缺少它时拒绝 release 构建（不回退 debug 签名） |
| 签名校验 | `apksigner verify --print-certs`：**Verified**，v2 签名，DN `CN=PeakVision Between Us, OU=App, O=PeakVision, L=Wuhan, ST=Hubei, C=CN`，证书 SHA-256 `61277bce57e38eb049dc525d5ea2b62247099279070ec27ceacb949c0f315b75` |
| v1 签名 | false（AGP 默认只开 v2；Android 7+ 可安装，符合当前 minSdk 24） |
| 包名 / 名称 | `com.peakvision.between_us` / 应用名「烁悦纪」 |

### 2.1 构建产物

| 版本 | 产物 | 大小 | SHA-256 |
|---|---|---|---|
| 4006 | `dist/release-gate/between_us-0.1.6+4006-release.apk` | 79,193,425 B | `e0ce566bc76d8524803a4c65cfe654588e75c1a4f35590548db704b0f20b1083` |
| 4007 | `dist/release-gate/between_us-0.1.6+4007-release.apk` | 79,193,425 B | `237218c81cabbe43cda1a8561b4662830026c05ee95d1165f0e0c5ef8fa12266` |

两者 `aapt dump badging` 均为 `versionName='0.1.6'`，versionCode 分别为 4006 / 4007；`dist/` 被 `.gitignore` 忽略，产物不上传 Git。

## 3. versionCode 递增

`pubspec.yaml`：`0.1.6+4006` → `0.1.6+4007`（本轮已提交）。Android 侧 `versionCode = flutter.versionCode`，实测 4007 包为 `versionCode='4007'`。

## 4. 覆盖安装验证

在独立 AVD `shuoyueji_release_gate`（Android 35，x86_64，与既有两台模拟器隔离）上执行：

| 步骤 | 结果 |
|---|---|
| 安装 4006 release | **PASS** — `adb install` Success，`versionCode=4006`，启动 `MainActivity` 正常 |
| 写入本地状态 | **PASS** — 首次启动生成 `files/profileInstalled`、`files/home_covers/` 等；额外写入 `files/release_gate_marker.txt`（内容 `release-gate-4006`，SHA-256 `8df99d28…`） |
| `adb install -r` 4007 release（同签名、更高 versionCode） | **PASS** — Streamed Install Success，无需卸载 |
| 校验 versionCode=4007、应用数据保留 | **PASS** — `dumpsys package`：`versionCode=4007 versionName=0.1.6`；marker 内容与哈希不变；`profileInstalled` 哈希不变；升级后 `MainActivity` 正常 resumed，启动截图 `dist/release-gate/gate_4007_upgraded.png`（196,290 B） |

说明：升级会重建 `cache/oat_primary/base.art`（DEX 缓存，属系统缓存目录），不影响 `files/` 用户数据；测试用 AVD 在验证后已删除，既有两台模拟器未被改动。

> 不能用现有两台调试包模拟器直接验证：当前安装的是 **debug 签名**，release 包与 debug 包签名不同，Android 会拒绝覆盖安装（必须先卸载，会清除数据）。因此使用独立 AVD，不触碰既有模拟器数据。

## 5. 云端可用性

| 项 | 状态 | 说明 |
|---|---|---|
| 东京生产项目 | BLOCKED | 迁移 `20261023190000` / `20261024120000` 未推送（待批准，方案见 `PRODUCTION_MIGRATION_APPROVAL_20261024.md`）；无 VPN 访问云端仍是既有遗留 |
| 本 release 包后端 | 本地栈 `10.0.2.2:54321` | 本轮门禁包用于签名/升级验证，不指向生产；正式上架包需在获得云端配置与迁移批准后另行构建 |

## 6. 门禁结论

- 签名、包名、版本号、产物哈希：**PASS**。
- 覆盖安装（4006 → 4007，正式签名、数据保留）：**PASS**。
- 云端可用性：**BLOCKED**（迁移与网络两个既有阻塞项，未擅自处理；迁移审批包已准备好）。
- 结论：本机可验证的 v0.1.6 发布门禁全部通过；对外发布仅差云端迁移批准与正式环境后端配置。

## 7. 已知限制

1. release 包当前指向本地 Docker 栈（编译期未注入云端 URL/Key），仅用于门禁验证，不能作为对外安装包。
2. `dist/release-gate/` 仅本机留存，未提交 Git；如需归档请复制到仓库外安全位置。
3. keystore 备份与口令管理不在本包范围内，仍需用户自行保证（丢失将无法覆盖升级）。
