# E5 开发效率诊断（2026-10-24 21:40 现场）

## 1. 现场进程 / 资源

| 项 | 结果 |
|---|---|
| ADB | emulator-5554 / emulator-5556 在线；versionCode 4007；前台为 `com.peakvision.between_us/.MainActivity` |
| 构建进程 | 无 flutter/dart/gradle client 正在运行；Gradle daemon（java）空闲常驻约 1.3GB |
| 模拟器 | 2 × qemu-system-x86_64-headless，各约 30–50% CPU，运行约 5 分钟 |
| 无关进程 | `pythonw F:\Codex-Token-Overlay\ui_layer.py`（13:15 起，累计 CPU 2082s，第三方工具，与本项目无关，未处理） |
| GPU | RTX 4060 Laptop：利用率 4%，显存 2215/8188 MiB 已用，空闲 5.7GB |
| 磁盘 | F 盘剩余 48.7GB |
| 锁 / 卡死 | 无 Gradle 锁等待、无无输出挂起命令；上一次 “Install and capture final E5 static pages” 已正常结束（截图时间 21:38:37–21:38:53） |

## 2. 各环节实测耗时

| 环节 | 实测 | 说明 |
|---|---|---|
| 模型下载（DreamShaper 8，2.13GB） | **21.5 分钟** | hf-mirror 实测约 1.65MB/s；一次性成本 |
| 失败的 CUDA PyTorch 下载 | **约 28 分钟浪费** | 2.6GB 轮子 0.8MB/s、多次断流；随后改用 Vulkan 引擎，未再装 torch |
| 候选生成（640×960，22 steps） | **16–18s/张**，20 张约 5.5 分钟 | RTX 4060 Vulkan，约 5.5 it/s |
| Hires（1080×1620，12 steps） | **58–60s/张**，4 张约 4 分钟 | 一次性 |
| Flutter analyze | **57.6s**（含工具冷启动） | 每阶段一次 |
| `flutter test -j 1` | **79.3s**（610 PASS） | 每阶段一次 |
| `flutter build apk --debug --target-platform android-x64` | **41s**（增量） | 替代默认通用 APK |
| `adb install -r` | 通用 192.3MB：**4.2s**；x64 170.2MB：**2.2s** | streaming install |
| `am start -W` 首帧 | 通用 **9.2s**；x64 **5.8s**（暖机） | 冷启动（模拟器刚 boot）曾 **2m18s**（logcat Fully drawn） |
| 截图 | **0.4–0.7s/张** | PNG 1080×2400 |
| 四页采集（旧流程） | **约 30–45s** | 每页固定 3–4s + 启动盲等 20–45s |
| 四页采集（新脚本） | **约 7.4s**（启动可见 2.5s + 每页 1.6–2.0s） | 见 §3 |

## 3. 已落实的优化

1. **不再装 CUDA/PyTorch**：改用 `stable-diffusion.cpp` Vulkan 二进制，GPU 直接可用，省掉 2.6GB 下载与装环境风险。
2. **模拟器专用 x64 debug 构建**：`flutter build apk --debug --target-platform android-x64`；APK 192.3→170.2MB，安装 4.2→2.2s，暖机首帧 9.2→5.8s。
3. **批量化改动**：静态图/UI 修改攒批后再构建一次；同一阶段只做一次完整 `analyze + test`，微调只跑定向测试。
4. **采集脚本化**：新增 `tools/device_ui/capture_scene_pages.py`，轮询等 shell 真正可见（不再盲等 20–45s），每页 1.2s settle，输出各阶段耗时；四页采集 30–45s → **7.4s**。
5. **顺序执行重任务**：图片生成/下载与 Flutter 构建/测试不再并发，避免抢 CPU/GPU 导致模拟器崩溃与超时。
6. **环境恢复流程固化**：Docker Desktop→`supabase start`→两个 AVD 依次启动→轮询 `sys.boot_completed`→安装/启动；不清理任何设备数据或数据卷。
7. **停止无反馈的无限美术迭代**：静态 v2 收口后不再擅自重生成，等待用户 E5-02 验收。

## 4. 仍存在的成本与风险

- 模拟器在本机高负载下曾两次整体退出（伴随 Docker 停止），恢复约 3–5 分钟；已通过串行化重任务规避。
- debug 包冷启动（模拟器刚 boot 后首次绘制）仍可能 1–2 分钟，属 Flutter debug JIT + 本地 Supabase 初始化；暖机后 5.8s。
- 模型下载/首轮环境搭建是一次性成本；后续美术迭代只需 GPU 生成（每张 ~16–18s / hires ~1min）。
- 未做 Hot Reload：当前工具链无法稳定向 `flutter run` 注入热重载输入，故采用“批量改动 + x64 构建 + 脚本采集”替代；若后续允许长驻 `flutter run`，可再省每轮 ~40s 构建。

## 5. 结论

本轮真正的低效来源不是生成或测试，而是：**错误的 CUDA 下载路线（约 28 分钟）→ 模型下载一次性 21.5 分钟 → 模拟器冷启动/恢复（每次 2–5 分钟）→ 固定盲等与重复构建**。
已消除/降低后三项：x64 构建 + 脚本采集 + 批量化，采集环节耗时约降 75%，安装/首帧约降 37–48%；美术质量未做任何降级，E5 静态仍停在验收节点。
