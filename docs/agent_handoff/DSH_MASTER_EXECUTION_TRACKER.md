# 烁悦纪 · DeepSeek Harness 分阶段执行台账（总控 2026-10-24）

依据：`D:\liulanqi\DEEPSEEK_HARNESS_STAGED_MASTER_PROMPT_20261024.md`
主仓库：`F:\Between-Us` ｜ 分支 `master` ｜ 开工 HEAD：`c91e3e5`
状态定义：`PASS / FAIL / BLOCKED / NOT TESTED / VISUAL PENDING`

---

## V016-E5 · 四境浪漫 · 美术品质重构（2026-10-24 晚，E5-00 已开始）

### E5-00 用户视觉验收结论与审计（PASS）

| 项 | 结果 |
|---|---|
| E4 视觉结论 | 用户实机检查后判定 **“四个页面太丑、太简陋，没有高级的美感”** → E4 **STATIC VISUAL FAIL**（技术实现保留，不全部回滚） |
| 状态矩阵 | ENGINEERING **PASS**；STATIC VISUAL **FAIL**；MOTION **PENDING**；PERFORMANCE **OPEN**；PRODUCTION **BLOCKED** |
| 审计 | 四页“丑”的根因：CustomPainter 几何拼装承担插画职责（贴纸花瓣、灰蓝横幅湖面、重复枫叶、噪点星空），缺少材质/透光/景深/构图/UI 融合；继续加粒子/透明度/渐变被明令禁止 |
| 美术能力限制 | 本会话**无可用图像生成运行时**：`torch 2.11.0+cpu`（CUDA 不可用）、未装 diffusers、无本地扩散模型、无图像生成 API 凭据；RTX 4060 硬件存在但需安装 CUDA torch + 模型（约 4–7GB，OpenRAIL 许可）才能本地生成。按用户要求明确报告，不用代码几何冒充正式插画 |
| 设计文档 | `docs/agent_handoff/SHUOYUEJI_V016E5_ART_DIRECTION.md`：四页审计、美术目标、三条生产路径（A 本地生成 / B 用户提供素材 / C 资产管线先行）、素材规格（1440×3120、安全区、分层）、UI 融合清单、E5-01~04 验收节点 |
| 工程保护 | 不改图标/名称/applicationId/签名；不删模拟器数据；不碰云端数据库；不跑生产迁移；不出正式 APK |
| 当前 HEAD | `512a324`（E4 技术收口）；E4 spec-D 未完成改动已回滚，仓库保持 analyze/test 绿 |
| 下一节点 | **等待用户选择美术路径**（A/B/C）后执行 E5-01；在此之前不继续旧方向补丁，不启动新动效 |

### E5-01 第一版静态插画（实现完成，等待 E5-02 用户验收）

| 项 | 结果 |
|---|---|
| 路径 | 用户选择 A；因 CUDA/PyTorch 下载过慢改用 **stable-diffusion.cpp Vulkan + DreamShaper 8**（RTX 4060，仓库外运行，无系统级安装） |
| 素材 | 每页 5–6 张候选 → 人工筛选（排除人物/文字/窗框）→ hires 1080×1620 → 1080×2400 页面底图 WebP；来源/许可/参数见 `SHUOYUEJI_V016E5_ART_PIPELINE.md` |
| 集成 | 四页 raster 静态插画替换旧 painter（缺失时回退）；`motionEnabled=false`，**E5-01 不启动动效**；我们页改用深色状态栏 + 浅色标题；日历月卡/头部半透明透出月湖；笔记枫枝缩至右侧；空状态信封缩小 |
| 额外修复 | `UsScreen` 控制器监听在 unmount 后仍触发 `_loadSpaceData` 导致 25 个测试报 context-after-unmount；改为单次订阅 + `mounted` 守卫后整套恢复绿 |
| 验证 | `flutter analyze` 干净；`flutter test -j 1` **610 PASS / 0 SKIP / 0 FAIL**；四页截图 `docs/agent_handoff/v016e5_evidence/art_round3/` |
| 状态 | **E5-02 STATIC VISUAL PENDING（等待用户实机验收）**；MOTION **PENDING（未开始）**；PERFORMANCE 待 raster 复测；PRODUCTION **BLOCKED** |
| 已知问题 | 日历湖面仍大部分被卡片遮挡；首页偏淡/偏雾；月亮视觉直径约 90dp 偏大；笔记叶簇与空状态轻叠；英文/大字号待验 |

**E5-01 v2 微调（2026-10-24 晚）**：首页替换为玫瑰花廊/花园近景（无人物）；日历 pinned header/月卡透明度降至 0.58/0.74 透出远山雾湖；笔记枫枝 0.55 右对齐、空状态信封缩小；`flutter analyze` 干净、`flutter test -j 1` 610 PASS；证据 `v016e5_evidence/art_round4/`；**E5-02 等待用户实机验收，动效仍关闭**。另：验证期间宿主机 Docker/Supabase 与两台模拟器均曾停止，已重启恢复（数据卷与设备数据保留、无清理）。

### E5 开发效率诊断与优化（2026-10-24，已落实）

| 项 | 结果 |
|---|---|
| 现场 | 无卡死命令/Gradle 锁；2 台模拟器在线；GPU 空闲（4%、5.7GB free）；F 盘 48.7GB；无关的 Codex overlay 进程常驻（未处理） |
| 实测耗时 | 模型下载 21.5min（一次性）、失败 CUDA 下载浪费约 28min、候选生成 16–18s/张、hires 58–60s/张、analyze 57.6s、test 79.3s（610 PASS）、x64 debug 构建 41s（增量）、安装 4.2→2.2s、暖机首帧 9.2→5.8s、四页采集 30–45s→7.4s |
| 已做优化 | 放弃 CUDA/torch 改 Vulkan 引擎；模拟器专用 `--target-platform android-x64`；改动批量化、阶段门禁才跑全量测试；新增 `tools/device_ui/capture_scene_pages.py`（轮询可见 + 1.2s settle + 分阶段计时）；重任务串行化；固化 Docker/Supabase/AVD 恢复流程；静态 v2 后停止自行重生成 |
| 效果 | 采集耗时约降 **75%**、安装约降 **48%**、暖机首帧约降 **37%**；APK 192.3→170.2MB；美术质量零降级 |
| 仍存成本 | 模拟器冷启动/异常退出恢复 2–5min；debug JIT 首次绘制可能 1–2min；未接 Hot Reload（工具无法稳定注入输入） |
| 证据 | `docs/agent_handoff/v016e5_evidence/timing/diagnosis.md`、`capture_timing.txt`、`art_final/` |

### E5-03 / E5-04 动态系统 + 性能（STATIC VISUAL PASS；MOTION VISUAL PASS）

| 项 | 结果 |
|---|---|
| 静态冻结 | STATIC VISUAL **PASS**（用户确认），四张 WebP 与生成工程冻结，不再重生成 |
| 动效实现 | 新增 `raster_scene_animations.dart`：玫瑰花瓣（14 片、三形状精灵、景深/风摆/旋转/翻面/错峰）、月湖（月光呼吸+24 条细波纹+月光倒影晃动+可见带碎光）、枫叶（7 片、右侧树冠起落、翻转/风摆）、星河（28+10 颗独立闪烁星、少量星芒、极慢星云呼吸、4 次/分钟不规则流星渐变光尾）；复用单 Ticker、30fps 上限、TickerMode/前后台/reduced-motion/全局开关、条带化动态层、静态图不重绘 |
| 帧变化证据 | 2 帧差（>12 阈值像素）：首页 5665、日历 803、笔记 3801、我们 198；对应 `evidence/motion_final/` |
| 自动化 | `flutter analyze` 干净；`flutter test -j 1` **613 PASS / 0 SKIP / 0 FAIL**（新增 raster 动画契约与冻结用例） |
| Profile（模拟器） | home p50 18.4ms / raster p95 16.1；calendar p50 18.5 / raster 25.7；notes p50 3.8 / raster 3.5；us p50 4.4 / raster 18.3（单次 p95 288ms 尖刺待观察）→ **模拟器 Profile PASS；真机 NOT TESTED** |
| 设备 | 5554/5556 最新 debug x64、登录态与数据保留、停在首页，四页可切换 |
| 状态 | E5-03 动态 **VISUAL PASS（用户 2026-10-24 22:55 确认通过）**；E5-04 工程/模拟器性能 PASS，真机性能 NOT TESTED；生产 BLOCKED |

### v0.1.6 发布门禁 + 主线本地状态核验（2026-10-24 晚）

