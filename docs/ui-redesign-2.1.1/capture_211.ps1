param(
  [int]$Page = 0,
  [string]$Name = "01-home",
  [string]$FontScale = "1.0",
  [int]$Night = 0,
  [string]$WidthDp = "",
  [int]$WaitSec = 22,
  [int]$Tries = 4
)
$ErrorActionPreference = 'Continue'
$emu = "$env:LOCALAPPDATA\Android\Sdk\emulator\emulator.exe"
$adb = "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe"
$out = 'F:\Between-Us\docs\ui-redesign-2.1.1\screenshots'
New-Item -ItemType Directory -Force -Path $out | Out-Null
$check = 'F:\Between-Us\docs\ui-redesign-2.1.1\check_frames.py'
$xs = @(0, 405, 675, 945)

function Test-Alive { return (((& $adb devices) -join ' ') -match 'emulator-5556\s+device') }
function Start-Emu {
  $cmd = '"' + $emu + '" -avd between_us_api35 -no-window -no-snapshot -no-audio -no-boot-anim -gpu swiftshader_indirect -memory 4096 -port 5556'
  Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{CommandLine=$cmd} | Out-Null
}
function Wait-Boot {
  for ($i = 0; $i -lt 45; $i++) {
    if (Test-Alive) {
      $b = & $adb -s emulator-5556 shell getprop sys.boot_completed 2>$null
      if ($b -and $b.Trim() -eq '1') { return $true }
    }
    Start-Sleep -Seconds 2
  }
  return $false
}

$target = Join-Path $out "$Name.png"
$probeA = Join-Path $out "_probe_a.png"
$probeB = Join-Path $out "_probe_b.png"
for ($attempt = 1; $attempt -le $Tries; $attempt++) {
  $wait = $WaitSec + (($attempt - 1) * 6)
  if (-not (Test-Alive)) { Start-Emu; "  (re)started emulator" }
  if (-not (Wait-Boot)) { "  boot fail $attempt"; continue }

  & $adb -s emulator-5556 shell settings put global animator_duration_scale 1 | Out-Null
  & $adb -s emulator-5556 shell settings put system font_scale $FontScale | Out-Null
  if ($Night -eq 1) { & $adb -s emulator-5556 shell cmd uimode night yes | Out-Null }
  else { & $adb -s emulator-5556 shell cmd uimode night no | Out-Null }
  if ($WidthDp -ne "") {
    $px = [int]([double]$WidthDp * 2.625)
    & $adb -s emulator-5556 shell wm size "${px}x2400" | Out-Null
    & $adb -s emulator-5556 shell wm density 420 | Out-Null
  } else {
    & $adb -s emulator-5556 shell wm size reset | Out-Null
    & $adb -s emulator-5556 shell wm density reset | Out-Null
  }
  $pkgs = & $adb -s emulator-5556 shell pm list packages 2>$null
  if (-not (($pkgs -join ' ') -match 'com.peakvision.between_us')) {
    '  installing apk'
    & $adb -s emulator-5556 install -r -t 'F:\Between-Us\build\app\outputs\flutter-apk\app-debug.apk' | Out-Null
  }
  Start-Sleep -Seconds 1
  & $adb -s emulator-5556 shell am force-stop com.peakvision.between_us | Out-Null
  & $adb -s emulator-5556 shell am start -n com.peakvision.between_us/.MainActivity | Out-Null
  Start-Sleep -Seconds $wait
  if ($Page -ne 0) {
    & $adb -s emulator-5556 shell input tap $($xs[$Page]) 2280 | Out-Null
    Start-Sleep -Seconds 3
  }
  & $adb -s emulator-5556 shell screencap -p /sdcard/a.png | Out-Null
  & $adb -s emulator-5556 pull /sdcard/a.png $probeA 2>&1 | Out-Null
  Start-Sleep -Seconds 4
  & $adb -s emulator-5556 shell screencap -p /sdcard/b.png | Out-Null
  & $adb -s emulator-5556 pull /sdcard/b.png $probeB 2>&1 | Out-Null

  if ((Test-Path $probeA) -and (Test-Path $probeB)) {
    $verdict = (& python $check $probeA $probeB) -join ' '
    "$Name attempt $attempt (${wait}s) -> $verdict"
    if ($verdict -match 'OK') {
      Copy-Item $probeB $target -Force
      Remove-Item $probeA, $probeB -ErrorAction SilentlyContinue
      "$Name -> $((Get-Item $target).Length) bytes"
      exit 0
    }
  } else {
    "$Name attempt $attempt (${wait}s) -> EMPTY"
  }
}
Remove-Item $probeA, $probeB -ErrorAction SilentlyContinue
"$Name FAILED"