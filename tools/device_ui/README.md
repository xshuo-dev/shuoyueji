# Device UI driver（`tools/device_ui`）

Windows 本机上用 ADB + `uiautomator` 驱动两台模拟器做真机验收的小工具集。**不含业务逻辑，不参与 App 构建**，只用于取证与操作。

## 为什么会有这个目录：UTF-8/GBK 解码故障的根因

Qoder 交接时，`uiautomator dump` 的 XML 在脚本里被当成**系统默认文本**解码。中文 Windows 的
`locale.getpreferredencoding()` 是 `cp936`（GBK），而 `adb` 输出的 XML 是 UTF-8：

```
locale preferred: cp936
adb exec-out cat /sdcard/window.xml  ->  7076 bytes
utf-8  decode: OK（含中文）
cp936  decode: UnicodeDecodeError: 'gbk' codec can't decode byte 0xb1 in position 3796
```

只要界面出现一个中文字符（「管理封面」「添加照片」），GBK 解码就会抛错；用
`errors='ignore'` 掩盖则会静默丢字节，把节点树弄坏。

**修复原则**（已落实到 `adb_ui.py`）：

1. `subprocess.run([...], capture_output=True)` 只拿 `bytes`，不传 `text=True`；
2. 直接把原始字节交给 `xml.etree.ElementTree.fromstring()`，由 XML 声明决定编码；
3. 不使用 `errors='ignore'`；
4. dump 失败 / 空文档 / 解析失败有上限重试，并保留原始 XML 作为证据；
5. 控件定位走 `text` / `content-desc` / `resource-id` / `class` + `bounds`，不写死像素坐标；
6. 截图、日志一律按二进制写盘，避免 PowerShell 重定向把内容转成 UTF-16。

## 文件

| 文件 | 用途 |
|---|---|
| `adb_ui.py` | 字节安全的 adb/uiautomator 驱动与 CLI（dump/find/tap/swipe/key/shot/launch/logcat） |
| `carousel_probe.py` | 定时截图 + 取英雄区平均色，输出轮播切换时间点（自动播放 / 手动滑动静默窗口） |
| `rls_probe.py` | 用本机 JWT secret 签发的真实 JWT 访问 Kong，验证相册 RLS 与私有 Storage 隔离 |

## 用法

```powershell
# 看当前层级（节点带 text/desc/id/class/bounds）
python tools/device_ui/adb_ui.py -s emulator-5554 dump

# 按语义找控件并点击
python tools/device_ui/adb_ui.py -s emulator-5554 tap --desc "添加照片"

# 精确匹配（避免 "移除" 命中 "移除这张照片"）
python tools/device_ui/adb_ui.py -s emulator-5554 tap --desc "移除" --exact

# 录证据
python tools/device_ui/adb_ui.py -s emulator-5554 shot docs/agent_handoff/v016c_evidence/x.png

# 轮播计时（17 秒，每 0.4 秒一帧）
python tools/device_ui/carousel_probe.py -s emulator-5554 --seconds 17 --interval 0.4 `
    --out docs/agent_handoff/v016c_evidence/carousel.csv

# RLS/Storage 隔离（密钥只经环境变量，不落盘、不打印）
$env:SUPABASE_ANON_KEY = (Select-String -Path lib\app\supabase_config.dart -Pattern "sb_publishable_[A-Za-z0-9_]+").Matches.Value
$env:SUPABASE_JWT_SECRET = (docker exec supabase_auth_between_us printenv GOTRUE_JWT_SECRET).Trim()
python tools/device_ui/rls_probe.py --space <space> --member <profile> --outsider <profile> --storage-path <object>
```

`ADB` 环境变量可覆盖 adb 路径；默认取 `%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe`。

## 注意

- 只连本机模拟器；`rls_probe.py` 只对 `http://127.0.0.1:54321` 的本机 Docker 栈使用。
- 不要打印或提交 `GOTRUE_JWT_SECRET`、anon key 之外的服务端密钥。
- `input swipe` 对 `ReorderableDragStartListener` 这类“按下即拖”的控件，需要更慢的滑动（例如 4000ms），
  250ms 的快滑会被当成点击/惯性手势，不会开始排序。