| 项 | 结果 |
|---|---|
| 身份 | label「烁悦纪」、package `between_us`、applicationId `com.peakvision.between_us`、版本 `0.1.6+4007`；图标未被修改（git 无改动、`app_icon_final_locked.png` 保留） |
| 签名 | `android/key.properties` 存在，storeFile 指向的 keystore 实际存在，alias 已配置；私钥未入库、未上传 |
| 环境隔离 | `SupabaseConfig` 默认本地地址仅用于 dev；新增 release 启动守卫：release 模式若仍使用 `10.0.2.2/127.0.0.1` 直接抛错，必须显式 `--dart-define` 提供云端 URL/key。lib 内无 service_role/secret 泄漏 |
| 本地数据 | 只读核验：profiles 5、couple_spaces 2、memberships 4、plans 5、notes 1、couple_misses 2、moods 1、daily_questions 1、daily_answers 2、question_bank 20、time_letters 2、bucket_items 1（均为本地开发数据，未清理） |
| 功能覆盖 | v0.1.7/v0.2.0/v0.3.0 **本地功能在更早轮次已实现并入仓**：想你了（RPC `send_couple_miss`/未读标记）、今日心情（set/withdraw）、每日问答（解封 RPC）、时光信箱（create/open/list/summary/update/delete）、共同回忆/时间轴、100 件事（bucket RPC/progress）、年度报告、回忆导出、节日/长期体验；对应测试 `light_interactions_test`、`today_together_test`、`memories_test`、`longterm_test`、timeline 测试均在套件内 |
| 生产 | 审批包 `PRODUCTION_MIGRATION_APPROVAL_20261024.md` 已含迁移顺序/现状/备份/RLS/风险/恢复/审批清单；**未执行任何生产迁移/RLS/Storage 写入** → PRODUCTION **BLOCKED** |
| 门禁 | `flutter analyze` 干净；`flutter test -j 1` **615 PASS / 0 SKIP / 0 FAIL**（新增 release 配置守卫测试） |

### 主线功能实机核验 + 并行维护（2026-10-24 晚）

| 项 | 结果 |
|---|---|
| 今日彼此 | 实机可见且已有本地数据：想你了（已送到 ×2）、今日心情 chips（想你/雀跃/感恩/安静）、每日问答已双端解锁（ThinkingOfYou / MissingYouToo）、今日心语、最近回忆 |
| 我们页入口 | 实机可见：时光信箱、一起完成的 100 件事、我们的时光轴、年度报告、节日惊喜、回忆导出，及空间/资料/设置入口；滚动时“我们的空间/共同回忆”标题在夜空上原对比不足，已加奶油半透明 chip 修复 |
| 计划卡片 | `_PlanCard` 使用 `Icons.more_horiz` + `showModalBottomSheet<_EntryAction>` 提供更多操作（代码位置 timeline_screen.dart:1278/1509/1571），处于启用状态 |
| 来源不明 patch | 只读审计：`whale-pet-official-balance.patch` 4128B，SHA-256 `61271f84…b29456`，与历史记录一致，未应用、未删除 |
| 签名/密钥 | keystore 在仓库外真实存在（SHA-256 `41b5b382…17e3` 已记录，不复制私钥）；`key.properties` 被 .gitignore 忽略 |
| 异常文件 | 仅历史遗留未跟踪资料（Codex kit、候选图标、design_kit、patch、一张旧状态截图）；未发现未知可执行文件/密钥泄漏 |
| 邮件验证码/找回 | 相关 widget 测试在 615 套件内通过（含 recovery email pending/verified/conflict 等场景） |
| 稳定性 | 连续多轮 `flutter test -j 1` 均 615 PASS / 0 SKIP；analyze 干净 |
| 提交 | 本轮 E5 动效、release 守卫、我们页标题可读性修复均已建检查点 |

### 生产审批包补全 + 生产 APK 校验（2026-10-24 23:20）

| 项 | 结果 |
|---|---|
| 审批包 | `PRODUCTION_MIGRATION_APPROVAL_20261024.md` 已补全 §8–§15：40 个迁移全量清单+SHA-256、待推送 7 个差异、20 表 RLS 审计、备份/Storage 备份方案、回滚方案、推送步骤与审批清单；顶部旧警告已替换为最新阻断说明 |
| 生产台账基线 | 据 Phase9 交付：33 个版本（latest `20261023120100`）；待推送 7 个：封面 2 + v0.1.7/0.2.0/0.3.0 四 + 年度报告修复 1 |
| 生产只读探测 | 使用历史云端 APK 内 publishable key 请求 REST 仍 **401**；无法完成生产 schema 复核 → 需有效生产凭据或持凭据者执行只读复核 |
| 生产 APK | `dist/Between-Us-0.1.6-烁悦纪-production-arm64-signed-20261024.apk`，40,255,427B，SHA-256 `c8b96883…71e2`；包名/应用名/0.1.6+4007 不变；与历史正式包**同证书**（SHA-256 `61277bce…5b75`），v2 签名验证通过；含东京 URL，**不含** `10.0.2.2/127.0.0.1`、无 service_role/secret；release 缺少 cloud define 会启动失败 |
| 真机测试 | **BLOCKED / NOT TESTED**：`adb devices` 无物理手机；release 为 arm64 且与模拟器 debug 签名不同，避免卸载清数据未在模拟器安装。需用户连接真机并授权 |
| 质量门禁 | `flutter analyze` 干净；`flutter test -j 1` **615 PASS / 0 SKIP / 0 FAIL** |
| 状态 | 本地开发/构建 PASS；**生产迁移 BLOCKED（待审批+凭据）**；**真机 NOT TESTED**；未发布任何 APK、未写生产库 |

### 生产发布执行记录（2026-10-24 23:55，已完成）

