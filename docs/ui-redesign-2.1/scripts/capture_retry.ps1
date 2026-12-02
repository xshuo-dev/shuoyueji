$ErrorActionPreference = 'Continue'
$emu = "$env:LOCALAPPDATA\Android\Sdk\emulator\emulator.exe"
$adb = "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe"
$out = 'F:\Between-Us\reports\ui21-after'
$names = @('01-home', '02-calendar', '03-plans', '04-us')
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
function Ensure-Emu {
  if (-not (Test-Alive)) { Start-Emu; "  (re)started emulator" }
  return (Wait-Boot)
}

foreach ($p in 0, 1, 2, 3) {
  $ok = $false
  for ($attempt = 1; $attempt -le 3 -and -not $ok; $attempt++) {
    if (-not (Ensure-Emu)) { "  boot fail attempt $attempt"; continue }
    & $adb -s emulator-5556 shell settings put global animator_duration_scale 1 | Out-Null
    & $adb -s emulator-5556 shell am force-stop com.peakvision.between_us | Out-Null
    & $adb -s emulator-5556 shell am start -n com.peakvision.between_us/.MainActivity | Out-Null
    Start-Sleep -Seconds 16
    if ($p -ne 0) {
      & $adb -s emulator-5556 shell input tap $($xs[$p]) 2280 | Out-Null
      Start-Sleep -Seconds 3
    }
    $target = "$out\$($names[$p]).png"
    & $adb -s emulator-5556 shell screencap -p /sdcard/shot.png | Out-Null
    Remove-Item $target -ErrorAction SilentlyContinue
    & $adb -s emulator-5556 pull /sdcard/shot.png $target 2>&1 | Out-Null
    if ((Test-Path $target) -and (Get-Item $target).Length -gt 40000) {
      "page $p -> $((Get-Item $target).Length) bytes (attempt $attempt)"
      $ok = $true
    } else {
      "page $p attempt $attempt empty/failed"
    }
  }
}
"done"