# 烁悦纪 v0.1.6 交付报告

日期：2026-10-23 ｜ 依据：`QODER_TASK.md` / `QODER_MASTER_PROMPT.md`（V2.0 交接包）

状态图例：PASS = 有实测证据；FAIL = 实测不通过；BLOCKED = 被外部条件阻塞；NOT TESTED = 未测试（附原因）。

---

## 1. 交付物

| 项 | 值 |
|---|---|
| 正式 APK | `dist/Between-Us-0.1.6-烁悦纪-release-arm64-signed.apk` |
| 大小 | 37,813,983 字节 |
| SHA-256 | `ee99a32fcd77f3f2b0359b5a1f5d31e35bba4cf829522cac6ef5137b87159eeb` |
| versionName / versionCode | 0.1.6 / 6006（4006 + arm64 split 偏移 2000） |
| 签名证书 SHA-256 | `61277bce57e38eb049dc525d5ea2b62247099279070ec27ceacb949c0f315b75`（与 v0.1.5 同证书） |
| 保留旧版 | `dist/Between-Us-0.1.5-烁悦纪-release-arm64-signed.apk`（SHA-256 `9d362ff5415a8c5dd1f71e4c7f7acaeec2436c474e230397d529d84ecf5262ae`，未删除） |
| 后端指向 | 云端 `https://jkkwbguoslsndjepcrlw.supabase.co`（东京），经 `lib/arm64-v8a/libapp.so` 二进制字符串核验：云端 URL 出现 7 次，`10.0.2.2` 出现 0 次 |
| 包名 | `com.peakvision.between_us`（未变） |

## 2. 质量门禁

| 门禁 | 结果 | 证据 |
|---|---|---|
| `flutter analyze` | PASS | “No issues found! (26.1s)” |
| `flutter test -j 1` | PASS | “00:56 +400 ~3: All tests passed!” |
| 正式签名 | PASS | apksigner 验证通过，证书指纹与 v0.1.5 一致 |
| 原位升级回归 | PASS | 见 §7 |

## 3. P0-A 应用图标（锁定图原样使用）— PASS

- 唯一设计源：`assets/icons/app_icon_final_locked.png`，SHA-256 `648443e065a272dddeb60d20dcd1590972881588f80499ab94fb9dd27a9aaee7`（交付前重新核验一致）。
- 未做任何 AI 重绘/美颜/滤镜/改色/重构图；仅做 Android 强制尺寸采样与安全区留白（技术适配）。
- `mipmap-mdpi/hdpi/xhdpi/xxhdpi/xxxhdpi/ic_launcher.png` = 48/72/96/144/192 px，逐尺寸核验。
- 自适应图标 `mipmap-anydpi-v26/ic_launcher.xml`：背景 `@color/ic_launcher_background`（浅色 #FAF4EF / 深色 #1A1A1A）+ 前景 `@drawable/ic_launcher_foreground`（108/162/216/324/432，含 night 变体）。
- 圆形遮罩实测（Pixel 模拟器启动器）：裁切放大图 `v016_evidence/A_icon_zoom.png`，双方面部完整在圆形安全区内，未被裁切。圆角方形（squircle）遮罩：**NOT TESTED** —— Pixel 模拟器系统使用圆形遮罩，无 squircle 设备可测；前景已按自适应图标 72dp 安全区规范留白，理论安全。
- 主题/单色图标：资源中无 `<monochrome>` 元素，Android 13+ 主题图标将回退为普通图标 —— **平台限制，已如实记录**；未臆造任何单色品牌元素。
- 启动器抽屉与名称：`v016_evidence/A_launcher_drawer.png`。

## 4. P0-B 应用名称「烁悦纪」— PASS

审计并修正的用户可见入口：

| 位置 | 文件 | 结果 |
|---|---|---|
| 应用标签 | `android/app/src/main/AndroidManifest.xml` `android:label="烁悦纪"` | PASS |
| Dart 侧名称 | `lib/app/app_strings.dart:41` `appName => '烁悦纪'` | PASS |
| 最近任务卡片标题 | `lib/app/between_us_app.dart:42` `MaterialApp.title` | PASS（`v016_evidence/A_recents.png`） |
| 系统应用信息页 | — | PASS（`v016_evidence/A_appinfo.png` 显示「烁悦纪」+ 情侣图标） |
| manifest 占位符 / flavor / Activity label | 全仓检索 | 无残留旧名 |

内部 Dart 包名与 applicationId 按约定保持不变。

## 5. P0-C 首页情侣封面真云端同步 — PASS（本机栈）/ BLOCKED（云端，待迁移授权）

实现：`supabase/migrations/20261023190000_couple_home_cover.sql` + `lib/data/home_cover_repository.dart`、`lib/data/home_cover_cache.dart`、`lib/features/home/home_cover.dart`、`lib/app/app_controller.dart`。

- 数据模型：`public.couple_covers`（每情侣空间一行：object_path / updated_by / updated_at / version>0，FK 级联删除）；私有 bucket `couple-covers`（8 MiB、jpeg/png/webp）；路径按空间 ID 隔离；DB 只存对象路径不存签名 URL。
- 安全：RLS 仅 `is_active_couple_member` 可读；Storage 策略：成员读当前引用对象/自有目录、写仅自有目录、删仅孤儿对象；`set_couple_cover`/`clear_couple_cover` 为 SECURITY DEFINER 并校验 auth、路径形态、上传者身份与成员关系；仅授予 authenticated。
- 一致性：上传失败不写 DB 指针；元数据写入经 RPC 校验对象存在；last-write-wins（version 递增）。
- 端侧状态机：上传中 / 同步中 / 已同步 / 失败可重试 / 离线显示缓存；未完成前不显示「已同步」。
- 刷新时机：Realtime 订阅封面元数据 + 冷启动、会话恢复、回前台、断线重连均重新拉取；登出/解绑释放订阅与缓存。
- 隐私：上传前压缩并剥离 EXIF。