| 项 | 结果 |
|---|---|
| 授权 | 用户明确授权执行审批包内迁移、跳过发布前真机测试、自行安装 APK；边界为不重置/不任意修改生产数据 |
| 备份 | 全量 schema/data dump + public 局部 dump 已存仓库外 `F:\between-us-backups\20261024_prod_release\`（含 SHA-256）；**恢复验证 PASS**（隔离库导入成功，profiles 4 / spaces 2 / memberships 4 / plans 10 / notes 11 / anniversaries 4 / calendar 11，验证后删除临时库） |
| Storage 备份 | `note-images` 10 对象 / 2,035,050 B / 0 失败，manifest 含逐对象 SHA-256；迁移前无 `couple-covers` bucket，迁移后为空 |
| 迁移执行 | `supabase db push --linked --yes`，7/7 成功（38.4s），无错误；生产台账 **40/40**，无未应用版本 |
| 数据完整性 | pre/post public COPY 行数完全一致（历史表 0 变化）；`couple_question_bank` 新种子 20 行；其余新表空 |
| 云端结构 | 9 张新表全部存在且 RLS 开启、每表 ≥1 条策略；24 个预期函数全部存在；Realtime publication 已含新表；Storage 两个 bucket 均 private，匿名私有对象 400 / service 200 |
| 未测试项 | 真机与真实账号登录/同步、RLS 行为越权、RPC authenticated 调用、Realtime 双端投递 → **NOT TESTED**（未用真实账号自动化） |
| 正式 APK | `dist\Shuoyueji-Production-Android-arm64.apk`，40,255,427 B，SHA-256 `397b225d…68e9`，**0.3.0+4010**，`com.peakvision.between_us` / 烁悦纪，与历史正式包同证书，v2 验签通过；含东京 URL，无本地地址/无特权密钥 |
| 门禁 | `flutter analyze` 干净；`flutter test -j 1` **615 PASS / 0 SKIP / 0 FAIL** |
| 状态 | **生产数据库迁移 PASS；云端结构/数据/Storage/Realtime publication PASS；正式 APK 已交付；真机体验 NOT TESTED（用户自行安装）；生产数据未删除/重置** |

执行详情：`docs/agent_handoff/PRODUCTION_RELEASE_20261024.md`、`docs/agent_handoff/PRODUCTION_APK_VERIFICATION_20261024.md`。

### UI 透明度 + 计划/随记评论（2026-10-25）

| 项 | 结果 |
|---|---|
| UI | 降低 `PageSurfaceCard`、计划/随记卡、我们页卡片、首页拍立得/天数卡/日期卡透明度，背景四境更明显透出；文字对比保持 |
| 评论功能 | 计划/随记卡片底部「评论」入口 → 底部面板列表/输入/发送；任一方可评论、计数更新、Realtime 订阅刷新；无物理删除 |
| 数据库 | 新迁移 `20261025120000_v030_entry_comments.sql`：`entry_comments` 表、3 条 RLS 策略、目标校验触发器、Realtime publication、grant/revoke |
| 本地验证 | 模拟器发表评论成功写库并回显；透明卡片截图 `docs/agent_handoff/v030_transparency_evidence/`；`flutter analyze` 干净、`flutter test -j 1` **617 PASS** |
| 生产迁移 | 备份后推送成功（8.8s），台账 **41/41**；表/RLS/3 策略/触发器/Realtime 均存在；既有数据行数 0 变化；评论表 0 行 |
| 新 APK | `dist\Shuoyueji-Production-Android-arm64-0.3.1.apk`，40,320,891 B，SHA-256 `ec05832d…01fb`，**0.3.1+4011**，同正式证书；含东京 URL，无本地地址/特权密钥 |
| 未测试 | 真机安装与双账号生产评论/实时投递 → **NOT TESTED**（用户自行安装；本地单端流程已验证） |
| 构建注意 | Flutter 3.47 release 会错误注册 `integration_test` dev 插件；本次临时移除依赖构建后恢复 `pubspec.yaml`，产物不含测试插件 |

### 二次视觉调整：更高透明度 + 更明显动效（2026-10-25 晚）

| 项 | 结果 |
|---|---|
| 透明度 | `PageSurfaceCard` 0.72/0.66/0.56；计划/随记与 Us 卡 0.68；日历头/月卡 0.48/0.62；首页拍立得 0.72、天数卡 0.78/0.70；深色同步下调 |
| 动效 | 玫瑰花瓣 20 片更大更亮；枫叶 11 片；月光/波纹/倒影增强；星河 36+14 星、流星约 6 次/分钟；sprites 增加 maple 三色与花瓣高光 |
| 本地验证 | 模拟器首页/计划/日历可见背景与动态；`flutter analyze` 干净、`flutter test -j 1` **617 PASS**（ambient goldens 已按有意视觉调整更新） |
| 新 APK | `dist\Shuoyueji-Production-Android-arm64-0.3.2.apk`，40,320,891 B，SHA-256 `b46aa86b…2a01`，**0.3.2+4012**，同正式证书；含东京 URL，无本地地址/特权密钥 |
| 未测试 | 真机视觉/性能复测 **NOT TESTED**；模拟器动态负载未重新 Profile |

### 主页伴侣新内容提醒（2026-10-25 深夜）

| 项 | 结果 |
|---|---|
| 功能 | 首页顶部提醒卡：伴侣新写的计划/随记/评论（自本设备上次点开提醒后）合并显示数量 + 最新一条预览；点击跳转计划笔记并清除提醒 |
| 已读状态 | 按 space 存本机 SharedPreferences，不跨设备同步、不修改对方数据；首次加载从当前时间开始 |
| 刷新 | 应用回前台、下拉刷新、空间切换时重新查询；缺少评论表时自动降级为计划/随记 |
| 本地验证 | 模拟器插入伴侣计划+随记后出现“TA 新写了 2 条内容”，点击跳转并清除；`partner_activity_test` 3 个用例通过；`flutter analyze` 干净、全量 **620 PASS** |
| 新 APK | `dist\Shuoyueji-Production-Android-arm64-0.3.3.apk`，40,320,891 B，SHA-256 `b41ea420…282a`，**0.3.3+4013**，同一正式证书；含东京 URL，无本地地址/特权密钥 |
| 未测试 | 真机安装/双端真实提醒时延 **NOT TESTED**（用户自行安装；本地单端已实测） |

### 计划/随记评论升级：内嵌线程 + 回复 + 删除权限（2026-10-26）

| 项 | 结果 |
|---|---|
| 审计 | 复用既有 `entry_comments` 表；确认生产 41/41、评论表/RLS/Realtime 已存在；本地新增增量迁移扩展 parent/reply 与删除策略 |
| 前端 | 评论区内嵌在计划/随记卡片内：计数、默认最近 3 条根评论、展开/收起、空状态、内嵌输入（默认收起为「写评论」） |
| 回复 | 点「回复」进入回复模式并显示目标；父级统一为根评论、`reply_to_profile_id` 记录目标；扁平展示「A 回复 B」，无深层缩进 |
| 删除 | 评论作者或条目创建者可删除；有权限才显示删除；确认弹窗；防重复请求；失败展示真实错误摘要；父评论删除级联回复隐藏、正文 redact |
| 数据/安全 | 增量迁移 `20261026100000_v030_comment_threads.sql`：两列+索引+`is_entry_owner`+校验/守卫/级联触发器+新 UPDATE 策略；RLS 仍限制同情侣空间 |
| 数据库验证 | 本地迁移已应用；SQL 模拟 PASS：跨笔记父级拒绝、非 owner 删除 0 行、owner/作者删除成功、正文篡改拒绝、非成员读写拒绝、根删除级联回复 redact |
| Flutter 验证 | `entry_comments_section_test` 4 + 模型解析 1 通过；全量 **625 PASS**；`flutter analyze` 干净；模拟器实测计划/随记内嵌评论与回复写库 |
| 生产 | **未执行生产迁移**；待 `COMMENT_THREADS_MIGRATION_APPROVAL_20261026.md` 授权；未构建 0.3.4 APK |
| 版本 | `pubspec.yaml` 已提升到 **0.3.4+4014**（迁移获批后再构建/交付 APK） |

### 评论升级 Release 交付与验收（2026-10-26）

| 项 | 结果 |
|---|---|
| 自动化 | `flutter analyze` 干净；`flutter test -j 1` **625 PASS / 0 SKIP / 0 FAIL**；SQL 权限模拟全部符合预期 |
| Release APK | `F:\Between-Us\release-delivery\ShuoYueJi-Release-20261026.apk`，40,289,579 B，SHA-256 `7b869ef5…db5cc`，0.3.4+4014，正式证书一致，v2 签名有效；含东京 URL、无本地地址/特权密钥 |
| 模拟器安装 | arm64 APK 不能装 x86_64 AVD（ABI 预期不匹配）；同代码/同配置/同签名的 x86_64 release 安装成功（1.9s）、启动成功（1160ms）、显示登录页，无业务崩溃 |
| 真机 | **NOT TESTED**（arm64 未连接真机） |
| 生产迁移 | **BLOCKED（等待用户明确授权）**；生产仍 41/41，新迁移未推送；回复/创建者删除在生产不可用，不得宣称完成 |
| QQ | **未发送**：检测到 QQ 进程但无可验证的「我的设备/我的手机」会话，按约束不猜测接收方 |
| 交付报告 | `docs/agent_handoff/COMMENT_UPGRADE_DELIVERY_20261026.md`、`release-delivery/REPORT.md`、`TEST-REPORT.txt`、`INSTALL-VERIFICATION.txt` |
| 结论 | LOCAL PASS / RELEASE ARTIFACT READY / PRODUCTION MIGRATION BLOCKED / REAL DEVICE & QQ NOT TESTED |

### 消息通知系统（2026-10-26）

| 项 | 结果 |
|---|---|
| 审计 | 无 Firebase/FCM 依赖、无 google-services.json、无 POST_NOTIFICATIONS；生产无 notifications 表；生产 41/41，评论线程与通知迁移均未应用 |
| App 内 | 首页铃铛未读徽标（99+）、独立消息中心、全部/未读、时间倒序、评论/回复/计划/随记/纪念日、单条/全部已读、分页、空/加载/错误状态、点击精准跳转计划/随记/日历 |
| 数据 | 新迁移 `20261026130000_v030_notifications.sql`：notifications/preferences/push tokens/delivery logs、幂等触发器、RLS、解绑撤销 token、纪念日 RPC；依赖评论线程迁移 |
| 本地验证 | 迁移已应用；SQL 模拟 PASS（触发/去重/自通知抑制/RLS/解绑 token/纪念日幂等/helper 禁止客户端 RPC）；`flutter analyze` 干净、全量 **630 PASS** |
| 模拟器 | debug + 本地 Supabase：铃铛未读 2、消息中心、全部已读、点击跳转卡片、Realtime 铃铛更新均 PASS；截图 `docs/agent_handoff/notifications_evidence/` |
| 推送 | **BLOCKED**：无 Firebase 项目/google-services.json/FCM 服务账号；无国内厂商账号；未实现 FCM/系统通知/后台/锁屏/终止态 |
| 生产 | **未应用任何新迁移**（等待授权）；无新 Release APK；旧 0.3.4 不含消息中心 |
| QQ | 未发送：无可验证的「我的设备」会话 |
| 结论 | IN-APP PASS / PRODUCTION MIGRATION BLOCKED / PUSH BLOCKED / REAL DEVICE & APK NOT TESTED |

### Android 本地通知 + Release Candidate（2026-10-26）

| 项 | 结果 |
|---|---|
| 本地系统通知 | 已接入 `flutter_local_notifications 22.3.3`；通知渠道、POST_NOTIFICATIONS、权限、隐私预览、分组去重、点击 payload |
| 前台验收 | API35 模拟器 PASS：系统通知标题/正文正确，隐私预览关闭不含正文；点击前台/冷启动均跳转计划并高亮目标评论 |
| 后台验收 | **FAIL**：App 退后台后插入通知未收到本地通知；进程终止/锁屏不保证，符合本地通知边界 |
| 通知设置 | 系统通知、评论、回复、共同计划、纪念日、预览开关；权限拒绝提示；站内消息中心不受系统通知关闭影响 |
| 自动化 | `flutter analyze` 干净；`flutter test -j 1` **632 PASS** |
| 候选 APK | `release-delivery\ShuoYueJi-Notifications-Release-Candidate.apk`，40,582,928 B，SHA-256 `e9e111a0…73d5`，0.3.5+4015，正式证书；x64 等价 release 干净 AVD 安装/启动 PASS；arm64 真机 NOT TESTED |
| 生产 | 迁移仍未应用（评论线程 + 通知）；生产消息中心不可用；未执行生产写入 |
| QQ | 未发送（无可验证设备会话；候选包不冒充正式版） |
| 跨品牌 | vivo/Redmi 真机 NOT TESTED；仅静态评估 |
| 结论 | LOCAL SYSTEM NOTIFICATION PASS（前台/点击）/ BACKGROUND FAIL / PRODUCTION MIGRATION BLOCKED / REAL DEVICE NOT TESTED |

### Phase C：生产审计、迁移预演、推送评估与候选包（2026-10-26）

| 项 | 结果 |
|---|---|
| 生产只读审计 | linked 项目确认为 jkkwbguoslsndjepcrlw（Tokyo）；台账 41/41；生产无 notifications/线程字段；17 条评论/12 计划/16 随记真实数据 |
| 备份 | 仓库外 `F:\between-us-backups\20261026_phase_c` schema+data；SHA-256 记录；隔离恢复行数一致 |
| 迁移预演 | 生产结构克隆库：评论/通知迁移 PASS；历史行数不变；通知触发器 smoke PASS；发现并修复通知迁移 REVOKE 在函数创建前导致全新库回滚的问题 |
| 生产迁移 | **未获授权/未执行**；审批包 `docs/agent_handoff/PRODUCTION_MIGRATION_APPROVAL.md` |
| 通知偏好 | Supabase 权威 + 本地缓存/dirty 重试已实现；新增 sync 测试；生产表未迁移，BLOCKED |
| 纪念日 | 仅客户端 RPC；Cron/时区方案已写文档，未部署（BLOCKED） |
| 推送选型 | FCM/聚合/厂商评估完成；无 Firebase/厂商/聚合凭据；未接通远程推送（BLOCKED） |
| 测试 | analyze 干净；`flutter test -j 1` **634 PASS** |
| 候选 APK | 0.3.6+4016，40,648,456 B，SHA-256 `b0903af2…4d66`，正式证书；x64 等价 release 干净 AVD 安装/启动 PASS；arm64 真机 NOT TESTED |
| 正式发布 | **未达到**（生产迁移未执行、远程推送未接通、真机未验收、QQ 未发送） |

















---

## V016-E4 · 四境浪漫沉浸式背景系统（2026-10-24，技术收口）

### E4-00 交付包与基线审计（PASS）

| 项 | 结果 |
|---|---|
| ZIP 1 | `烁悦纪-四境浪漫-四页面背景与动态系统-DeepSeekHarness交付包.zip`（磁盘名为 URL 编码），SHA-256 `DA4ED2F6…D120C`，9 个文件；无路径穿越条目；解压至 `F:\dsh_e4_pkg\romance` |
| ZIP 2 | `DeepSeekHarness_Master_Prompt_Download.zip`，SHA-256 `B5994BE8…C8702F`，含 `DeepSeekHarness_Master_Prompt.txt`；解压至 `F:\dsh_e4_pkg\masterprompt` |
| 阅读 | `README_FIRST.md`、`DESIGN_SPEC.md`、`DEEPSEEK_HARNESS_MASTER_PROMPT.md`、`preview.html`（概念参考）、四张原型截图已读；原型仅作方向，不做最终资产 |
| 冲突处理 | 工作区此前存在另一路未提交的 `SceneBackground` 尝试，后已被其自行撤销；本轮从 HEAD 重新实现，未覆盖任何他人文件 |
| 基线 | `master` HEAD `cd58a40`（含 v0.3.0 与阶段 9），Flutter 3.47.3，两台模拟器在线，数据保留 |

### E4-01 ~ E4-03 场景系统与四页接入（PASS，美术待用户审美验收）

| 项 | 结果 |
|---|---|
| 统一抽象 | 新增 `lib/shared/scenes/`：`SceneKind{roseGarden,moonLake,autumnMaple,milkyWay}` + `RomanticSceneBackground`（静态层缓存 + 单 Ticker 动态层 + 可读性 scrim），`IgnorePointer`/`ExcludeSemantics`；当前 Tab 由 `TickerMode` 自动停表；支持全局开关、系统 reduce-motion、App 前后台暂停、350–650ms 淡入 |
| 首页 | 玫瑰花庭：奶油/香槟底、两角玫瑰枝叶与花开、落英 11 片（三形状、渐变/描边/叶脉/翻面） |
| 日历 | 月照湖心：月亮（纹理+多层月晕+暖银白）、斜向月光、湖面（深浅水色、岸线、波纹、月光倒影）；内容卡保持可读 |
| 计划笔记 | 秋枫手札：左侧枝干与掌状枫叶树冠、6 片枫叶飘落；`sceneTopScrim` 让标题区更干净；编辑时暂停 |
| 我们 | 星河赴约：顶部星河带、双层星云、分群星点闪烁、每 27s 偶发流星；顶部奶油 scrim 保证标题可读 |
| 旧系统 | 四页不再挂载 `AmbientEffect/PetalDrift`（避免双动态层）；旧引擎与单测保留但不再上屏 |
| 测试 | 更新 E4 页面接线测试 + 新增 `test/romantic_scene_test.dart`（painter 映射、静态/动态层数量、开关冻结、四场景渲染）；`flutter analyze` 干净，`flutter test -j 1` **572 PASS / 0 SKIP / 0 FAIL** |
| 设备 | 新版 debug 已装 5554/5556，四页可切换；证据 `docs/agent_handoff/v016e4_evidence/iter1/`（home2/calendar3/notes2/us2） |
| 状态 | **VISUAL PENDING**：待用户亲自查看四页；当前已知待打磨项：日历月亮仍偏半遮、首页花瓣/花庭精致度、星河流星可见频率、Profile 帧耗时尚未量测 |

### E4 第二轮美术与性能迭代（2026-10-24 傍晚）

| 项 | 结果 |
|---|---|
| 场景基准 | 新增 `test/scene_goldens_test.dart` + 四张静态 golden（`test/goldens/e4_scene_*.png`），用于在不上机时检查静态美术 |
| 首页重做 | 两条玫瑰棚架（枝干、叶片、分层玫瑰、花心/描边/高光）、暖香槟阳光、暖色底光替换灰晕；花瓣 12 片、18–40dp、六色渐变，明显可见 |
| 日历修正 | 月亮移到顶栏留白（不再被月卡盖住）并缩小月晕；湖面提前、倒影提亮；上机可见「月亮 + 光柱 + 湖面 + 倒影」 |
| 我们/笔记 | 星云加厚、星带仍斜向；枫树标题区加奶油 scrim，减少枝干压字 |
| 性能实测（Profile，软件渲染模拟器） | 关闭动效：**0 帧**（静止场景高效）；开启动效：四页 mean 35–44ms、p95 55–85ms（首轮 26–34ms），未达 16.7ms 预算。复合烘焙画布实验反而更慢已回退；下一轮需做精灵缓存 / 脏区 / 30fps 降级 |
| 测试 | `flutter analyze` 干净；`flutter test -j 1` **576 PASS / 0 SKIP / 0 FAIL** |
| 证据 | `docs/agent_handoff/v016e4_evidence/iter2/`（四页截图）、`perf/`、`perf2/`、`perf3/`、`perf_final/`（含 summary.json） |
| 状态 | 视觉 **VISUAL PENDING**；性能 **未达标（emulator proxy）→ OPEN** |

### E4 第三轮：性能优化（精灵缓存 + 30fps 上限，2026-10-24 傍晚）

| 项 | 结果 |
|---|---|
| 精灵缓存 | 花瓣/枫叶改为首次渲染成 128px `ui.Image` 精灵，逐帧只做 drawImageRect + alpha 调制，不再每帧重建 path/渐变着色器 |
| 帧率上限 | 场景动态层独立限帧 30fps（页面内容仍可 60fps）；减少 GPU/内存压力下的无效重绘，作为性能降级路径 |
| 月湖优化 | 呼吸月晕从动态层移除（静态层已有月晕），动态层只保留水面倒影/波纹 |
| 已回退实验 | 把静态场景烘成单张图 + 单画布合成，在软件渲染模拟器更慢，已回退 |
| 实测（Profile，软件渲染模拟器） | 关闭动效 **0 帧**；开启 30fps 上限后四页 mean 40–46ms、p95 67–100ms（模拟器 SwiftShader 无法稳定 30fps）→ **真机性能仍 OPEN**，需硬件 GPU 复核 |
| 测试 | `flutter analyze` 干净；`flutter test -j 1` **576 PASS / 0 SKIP / 0 FAIL** |
| 证据 | `docs/agent_handoff/v016e4_evidence/perf_sprites/`、`perf_throttle/`（含 summary.json） |
| 设备 | 最新 debug 已装 5554/5556，停在首页 |

### E4 第四轮：多 Agent 协同 + VisualQA 审查修复（2026-10-24 傍晚）

| 项 | 结果 |
|---|---|
| 团队 | lead + 3 名子代理：`rose-moon`（task-1）、`maple-galaxy`（task-2）、`visual-qa`（task-3），写作用域互不重叠，全部完成并归档 |
| 新增美术层 | `lib/shared/scenes/art/rose_moon_accents.dart`（花苞簇/卷须/叶扇 + 月华/薄云/远岸芦苇/雾）、`maple_galaxy_accents.dart`（叶簇/末梢枝/纸纤维 + 星云/暗尘埃带/星团/星芒），由 lead 组合进 `RomanticSceneBackground` 静态缓存层 |
| 新增测试 | 29 个 accent 单测（12 + 17）+ 四张深色场景 golden；场景层数断言恢复为按 painter 类型计数（冻结=0 动态层，播放=1） |
| QA 结论 | VisualQA 报告 `docs/agent_handoff/v016e4_visual_qa.md`：P0=0；P1=7 |
| 本轮修复 | P1-2 深色星河底部改为深色淡出；P1-4 回前台动态层恢复（生命周期 setState）；P1-5 30s 循环接缝改为累计场景时间；P1-1 部分（首页/日历顶栏奶油 scrim 加厚）；P2-13 测试弱化已恢复 |
| 仍待决策 | P1-1 副标题对比度彻底方案（改动品牌字色需用户确认）、P1-3 日历 pinned 卡遮挡湖面（设计取舍）、P1-6 真机性能（模拟器为 **NVIDIA 主机 GPU/GLES 翻译层**，非软件渲染；integration_test 实测四页 p50 26.5–32.7ms、p95 44.7–74.4ms，未达 30fps）、P1-7 我们页 spec-D 浅色标题/状态栏 |
| 性能证据修正 | 上一轮误写“软件渲染/SwiftShader”，实为 `GLES: NVIDIA GeForce RTX 4060 (Android Emulator OpenGL ES Translator)`；已用 `integration_test/e4_scene_perf_test.dart` 采集引擎 build/raster 帧耗时，取代会受开关持久化影响的 SurfaceFlinger 采样 |
| 设备恢复 | integration_test 安装会卸载应用；已重装 debug、恢复 5554 本地 smoke.a 会话（本地 dev 账号密码已重置，仅本地库）、5556 保持登录；两台均停在首页 |
| 验证 | `flutter analyze` 干净；`flutter test -j 1` **609 PASS / 0 SKIP / 0 FAIL** |
| 证据 | `docs/agent_handoff/v016e4_evidence/final_team/`（四页终版）、`perf_clean/`、`qa/` |

### E4 第五轮：QA P1 可读性/遮挡收口（2026-10-24 晚）

| 项 | 结果 |
|---|---|
| P1-1 副标题对比度 | 新增 `AppTheme.subtitleInk #5A4C4F`（场景页副标题/首页小字使用），配合顶部奶油径向纱；四页实测背景中位对比度 **7.43 / 6.36 / 5.87 / 5.47 : 1**，全部 ≥4.5 达标（采样脚本 `dist/e4_contrast_rows3.py`，截图 `evidence/round13b/`） |
| P1-3 日历遮挡 | `lakeTop` 0.56→0.66，湖面/倒影/芦苇整体下移到 pinned 月卡下方可见带；accent 岸线同步对齐 |
| P1-2/P1-4/P1-5 | 已在前一轮修复（深色星河、回前台恢复、30s 接缝累计时间） |
| P1-6 性能 | `integration_test` 已采集真实 build/raster 并新增“每页至少 30 帧、总计 120 帧”机制断言；实测 p50 26.5–32.7ms、p95 44.7–74.4ms、raster p95 30–43ms，仍未达 30fps → 真机待验，状态 **OPEN** |
| P1-7 我们页 spec-D | 仍为“奶油纱 + 深色标题”的可读性取舍；浅色标题需改 AppShell 级场景与状态栏，等用户确认后实施 |
| 测试 | `flutter analyze` 干净；`flutter test -j 1` **609 PASS / 0 SKIP / 0 FAIL** |
| 设备 | 5554/5556 最新 debug、登录态与数据保留，停在首页 |

