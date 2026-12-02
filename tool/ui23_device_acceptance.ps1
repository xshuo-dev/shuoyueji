# UI 2.3 real-device acceptance runner.
#
# One command, five checks, no fabrication: if no device is attached the script
# prints NOT VERIFIED and exits 0 without writing any evidence file. Every
# artifact it does write comes from the attached device.
#
# What it does:
#   1. four tabs   - screenshot each tab at the top and scrolled
#   2. motion      - four frames ~2.2 s apart on home; identical hashes mean the
#                    scene is paused (reduce-motion or animations disabled)
#   3. frame time  - `[frame-probe]` samples (needs --dart-define=UI23_FRAME_PROBE)
#                    plus cold-start timings from `am start -W`
#   4. memory      - `dumpsys meminfo` PSS/RSS/Java heap
#   5. TalkBack    - enable TalkBack, dump semantics per tab, count labelled nodes
#
# Screenshots use `shell screencap` + `pull` (binary-safe on every pwsh version);
# tap/swipe coordinates are derived from `wm size`, so any resolution works.
#
# Usage:
#   pwsh -NoProfile -File tool/ui23_device_acceptance.ps1                # full run
#   pwsh -NoProfile -File tool/ui23_device_acceptance.ps1 -SkipTalkBack  # no a11y pass
#   pwsh -NoProfile -File tool/ui23_device_acceptance.ps1 -Out docs/ui-2.3/device/prod
#
# The device must already have the app installed and signed in; this script
# never installs, uninstalls or clears data.

param(
  [string]$Out = 'docs/ui-2.3/device/device-run',
  [string]$Serial = '',
  [string]$AdbPath = 'C:\Users\24866\AppData\Local\Android\Sdk\platform-tools\adb.exe',
  [switch]$SkipTalkBack
)

$ErrorActionPreference = 'Stop'
Set-Location (Split-Path -Parent $PSScriptRoot)

$adb = $AdbPath
$pkg = 'com.peakvision.between_us'

function Adb {
  param([string[]]$ArgList)
  if ($Serial) { & $adb -s $Serial @ArgList } else { & $adb @ArgList }
}

$devices = @(Adb @('devices') | Select-String -Pattern '\sdevice$')
if (-not $devices) {
  Write-Host 'device      : NONE'
  Write-Host 'result      : NOT VERIFIED - attach a phone (adb devices must show "device") and re-run.'
  Write-Host 'note        : emulator numbers are never reported as phone results.'
  exit 0
}

$isEmulator = ($devices[0].Line -match '^emulator-')
New-Item -ItemType Directory -Force -Path $Out | Out-Null
$report = Join-Path $Out 'device-report.txt'
$apkName = if (Test-Path build\release) {
  (Get-ChildItem build\release -Filter *.apk | Sort-Object LastWriteTime -Descending | Select-Object -First 1).Name
} else { 'n/a' }
Set-Content -Path $report -Value @(
  "date      : $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')",
  "device    : $($devices[0].Line.Trim())",
  "emulator  : $isEmulator",
  "apk       : $apkName"
) -Encoding UTF8

# --- geometry from the device, not hard-coded ------------------------------
$sizeLine = (Adb @('shell', 'wm', 'size') | Select-Object -Last 1).ToString()
if ($sizeLine -match '(\d+)x(\d+)') { $W = [int]$Matches[1]; $H = [int]$Matches[2] } else { $W = 1080; $H = 2400 }
$tabX = @(0..3 | ForEach-Object { [int]($W * ($_ + 0.5) / 4) })
$tabY = [int]($H - 0.060 * $H)              # bottom navigation band
$swipeX = [int]($W / 2)
$swipeTop = [int]($H * 0.30)
$swipeBot = [int]($H * 0.78)
Add-Content $report "geometry    : ${W}x${H} tabY=$tabY"

function Shot {
  param([string]$Path)
  Adb @('shell', 'screencap', '-p', '/sdcard/ui23-shot.png') | Out-Null
  Adb @('pull', '/sdcard/ui23-shot.png', $Path) | Out-Null
}
function TapTab { param([int]$i) Adb @('shell', 'input', 'tap', "$($tabX[$i])", "$tabY") | Out-Null }
function SwipeUp { Adb @('shell', 'input', 'swipe', "$swipeX", "$swipeBot", "$swipeX", "$swipeTop", '260') | Out-Null }
function SwipeDown { Adb @('shell', 'input', 'swipe', "$swipeX", "$swipeTop", "$swipeX", "$swipeBot", '260') | Out-Null }

Adb @('shell', 'input', 'keyevent', 'KEYCODE_WAKEUP') | Out-Null
Adb @('shell', 'wm', 'dismiss-keyguard') | Out-Null
Adb @('shell', 'svc', 'power', 'stayon', 'true') | Out-Null
Start-Sleep -Seconds 1