**实测证据（详细矩阵见 `SHUOYUEJI_V016_SYNC_TESTS.md`）：**

- A→B 实时：`v016_evidence/B_v5_realtime.png`（B 前台未操作，A 发布 v5 青色封面后自动出现并显示「已同步」；DB version=5，updated_by=XiaoA）。
- B→A 实时：`v016_evidence/A_v6_realtime.png`（反向同样成立；DB version=6，updated_by=XiaoB）。
- 离线冷启动显示缓存封面、断线重连恢复、登出/解绑清理：均在本机 Docker Supabase 栈实测通过。
- 测试数据已全部清理（两模拟器相册 + 本机栈 `couple_covers` 行与 7 个存储对象），清理后冷启动显示诚实占位图：`v016_evidence/A_clean_coldstart.png`。

**云端状态：BLOCKED。** 迁移尚未推送到东京生产项目（涉及生产 schema/RLS/Storage，按交接纪律需先获书面授权）。授权请求见本文 §9。在未推送前，云端构建的封面功能按设计优雅降级为无封面占位（已在 v0.1.6 云端正位升级后实测确认，见 §7 图 `v016_evidence/A_v016_loaded.png`，无崩溃、无误报「已同步」）。

## 6. P1-C 浪漫花瓣动效 — PASS

锁定视觉规格落实：奶油玫瑰氛围、低密度玫瑰粉花瓣 `#E8B3BF`、可见 6–10 片（面积自适应）、单次下落 10–18s、尺寸 8–16dp、不透明度 25%–55%、轻柔摆动+慢速旋转、无急转/闪烁/弹跳。

- 技术：CustomPainter + RepaintBoundary + IgnorePointer；尊重 `MediaQuery.disableAnimations`；TickerMode 关闭/退后台即停帧；dispose 释放；关闭时零开销（不挂树）。
- 开关：设置与更多 → 浪漫花瓣动效，SharedPreferences 持久化。
- 详细 QA 见 `SHUOYUEJI_V016_ANIMATION_QA.md`；证据：`A_petals_off_setting.png` / `A_petals_off_home.png`（关闭后零花瓣）/ `A_petals_off_after_restart.png`（强停冷启动后仍关闭）/ `A_petals_back_on.png`（重新开启恢复）。

## 7. 原位升级回归（v0.1.5 → v0.1.6）— PASS

不卸载、不清数据，`adb install -r` 覆盖安装：

1. 模拟器 A 安装 v0.1.5 正式包（云端指向），密码登录真实云端账号（他）；首页加载 85 天/相识纪念日数据：`v016_evidence/A_login_result2.png`。
2. `adb install -r` 覆盖 v0.1.6 → Success，versionCode 4004→6006、versionName 0.1.6（dumpsys 实测）。
3. 重新启动：**会话保留**，直接进入首页，数据正常加载，花瓣按设置播放：`v016_evidence/A_v016_session.png` → `A_v016_loaded.png`。
4. 云端封面按预期降级为占位图（云端迁移未推送），无崩溃、无错误提示误报。

## 8. 已知限制（如实声明）

1. **无 VPN/代理环境访问 Supabase 云端仍不通** —— 交接包已列为已知项，本版未修复也未声称修复。
2. 离线冷启动且本地无缓存时，签名行仍显示「我 ♥ 等待另一半加入」，待重连后纠正。
3. 无 `<monochrome>` 单色图标资源，主题图标回退普通图标（平台限制，见 §3）。
4. squircle 遮罩未实测（无对应设备），圆形遮罩已实测通过。
5. 云端封面同步需待迁移 `20261023190000_couple_home_cover.sql` 获批并推送后方可启用；推送前云端构建封面显示占位/缓存。

## 9. 待授权事项

- **云端迁移推送**：将 `supabase/migrations/20261023190000_couple_home_cover.sql` 推送至东京生产项目 `jkkwbguoslsndjepcrlw`（新建表/私有 bucket/RLS/Storage 策略/两个 RPC/Realtime publication，全部幂等、纯增量，不触碰现有表与数据）。迁移全文已在仓库中可审。
- 仍超出 v0.1.6 范围的既有待办：云端邮件模板与两个 Edge Function（#20）、真机双机联测（#21）、计划卡 ⋯ 菜单 + 1.3× 字体补测（#68）。

## 10. Git 提交（可审计）

| 提交 | 内容 |
|---|---|
| `feat(cover)` | 封面云端同步：repository/cache/UI/controller + 迁移 + 测试 |
| `feat(petals)` | 花瓣动效：painter/设置开关/持久化 + 测试 |
| `docs(handoff)` | 本报告 + 同步测试矩阵 + 动效 QA + 证据截图 |

未提交（按交接纪律排除）：`ShuoYueJi_A1_Codex_Kit/`、`docs/design_kit/`、`assets/icons/app_icon_couple_v2.png`。