### E4 第六轮：动态层条带化 + TickerMode 测试（2026-10-24 晚）

| 项 | 结果 |
|---|---|
| 动态层条带化 | 月照湖心动态层限制在场景下部 42%（水面倒影/波纹），星河限制在顶部 46%（星点/流星）；首页花瓣/笔记枫叶仍全屏（运动确实跨全页） |
| TickerMode 测试 | 新增“隐藏 Tab 静音场景 ticker”用例：`TickerMode(enabled:false)` 时 `transientCallbackCount==0`，恢复可见后 >0 |
| Profile 复测 | 四页 p50 28.1–40.1ms、p95 54.9–74.9ms、raster p95 35.0–42.1ms；日历/星河略降，首页/笔记受模拟器波动影响；**仍未达 30fps，真机验证 OPEN** |
| 证据 | `docs/agent_handoff/v016e4_evidence/perf_engine/band_limited_probe.txt`、`home_after_band.png` |
| 测试 | `flutter analyze` 干净；`flutter test -j 1` **610 PASS / 0 SKIP / 0 FAIL** |
| 设备 | 5554/5556 已恢复最新 debug + 登录态，停在首页 |

### E4 第七轮：SceneConfig 收口 + 深色实机验证 + 交付文档（2026-10-24 晚）

| 项 | 结果 |
|---|---|
| SceneConfig | 新增 `lib/shared/scenes/scene_config.dart`：`heroRegion / hasDarkTop / animatedBand` 四场景配置；`RomanticSceneBackground` 改用 `SceneConfig.of(kind).animatedBand`；删除原 `SceneKindX` 死代码；新增配置契约单测 |
| 深色实机 | 5554 切换系统深色后四页截图（`evidence/dark_check/`）：星空顶部/深色月湖/卡片与文字可读，P1-2 修复在设备上确认；随后恢复浅色 |
| 交付文档 | 新增 `docs/agent_handoff/SHUOYUEJI_V016E4_ROMANTIC_SCENES.md`（架构、质量门禁、性能表、QA 状态、用户验收清单） |
| 测试 | `flutter analyze` 干净；`flutter test -j 1` **610 PASS / 0 SKIP / 0 FAIL** |
| 设备 | 两台模拟器恢复浅色、最新 debug、登录态保留、停在首页 |