# --- 1. four tabs -----------------------------------------------------------
$tabs = @('home', 'calendar', 'plans', 'us')
for ($i = 0; $i -lt $tabs.Count; $i++) {
  TapTab $i
  Start-Sleep -Seconds 3
  Shot (Join-Path $Out "tab-$($tabs[$i])-top.png")
  SwipeUp; Start-Sleep -Milliseconds 250; SwipeUp; Start-Sleep -Milliseconds 250; SwipeUp
  Start-Sleep -Seconds 1
  Shot (Join-Path $Out "tab-$($tabs[$i])-scrolled.png")
  SwipeDown; SwipeDown; SwipeDown; SwipeDown
  Add-Content $report "tab.$($tabs[$i]) : captured"
}

# --- 2. motion -------------------------------------------------------------
TapTab 0
Start-Sleep -Seconds 3
$hashes = @()
for ($f = 1; $f -le 4; $f++) {
  $p = Join-Path $Out "motion-frame-$f.png"
  Shot $p
  $hashes += (Get-FileHash $p -Algorithm SHA256).Hash.Substring(0, 10)
  Start-Sleep -Milliseconds 2200
}
$unique = ($hashes | Select-Object -Unique).Count
$motionVerdict = if ($unique -gt 1) { "ANIMATING ($unique/4 distinct frames)" } else { 'STATIC (4/4 identical - reduce-motion, or animations disabled on the device)' }
Add-Content $report "motion      : $motionVerdict"

# --- 3. frame time + cold start -------------------------------------------
$pidApp = (Adb @('shell', 'pidof', $pkg) | Out-String).Trim()
if ($pidApp) {
  $samples = @(Adb @('logcat', '-d', "--pid=$pidApp") | Select-String -Pattern 'frame-probe' | ForEach-Object { $_.Line.Trim() })
  if ($samples.Count) {
    Set-Content -Path (Join-Path $Out 'frame-probe.txt') -Value $samples -Encoding UTF8
    Add-Content $report "frame-probe : $($samples.Count) windows -> frame-probe.txt"
  } else {
    Add-Content $report 'frame-probe : no samples (rebuild with --dart-define=UI23_FRAME_PROBE=true)'
  }
}
# force-stop first so `am start -W` measures a true cold start (data is kept)
Adb @('shell', 'am', 'force-stop', $pkg) | Out-Null
Start-Sleep -Seconds 1
$cold = @(Adb @('shell', 'am', 'start', '-W', '-n', "$pkg/.MainActivity") | Select-String -Pattern 'Status|LaunchState|TotalTime|WaitTime' | ForEach-Object { $_.Line.Trim() })
Add-Content $report "cold-start  : $($cold -join ' | ')"

# --- 4. memory (re-fetch pid: the cold start above restarted the process) --
$pidApp = (Adb @('shell', 'pidof', $pkg) | Out-String).Trim()
if ($pidApp) {
  $info = @(Adb @('shell', 'dumpsys', 'meminfo', $pkg) | Select-String -Pattern 'TOTAL PSS|TOTAL RSS|Java Heap|Native Heap|Graphics' | ForEach-Object { $_.Line.Trim() })
  Add-Content $report "memory      : $($info -join ' | ')"
}

# --- 5. TalkBack -----------------------------------------------------------
if ($SkipTalkBack) {
  Add-Content $report 'talkback    : SKIPPED by flag'
} else {
  $tb = 'com.google.android.marvin.talkback/com.google.android.marvin.talkback.TalkBackService'
  Adb @('shell', 'settings', 'put', 'secure', 'enabled_accessibility_services', $tb) | Out-Null
  Adb @('shell', 'settings', 'put', 'secure', 'accessibility_enabled', '1') | Out-Null
  Start-Sleep -Seconds 3
  $tbDir = Join-Path $Out 'talkback'
  New-Item -ItemType Directory -Force -Path $tbDir | Out-Null
  for ($i = 0; $i -lt $tabs.Count; $i++) {
    TapTab $i; Start-Sleep -Milliseconds 120; TapTab $i   # TalkBack activates on a double tap
    Start-Sleep -Seconds 3
    Adb @('shell', 'uiautomator', 'dump', '/sdcard/tb.xml') | Out-Null
    Adb @('pull', '/sdcard/tb.xml', (Join-Path $tbDir "tb-$($tabs[$i]).xml")) | Out-Null
    Shot (Join-Path $tbDir "tb-$($tabs[$i]).png")
    [xml]$x = Get-Content (Join-Path $tbDir "tb-$($tabs[$i]).xml") -Raw
    $nodes = $x.SelectNodes('//node')
    $labelled = $x.SelectNodes('//node[@content-desc!="" or @text!=""]')
    Add-Content $report "a11y.$($tabs[$i])  : nodes=$($nodes.Count) labelled=$($labelled.Count)"
  }
  Adb @('shell', 'settings', 'put', 'secure', 'enabled_accessibility_services', '') | Out-Null
  Adb @('shell', 'settings', 'put', 'secure', 'accessibility_enabled', '0') | Out-Null
}

Add-Content $report ''
Add-Content $report 'result      : PASS (device run captured) - review the screenshots and frame-probe windows above.'
Write-Host "report      : $report"
Get-Content $report
