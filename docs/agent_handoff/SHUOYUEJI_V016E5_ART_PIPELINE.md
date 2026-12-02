# V016-E5 · 四境浪漫 · 静态美术生成管线（本地 Vulkan）

> 目的：记录四张静态背景插画的来源、许可、生成参数与集成方式，保证可复现、可追溯。
> 生成时间：2026-10-24 ｜ 生成机器：本机 RTX 4060 Laptop（8GB，驱动 566.24，Vulkan）
> 本文件不含任何账号、密钥或生产连接信息。

## 1. 工具链与许可

| 组件 | 版本 / 文件 | 许可 | 位置 |
|---|---|---|---|
| 推理引擎 | stable-diffusion.cpp `master-1000-95ff762` Win-Vulkan 二进制 | MIT | `F:\dsh_e5_art\sd\`（仓库外） |
| 基础模型 | DreamShaper 8 pruned（`DreamShaper_8_pruned.safetensors`，2.13GB） | CreativeML OpenRAIL-M（允许生成与使用，含使用限制；生成图由本项目自用） | `F:\dsh_e5_art\models\`（仓库外） |
| 生成脚本 | `run_candidates.py` / `run_candidates2.py` / `run_hires.py` | 项目内自用 | `F:\dsh_e5_art\`（仓库外） |
| 后处理 | `finish_plates2.py` / `make_notes_plate.py`（Pillow/numpy） | 项目内自用 | 同上 |

- 未安装 CUDA / PyTorch / diffusers；未改动系统级环境；模型与二进制均放在仓库外。
- 四张插画为**本地模型生成的原创素材**，未使用第三方版权图片/原型 HTML。

## 2. 生成与筛选

- 每页先生成 **5–6 个 640×960 候选**（22 steps、CFG 7.0、euler_a），人工挑选构图/无人物/无文字水印的候选。
- 选中候选做 hires 二次采样至 **1080×1620**（12 steps、denoise 0.38、Latent upscaler）。
- 后处理统一为 **1080×2400** 页面底图：按场景补全底部（奶油纸面 / 水雾 / 夜色→奶油），统一降饱和、轻提亮、暖色偏移、柔和暗角与纸纹颗粒，导出 WebP quality 90。
- 记录每页 seed：home `home_rose_garden_v2_s27183`；calendar `calendar_moon_lake_s3350`；notes `notes_autumn_maple_v2_s7717`；us `us_milky_way_s1207`。

## 3. 提示词（摘要）

通用基底：
`delicate romantic watercolor illustration, soft gouache painting, fine paper texture, elegant, high-end storybook, refined negative space`

- 首页：奶油/腮红玫瑰花园近景、石墙攀爬玫瑰、鼠尾草叶、象牙碎石小径、晨光、中央留白，no people/architecture。
- 日历：浅暮色天空、清晰满月、银蓝月光、平静雾湖、远山倒影、香槟/雾蓝色调，no people/boat。
- 计划笔记：左上方单枝优雅枫树、陶土/绯红掌状叶、暖象牙宣纸、柔和窗光、大量留白，no people/window/frame。
- 我们：深蓝紫银河、柔和星云、斜向银河带、星团与尘埃、底部过渡到暖奶油，no people。

负向词统一包含：text/watermark/logo/photo/people/person/boat/window/frame/vignette/border/noisy dots 等。

## 4. 集成方式

- 资产：`assets/scenes/{home_rose_garden,calendar_moon_lake,notes_autumn_maple,us_milky_way}.webp`（1080×2400）。
- `SceneArtAssets.enabled = true`；`RomanticSceneBackground(useRasterArt: true)` 渲染 `Image.asset(... BoxFit.cover, alignment: topCenter)`，缺失时回退旧 painter；静态层仍在 `RepaintBoundary` 缓存内。
- **E5-01 只展示静态美术**：`SceneArtAssets.motionEnabled = false`，不启动场景动画；`E5-03` 静态验收通过后再开启动态层。
- 深色模式：对 raster 层整体加 `deepNight` 55% 叠色，不重绘插画。

## 5. 已知问题（E5-02 用户验收前记录）

1. 日历：月卡/详情卡仍遮住湖面与倒影的大部分，已把 pinned header 与月卡改为半透明（0.78/0.87）让纹理透出，但“完整湖面”仍未充分展示；可能需要进一步改卡片布局或专用构图。
2. 首页：插画被顶部奶油纱与半透明卡片稀释，整体偏淡、偏雾；需再调 scrim/卡片材质或换更明亮的构图。
3. 计划笔记：枫枝已缩到右侧 55% 并淡出边缘，基本不压标题，但叶簇与空状态信封仍有轻微交叠。
4. 月亮尺寸偏大（约 90dp 视觉直径），与 E4 设计的 55–78dp 不一致；E5 允许重新定调，需用户确认。
5. 我们页：已改为深色状态栏 + 浅色标题 + 夜空插画；长标题/英文/大字号下需再验证。
6. 位图在 0.70 缩放下已改为 1.0 渲染，Profile 性能尚未针对 raster 层复测。

## 6. 复现命令（摘要）

```powershell
# 候选
F:\dsh_e5_art\venv\Scripts\python.exe F:\dsh_e5_art\run_candidates.py
# hires 选中候选
F:\dsh_e5_art\venv\Scripts\python.exe F:\dsh_e5_art\run_hires.py
# 生成 1080x2400 页面底图
python F:\dsh_e5_art\finish_plates2.py
```

## 7. v2 微调（2026-10-24 晚）

- 首页换成 `home_rose_garden_v3_hires`（玫瑰花廊/花园近景，无人物，seed 3350，hires denoise 0.40），替换原拱廊构图。
- 日历 pinned header / 月卡透明度进一步下调（0.58 / 0.74），让远山与雾湖纹理透出；日期文字保持深色高对比。
- 计划笔记枫枝缩至 0.55 宽度、右对齐并羽化边缘；空状态信封从 156×124 缩到 128×101。
- 证据：`docs/agent_handoff/v016e5_evidence/art_round4/`。
- 仍未解决：日历正湖面/倒影仍被内容卡片遮挡大部分；动效保持关闭，等待 E5-02 静态验收。