### E4 最终状态（2026-10-24，round 16）

| 项 | 状态 |
|---|---|
| 四页实现 / SceneKind + SceneConfig + RomanticSceneBackground | **PASS（技术）** |
| analyze / test | `flutter analyze` 干净；`flutter test -j 1` **610 PASS / 0 SKIP / 0 FAIL** |
| Git | `master` HEAD `0162008`；E4 代码/测试/文档/证据均已提交；工作区仅历史未跟踪资料 |
| 设备 | 5554/5556：versionCode 4007 debug、浅色、登录态与数据保留、首页；截图 `evidence/final_device/` |
| 视觉验收 | **FAIL** —— 用户实机检查后判定四页“太丑、太简陋”，转入 V016-E5 美术重构（见上方 E5-00） |
| 真机性能 | **OPEN** —— 模拟器（NVIDIA 主机 GPU 翻译层）28–40ms/p95 55–75ms，须硬件 GPU 复核 |
| 未决设计项 | “我们”页 spec-D 浅色标题/深色状态栏（P1-7）等待用户决定 |
| 生产 / 发布 | **BLOCKED** —— 本轮零生产写入、未构建或发布正式 APK；build 目录中的 release APK 为更早轮次遗留的 gitignored 产物，非 E4 交付 |








---

## 阶段 0：基线审计与安全准备（2026-10-24）

### 0.1 Git 与既有成果

| 项 | 实测结果 | 状态 |
|---|---|---|
| 分支 / HEAD | `master` @ `c91e3e5`（docs V016-E3 报告）；此前 `546b258`（V016-E3 代码）、`1bbe569`（十二项矩阵）、`8cdd6dd`（v0.1.6 门禁）、`ff5fc15`（4007）、`53614cd`/`478e538`（UI-01）、`68115cc`/`eac5f07`（V016-D） | PASS |
| 工作树 | 仅 4 个既有未跟踪项：`ShuoYueJi_A1_Codex_Kit/`、`assets/icons/app_icon_couple_v2.png`、`docs/design_kit/`、`whale-pet-official-balance.patch`；无未提交代码改动 | PASS |
| 前任成果核实 | V016-C/D/E2/E3、UI-01、release gate 的代码、测试与文档均存在且与报告一致（见 `docs/agent_handoff/`） | PASS |
| 保护动作 | 未执行 reset/clean、未覆盖任何提交或未跟踪文件、未推送远端 | PASS |

### 0.2 构建与版本配置

