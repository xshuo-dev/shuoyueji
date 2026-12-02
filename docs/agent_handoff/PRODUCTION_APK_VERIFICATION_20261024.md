# 正式 Android APK 交付记录（2026-10-24 最终版）

状态：**已构建、已验签、可安装；未公开分发。** 真机体验由用户自行完成。

## 1. 交付产物

| 项 | 值 |
|---|---|
| 路径 | `F:\Between-Us\dist\Shuoyueji-Production-Android-arm64.apk` |
| 大小 | 40,255,427 B |
| SHA-256 | `397b225de510db7679b9e43cebf979ceb6518ad7c0b1ef58424ed843057b68e9` |
| versionName | 0.3.0 |
| versionCode | 4010（> 历史正式版 0.1.6+4007） |
| applicationId | `com.peakvision.between_us` |
| 应用名 | 烁悦纪 |
| minSdk / targetSdk | 24 / 36 |
| 签名证书 SHA-256 | `61277bce57e38eb049dc525d5ea2b62247099279070ec27ceacb949c0f315b75` |
| 证书兼容 | 与历史正式包完全一致（可覆盖升级） |
| 签名方案 | APK Signature Scheme v2 验证通过 |

版本说明：本地功能已包含 v0.1.7（想你了/心情/每日问答）至 v0.3.0（年度报告/节日/回忆导出），沿用 0.1.6 版本名会错误描述交付范围，因此版本提升为 **0.3.0+4010**；versionCode 严格大于用户已安装的 4007，签名与包名未变。

## 2. 构建配置与安全扫描

- 生产 Supabase：`https://jkkwbguoslsndjepcrlw.supabase.co`（东京）。
- 通过 `--dart-define` 注入 `SUPABASE_URL` 与客户端 publishable/legacy anon key；密钥未写入仓库、未在日志输出。
- `libapp.so` 字符串扫描：
  - production URL：存在
  - `10.0.2.2` / `127.0.0.1`：**不存在**
  - `service_role` / `sb_secret_`：**不存在**
- Release 启动守卫保留：release 模式缺少显式 cloud 配置会直接报错。

## 3. 构建与校验命令

```powershell
flutter build apk --release --target-platform android-arm64 `
  --dart-define="SUPABASE_URL=https://jkkwbguoslsndjepcrlw.supabase.co" `
  --dart-define="SUPABASE_ANON_KEY=<从安全存储读取，不写入仓库>"

apksigner verify --print-certs dist\Shuoyueji-Production-Android-arm64.apk
Get-FileHash dist\Shuoyueji-Production-Android-arm64.apk -Algorithm SHA256
```

## 4. 工程质量门禁

- `flutter analyze`：No issues
- `flutter test -j 1`：**615 PASS / 0 SKIP / 0 FAIL**
- 包名/应用名/versionName/versionCode/签名证书均通过 aapt/apksigner 校验

## 5. 未执行事项

- 未在真机安装；用户自行安装体验（用户明确授权跳过发布前真机测试）。
- 未上传应用商店、未创建公开下载链接、未公开分发。
- 未包含任何服务端特权密钥或本地开发地址。

## 6. 历史产物

- 旧 `dist/Between-Us-0.1.6-烁悦纪-production-arm64-signed-20261024.apk`（SHA-256 `c8b96883…71e2`）保留，但**已被本 0.3.0 包取代**，请勿分发旧包。