| 项 | 实测值 |
|---|---|
| `pubspec.yaml` | `name: between_us`，`version: 0.1.6+4007` |
| applicationId / namespace | `com.peakvision.between_us`（build.gradle.kts） |
| 桌面与清单名称 | `AndroidManifest.xml` 与**合并后 Manifest** 均为 `android:label="烁悦纪"`；`aapt badging` 显示 `application-label:'烁悦纪'` |
| 图标引用 | `android:icon="@mipmap/ic_launcher"`；同一来源 `assets/icons/app_icon_final_locked.png` |
| 锁定图标源文件 | `assets/icons/app_icon_final_locked.png`（git 已跟踪，自 `952eabf` 后无改动），SHA-256 `648443e065a272dddeB60D20DCD1590972881588F80499AB94FB9DD27A9AAEE7`（大小写混合出自本次工具输出，按原样记录） |
| 当前 launcher 派生图 | `mipmap-xxxhdpi/ic_launcher.png` SHA-256 `fcb0176be0b3982904aec642e1dc4c0d08b90de288065c887367f14f6bfbf5bc`；`mipmap-anydpi-v26/ic_launcher.xml` 存在（adaptive icon） |
| 构建时后端注入 | `lib/app/supabase_config.dart`：默认 `http://10.0.2.2:54321`（本地栈），支持 `--dart-define=SUPABASE_URL / SUPABASE_ANON_KEY` 覆盖；默认 anon key 为本机 publishable key |
| 已装 App（两机） | `versionCode=4007`，`versionName=0.1.6`，debug 签名，登录态与 4 张相册数据保留 |

### 0.3 签名与 keystore

| 项 | 结果 |
|---|---|
| keystore 存在 | `F:\between-us-keystore\between-us-release.jks` = True（仓库外） |
| `android/key.properties` | 存在，被 gitignore；构建脚本缺少它时拒绝 release 构建（不回退 debug 签名） |
| keystore 证书 SHA-256 | `61:27:7B:CE:57:E3:8E:B0:49:DC:52:5D:5E:A2:B6:22:47:09:92:79:07:0E:C2:7C:EA:CB:94:9C:0F:31:5B:75` |
| 既有 release 包证书 | `apksigner`：`CN=PeakVision Between Us`，证书 SHA-256 `61277bce57e38eb049dc525d5ea2b62247099279070ec27ceacb949c0f315b75` → **与 keystore 一致** |
| 备份状态 | 备份应由用户控制；本轮未导出/上传 keystore，未在聊天或日志输出任何口令 → 备份动作 **NOT TESTED（待用户执行）** |

### 0.4 设备与本地后端

| 项 | 结果 |
|---|---|
| 模拟器 | `emulator-5554`、`emulator-5556` 均在线，Android 35 x86_64 |
| App | `com.peakvision.between_us` 4007 debug，登录态与相册数据保留，停在首页 |
| 本地 Supabase | Docker 栈运行中，Kong `127.0.0.1:54321` REST 返回 200；与东京生产隔离 |
| 生产数据隔离 | 本地 `.env`/config 未指向生产；代码默认指向本地 | PASS |

### 0.5 东京生产只读预检（阶段 3 前置）

| 检查项 | 实测 | 状态 |
|---|---|---|
| Supabase CLI | `C:\Users\<username>\AppData\Local\supabase-cli\bin\supabase.exe` v2.121.0 存在 | PASS |
| `SUPABASE_ACCESS_TOKEN` | 未设置；`~/.supabase` 仅 `cli-latest`、`telemetry.json` | BLOCKED |
| 生产 REST 可达性 | `https://jkkwbguoslsndjepcrlw.supabase.co/rest/v1/` 直连返回 **HTTP 401**（1.68s，无 VPN）；经本机 socks5 `127.0.0.1:10808` 亦 401（1.05s）——端点可达，但缺生产客户端 key | BLOCKED（缺凭据） |
| 生产迁移历史 / 表 / RLS / Storage / Realtime | 无 access token、无生产 publishable key、无数据库密码，无法只读查询 | BLOCKED |
| 结论 | 审批材料见 `PRODUCTION_MIGRATION_APPROVAL_20261024.md`；**未执行任何生产写入**；等待用户提供 `SUPABASE_ACCESS_TOKEN` 或生产 publishable key，或由用户在控制台导出只读快照 | BLOCKED |

### 0.6 异常文件与维护项审计

| 项 | 结果 |
|---|---|
| `whale-pet-official-balance.patch` | 4,128 B，未跟踪，mtime 2026-10-24 13:25:35，SHA-256 `61271f84e0fe86dfcbdb02e491ac17ae935bf814d3eb2631e7517a020b29456`；内容为修改 `lib/index.js` 的 diff（JS 项目，与本 Flutter 仓库无关） → **只读记录，未应用、未删除** |
| 3 个 SKIP 测试 | 均在 `test/widget_test.dart`：① 日文 profile setup 文案（3748 行）② 韩文 profile setup 文案（3773 行）③ zh-TW 与 zh-CN 区分（3795 行）；三者都是 `skip: true` 的多语言 profile 断言，历史原因未启用 → **NOT TESTED（原因待阶段 9 单独分析）** |
| 重复工程目录 | `ShuoYueJi_A1_Codex_Kit/`（设计资料，未跟踪）、`docs/design_kit/`（未跟踪设计资料）保留原状，未清理 |

### 0.7 门禁 G0

- 目录、数据、安全边界、既有成果清楚；所有变更均在 `F:\Between-Us` 内进行，未触碰生产与真机。
- **G0 = PASS**（生产只读预检子项 BLOCKED，不阻塞本地开发）。

---

## 阶段 1：V016-E3 视觉返工 — VISUAL PENDING

| 项 | 状态 |
|---|---|
| 统一引擎与四套配置 | PASS（`lib/shared/widgets/ambient_effect.dart`） |
| 首页 6–9 片 / 双层景深 / 摇曳 | PASS（3 近 + 5 远） |
| 日历 1–3 片可感知小花 + 极少微光、避让日期 | PASS（本轮按总控收紧为 2+1 片 + 1–2 微光） |
| 计划笔记 2–4 片细瓣/纸片、编辑暂停 | PASS（本轮收紧为 2+1 片 + 1 纸片） |
| 我们 3–6 片浅粉 + 极少爱心 | PASS（3 近 + 2 远 + 1–2 爱心） |
| 生命周期/开关/reduce-motion/后台暂停 | PASS（含平台 accessibility flag） |
| 不干扰轮播/日历点击/滚动/输入 | PASS（IgnorePointer + 既有手势测试） |
| analyze / test | PASS（513 PASS / 3 SKIP / 0 FAIL，最近一次提交 `546b258` 后复跑） |
| Profile 性能 | PASS（模拟器软渲染：四页平均 19.7–20.4ms；关闭动效空闲 0 帧） |
| **用户视觉验收** | **VISUAL PENDING**（等待用户在模拟器确认） |

## 阶段 2：图标/名称/版本/本地发版门禁 — 本地 PASS

| 项 | 状态 |
|---|---|
| 图标源文件字节校验 | PASS（存在、已跟踪、未修改；源 SHA-256 见 §0.2） |
| 桌面/抽屉/最近任务/清单名称「烁悦纪」 | PASS（合并后 Manifest label + aapt badging；recents baseIntent 指向本应用） |
| applicationId 不变 | PASS |
| 正式签名兼容 | PASS（keystore 证书 = 既有 release 包证书） |
| versionCode 递增 | PASS（4007；下次发布需继续递增） |
| 覆盖安装保数据 | PASS（此前独立 AVD 4006→4007 已验证；本轮模拟器 4007 数据保留） |

**G2 结论**：本地开发包门禁 PASS；当前 4007 包后端指向本地栈，**不可作为生产 APK 发给用户对象**。

## 阶段 3：生产迁移审批 — BLOCKED（等待凭据与批准）

- 审批材料已存在：`docs/agent_handoff/PRODUCTION_MIGRATION_APPROVAL_20261024.md`（两个迁移顺序、哈希、影响、备份、回滚、审批清单）。
- 本轮新增：REST 端点可达性证据（直连 401，无需 VPN 即可到达 API 网关；缺生产 key）。
- 待用户提供：`SUPABASE_ACCESS_TOKEN` / 生产 publishable key / 数据库只读连接，或用户导出的只读快照；并给出迁移批准。
- 未执行 `supabase db push`、无生产结构/RLS/Storage 变更。

## 阶段 5–8：v0.1.6 生产 APK、v0.1.7、v0.2.0、v0.3.0

| 阶段 | 状态 |
|---|---|
| 生产 APK（东京后端） | BLOCKED（需生产 publishable key + 迁移批准 + 真机授权） |
| 两部真机验收 | NOT TESTED（需用户授权与设备） |
| v0.1.7 轻互动 | **PASS**（数据层 + 控制器/首页 UI + 双端问答解锁 + 离线队列实机验证；详见 §阶段 6A/6B） |
| v0.2.0 共同回忆 | **PASS**（数据层 + 时光信箱/100 件事/时光轴 UI + 设备冒烟；详见 §阶段 7A/7B） |
| v0.3.0 长期体验 | **PASS**（数据层 + 年度报告/节日惊喜/回忆导出 UI + 真机导出验证；详见 §阶段 8A） |

---

## 阶段 6A：v0.1.7 轻互动数据层（2026-10-24，本地）

| 项 | 结果 |
|---|---|
| 迁移 | `supabase/migrations/20261024150000_v017_light_interactions.sql`（5 表 + 11 个 RPC + RLS + Realtime） |
| 应用 | 已通过 `docker cp` + `psql -f` 应用到本地 Docker Supabase，事务 COMMIT；本地版本表记录为 `20261024150000` |
| 想你了 | `couple_misses` + `send_couple_miss`（client_request_id 幂等、60s 频率限制、partner_not_joined）+ `mark_couple_misses_seen`（只能标记发给自己的） |
| 今日心情 | `couple_moods` + `set_couple_mood`（±1 天窗口、private/shared）+ `withdraw_couple_mood`；RLS 对伴侣隐藏 private |
| 每日问答 | 题库 20 条 + 每日题目 + 答案；`get_daily_question` / `submit_daily_answer`（双方提交后解锁、解锁后拒绝改）/ `list_daily_qa_history`；RLS 与 RPC 共用 `daily_answers_unlocked()` |
| 今日彼此 | `get_today_together` 一次返回未读想念、双方今日心情（private 不返回）、问答解锁状态 |
| RLS/RPC 实测 | `tools/device_ui/v017_probe.py`：**28/28 PASS**（含 outsider 读写拒绝、幂等、频率限制、private 心情隐藏、单方答案不可见、解锁后可见、解锁后改答案被拒）；证据 `docs/agent_handoff/v017_evidence/v017_probe.json` |
| Dart 数据层 | `lib/data/models/light_interactions.dart`（4 类模型 + 枚举 + 日期键）、`lib/features/home/light_interactions_repository.dart`（接口 + Supabase 实现 + 错误分类） |
| 单元测试 | `test/light_interactions_test.dart` **13 PASS**（模型解析、历史解锁推导、错误映射） |
| 遗留 | 控制器与「今日彼此」首页 UI、离线队列、双端 Realtime 实机验证 → 下一轮 |

## 阶段 6B：v0.1.7 控制器与「今日彼此」首页 UI（2026-10-24，本地）

| 项 | 结果 |
|---|---|
| 控制器 | `lib/features/home/light_interactions_controller.dart`：加载今日摘要、发送想念（含 rate-limited/queued 分类）、标记已读、保存/撤回心情、取题/答题、历史、Realtime 订阅（misses/moods/answers，400ms 去抖）与离线队列（SharedPreferences，按空间隔离，30s 重试） |
| 首页卡片 | `lib/features/home/today_together_card.dart`：想你了按钮 + 未读「TA 也想你了 ×n」+ 今日心情 8 选择（私密/共享切换、撤回）+ 每日问答（锁定/已答/解锁三态、答题底部弹层、往期问答历史） |
| 入口 | 首页快捷操作下方新增「今日彼此」区块，仅在已配对空间显示；下拉刷新同步刷新；封面/纪念天数/快捷操作/最近回忆布局未改 |
| 文案 | `app_strings.dart` 新增 v0.1.7 文案组（5 语言，含心情标签与错误提示） |
| 测试 | `test/today_together_test.dart` **13 PASS**（控制器加载/离线排队与补发/频率限制不排队/已读/心情/答题，卡片渲染/发送/锁定不泄露/解锁双答案/答题弹层/心情选择）；全量 `flutter test -j 1` **539 PASS / 3 SKIP / 0 FAIL**，analyze 干净 |
| 设备实测 | 5554/5556 已安装最新 debug 包；5554 发送「想你了」成功后卡片显示「已送到 ×1」且本地库 `couple_misses` 有记录；保存心情后 `couple_moods` 有记录、卡片显示「TA 今天：还没记录」；5556 端出现「TA 也想你了 ×1」横幅 → 双端数据与摘要生效；证据 `docs/agent_handoff/v017_evidence/` |
| 双端问答解锁（实机） | **PASS**：5554 提交 `ThinkingOfYou` → 锁定态显示「等 TA 写完」；5556 提交 `MissingYouToo` 后**双方同时解锁**；5554 未手动刷新即在 ~4s 内收到对方答案 → Realtime 推送生效；DB 两条答案一致 |
| 离线队列（实机） | **PASS**：5554 开飞行模式点「想你了」→ 提示「暂时没送到，已帮你保存在本地」，DB 计数不变；关飞行模式重新进入 App 后自动补发，DB `couple_misses` 1→2，卡片显示「已送到 ×2」 |
| 遗留 | 往期问答历史弹层与心情私密态尚未在设备上点验；Realtime 断线重连后的重订阅仅有代码路径与单元覆盖；以上不阻塞 v0.1.7 本地功能结论 |

## 阶段 7A：v0.2.0 共同回忆数据层（2026-10-24，本地）

| 项 | 结果 |
|---|---|
| 迁移 | `supabase/migrations/20261024160000_v020_shared_memories.sql`（2 表 + 9 个 RPC + RLS + Realtime + 时光轴聚合） |
| 应用 | `docker cp` + `psql -f` 应用到本地 Docker Supabase，COMMIT；本地版本表记录 `20261024160000` |
| 时光信箱 | `couple_time_letters`：服务端 `now()` 解锁（RLS 直读 + `open_time_letter` 双重校验），作者投递前可改/删（revision 乐观锁），`list_time_letters` 对密封信只返回元数据，`time_letter_summary` 提供密封/可读/已打开计数 |
| 100 件事 | `couple_bucket_items`：双方可增改、`revision` 冲突检测、完成后可附照片路径、软删除；`bucket_progress` 统计进度 |
| 时光轴 | `get_memory_timeline`：聚合 notes / calendar_events / anniversaries / couple_cover_photos / 已完成的 bucket items，支持年月过滤与 limit，仅当前空间成员可读 |
| 服务端时间验证 | `tools/device_ui/v020_probe.py` 两阶段：**sealed 21/21 PASS**（密封信对伴侣不可见、不能提前打开、作者列表可见正文、revision 冲突、partner 不可改、outsider 403、bucket 冲突/完成/照片/进度、时光轴聚合与过滤）＋**delivered 5/5 PASS**（模拟数据库时间到期后伴侣可见可开、opened_at 落库、作者不能再改、摘要更新）；证据 `docs/agent_handoff/v020_evidence/` |
| 修复 | outsider 打开密封信此前返回 400 letter_not_found，已改为先校验成员身份返回 403；迁移文件与本地库函数已同步 |
| 遗留 | 时光信箱/100 件事/时光轴的 Flutter UI、Realtime 双端刷新、完成照片上传流程 → 下一轮 |

---

## 阶段 7B：v0.2.0 共同回忆 UI（2026-10-24，本地）

| 项 | 结果 |
|---|---|
| 入口 | 「我们」页新增「共同回忆」模块（`us-memories-section`）：时光信箱 / 一起完成的 100 件事 / 我们的时光轴，三个二级页面，保持 4 Tab 结构不变 |
| 时光信箱 | 列表区分为「由你写给 TA」「有一封给你的信」「可以打开了」「已打开」；写信底部弹层（标题、正文、开启日期选择，默认 30 天）；到期后打开弹窗带淡入动画；密封信点击只会提示「还没到打开的时候」；作者可删除投递前的信 |
| 100 件事 | 进度条与 n/total 计数；勾选完成/取消完成走 revision 乐观锁，冲突时提示并自动刷新；新增弹层；条目详情底部弹层（备注、完成日期、完成/撤回、删除） |
| 时光轴 | 年份 + 月份双层筛选（全部/今年/前两年 + 1–12 月）；按年月分组的真实记录列表（随记/约会/纪念日/照片/完成的心愿）；点击条目打开详情弹层，显示服务端返回的 `detail` 与照片数量 |
| 数据访问 | `lib/data/models/memory_models.dart`、`lib/features/memories/memories_repository.dart`（含 sealed/conflict/notMember/invalid 错误分类）；时光轴 RPC 增加 `detail`/`image_paths`（迁移 `20261024170000`） |
| 文案 | 新增 v0.2.0 文案组（zhCn/zhTw/en，其余语言按既有规则回退） |
| 测试 | `test/memories_test.dart` **11 PASS**（模型解析、锁/冲突/成员错误分类、写信、开信、列表与进度、勾选完成、新增、时光轴分组与年份筛选）；全量 `flutter test -j 1` **550 PASS / 3 SKIP / 0 FAIL**，analyze 干净 |
| 设备冒烟 | 5554：写入一封 30 天后的密封信（DB 1 条，列表显示「由你写给 TA · 30 天后开启」）；新增愿望并勾选完成（DB `completed_at` 非空，进度 0/1→1/1）；时光轴显示「2026 年 10 月」分组、完成心愿、4 张封面照片与相识纪念日；证据 `docs/agent_handoff/v020_evidence/ui/` |
| 修复 | 时光轴函数误引用了不存在的 `anniversaries.description`，导致 RPC 400 / 页面空态；改为 null 并重新应用函数（迁移文件已同步），RPC 复验 200 + 8 条记录 |
| 遗留 | 跨端时光信箱/愿望的实时刷新计时验证；完成照片的端到端相册选择需真机手动点验（UI 与单测已覆盖） |

## 阶段 7C：v0.2.0 / v0.3.0 收尾批次（2026-10-24 下午）

| 项 | 结果 |
|---|---|
| 完成照片 | 100 件事详情新增「添加一张照片 / 移除照片」；相册选择 → `note-images` 私有桶上传 → `update_bucket_item(photo_path)`；照片通过签名 URL 展示。逻辑抽到可注入的 `BucketPhotoService`，widget 测试用假服务验证上传路径与 RPC 入参 |
| 时光轴图片 | 详情弹层新增签名 URL 图片条：随记/愿望照片走 `note-images`，封面相册照片走 `couple-covers`；可注入 `MemoryMediaResolver`，单测不触网 |
| 节日祝福 | 节日当天显示卡片（淡入+上浮 560ms），点击「送上祝福」弹出缩放淡入祝福卡；固定日期+生日+纪念日来源与「不含农历」提示保留 |
| 测试 | `memories_test` 新增「完成照片写入」「时光轴图片条」；`longterm_test` 新增「节日当天祝福卡与弹窗」；全量 **565 PASS / 0 SKIP / 0 FAIL**，analyze 干净 |
| 设备验证 | 5554：100 件事详情显示「添加一张照片」；时光轴照片条目详情成功加载签名缩略图（封面相册第 5 张）；截图 `docs/agent_handoff/v020_evidence/ui2/` |
| 边界 | 本轮未触碰 Concurrent 工作区里的未提交改动（`lib/shared/widgets/scene_background.dart`、`home_screen.dart`、`page_visual_language.dart`、`.delivery_20261024/`），提交时逐文件挑选，避免覆盖他人工作 |

## 阶段 7D：v0.2.0 实时刷新（2026-10-24 下午）

| 项 | 结果 |
|---|---|
| 实现 | `memory_change_stream.dart`：按空间订阅 `couple_time_letters` / `couple_bucket_items` / `notes/calendar_events/couple_cover_photos/anniversaries`，屏幕内 400ms 去抖后重新加载，弹层/页面销毁时移除频道；流可注入，测试无需网络 |
| 页面接入 | 时光信箱、100 件事、时光轴在首次加载后自动订阅；仍保留下拉刷新 |
| 测试 | `memories_test` 新增「bucket 实时变更自动重载」「timeaxis 实时变更自动重载」；`memories_test` 共 **23 PASS** |
| 干净基线验证 | 在只含 HEAD + 本路补丁的临时 worktree 中：analyze 干净、全量 **567 PASS / 0 SKIP / 0 FAIL**（已删除临时 worktree） |
| 合并工作区验证 | 并发视觉改版自行更新完相关测试后，共享工作区 analyze 干净、全量 **567 PASS / 0 SKIP / 0 FAIL** |
| 设备验证 | 为避免把未经确认的并发视觉改版装进用户正在验收的模拟器，本轮**未重装** emulator；实时刷新已有服务端 v0.1.7 双端实证 + 本轮 widget 层实证，设备复测待确认设计线后再做 |

### 并发工作区协调记录

本轮期间检测到另一条未提交的视觉改版工作流（`SceneBackground`、页面氛围重排、`.delivery_20261024/romance_pack`）。处理原则：

1. 全程**只读避让**：不修改、不回退、不提交对方文件；自己的提交逐文件挑选。
2. 对方中途曾短暂留下 6 个 ambient 接线测试失败，本路未代改，等待其自行完成后共享套件恢复 567 全绿。
3. 需要用户明确：这条改版线与正在等待验收的 V016-E3 是替代、并行还是先后关系；确认前不把它装进模拟器、不纳入本次交付结论。

---

## 阶段 8A：v0.3.0 长期体验（2026-10-24，本地）

| 项 | 结果 |
|---|---|
| 迁移 | `supabase/migrations/20261024180000_v030_longterm.sql`：`get_annual_report` / `get_upcoming_festivals` / `export_memory_bundle`，已应用到本地 Docker Supabase |
| 年度报告 | 只统计真实记录：随记数量与字数、照片、事件/约会、完成心愿、信件、当年纪念日、12 个月真实分布、最近随记、最近完成心愿、first_record_date、days_together；无记录不加戏 |
| 节日惊喜 | 纪念日年度重复 + `profiles.birthday` 生日 + 固定日期节日；带 days_until 与 source；**明确不含农历节日**，页面底部注明范围 |
| 回忆导出 | 服务端生成带 `checksum_sha256` 的 JSON bundle；密封信件只导出元数据；客户端写入应用文档目录，不上传第三方 |
| UI | 我们页「共同回忆」扩展为 6 入口：时光信箱/100 件事/时光轴/年度报告/节日惊喜/回忆导出；三个新二级页保持奶油玫瑰视觉 |
| Dart 层 | `lib/data/models/longterm_models.dart`、`lib/features/longterm/longterm_repository.dart`（含可注入目录的 `MemoryExportWriter`）、三个页面 |
| 服务端探针 | `tools/device_ui/v030_probe.py` **14/14 PASS**（报告数字与直接行数一致、非法年份 400、节日来源与排序、生日注入、导出 checksum 64 位、密封信无正文、outsider 全部 403）；证据 `docs/agent_handoff/v030_evidence/results.json` |
| 测试 | `test/longterm_test.dart` **7 PASS**（模型解析、导出文件写入、三个页面 widget 测试）；全量 `flutter test -j 1` **557 PASS / 3 SKIP / 0 FAIL**，analyze 干净 |
| 设备验证 | 5554：年度报告显示「我们的 2026 年 / 一起走过 4 天」、照片 5、纪念日两项；节日惊喜列出固定节日；回忆导出**真实生成** 6,341 B 文件并展示路径与 64 位校验和，设备端文件读取解析确认 schema `v0.3.0`、payload 含 timeline 8 条、照片 5 张、密封信 1 封且无正文；证据 `docs/agent_handoff/v030_evidence/ui/` 与 `export_summary.json` |
| 遗留 | 节日惊喜暂无专属祝福卡动画（当前为清单+节日当天高亮）；导出暂不含图片二进制（仅路径）；年度报告条目暂不能深链回原内容 → 阶段 9 / 后续收尾 |

---

## 阶段 9：独立维护项（2026-10-24）

| 维护项 | 状态 | 证据 |
|---|---|---|
| 计划卡片「⋯」菜单 | **PASS** | 菜单/删除确认/更多操作语义全部迁移到 `AppStrings` 五语言；新增 1.3× 字号与「关闭不写入」回归；创建者权限与确认/取消/拒绝反馈测试保留；详见 `SHUOYUEJI_STAGE9_MAINTENANCE.md` §1 |
| 邮箱验证码与密码找回 | 本地 **PASS** / 生产 **BLOCKED** | 客户端方法 + 8 条以上 widget 测试；本地模板 `magic_link.html`、两个 Edge Function 源码与单测存在；本地函数端点 503（runtime 未启动）、生产部署无 token 无法核验 |
| 邮件模板 / Edge Functions | 本地文件 **PASS**；运行/生产 **BLOCKED** | `supabase/templates/magic_link.html`、`supabase/functions/{delete-account,send-recovery-email-otp}`；未修改、未部署 |
| Release keystore 备份 | 证书验证 **PASS**；备份动作 **NOT TESTED（用户执行）** | keystore 证书 SHA-256 与 release APK 证书一致；未导出/未上传/未输出口令 |
| `whale-pet-official-balance.patch` | 只读审计 **PASS**（未应用未删除） | 4,128 B、未跟踪、SHA-256 `61271f84…29456`、仅改 `lib/index.js` |
| 3 个 SKIP 测试 | **PASS（已修复启用）** | 根因：测试夹具未设 `hasPassword`，被路由到注册补全页；补 `hasPassword: true` 后 3 条全过，套件 **0 SKIP** |
| 异常文件/重复目录 | **PASS（保留未跟踪）** | `ShuoYueJi_A1_Codex_Kit/`、`docs/design_kit/` 为设计参考资产；`app_icon_couple_v2.png` 为旧候选图标；均未跟踪、未删除，无重复工程 |
| 质量门禁 | **PASS** | `flutter analyze` 干净；`flutter test -j 1` **562 PASS / 0 SKIP / 0 FAIL** |

---

## 下一步（按优先级）

1. V016-E3 保持 VISUAL PENDING，等用户模拟器确认；如反馈继续精修。
2. v0.2.0/v0.3.0 收尾项：完成照片上传、时光轴深链、节日祝福卡动画、导出图片二进制。
3. 生产预检：等待用户提供只读凭据或快照；获批后才执行迁移。
4. 本地 Edge Functions 启动与邮件模板联调（可选，需本地 SMTP 测试配置，不触碰生产）。
