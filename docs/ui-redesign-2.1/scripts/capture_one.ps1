$ErrorActionPreference = 'Continue'
$emu = "$env:LOCALAPPDATA\Android\Sdk\emulator\emulator.exe"
$adb = "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe"
$repo = 'F:\Between-Us'
$out = "$repo\reports\ui21-after"
$page = [int]$args[0]
$wait = if ($args.Count -gt 1) { [int]$args[1] } else { 20 }
$names = @('01-home', '02-calendar', '03-plans', '04-us')

function Test-Alive { return (((& $adb devices) -join ' ') -match 'emulator-5556\s+device') }
function Start-Emu {
  $cmd = '"' + $emu + '" -avd between_us_api35 -no-window -no-snapshot -no-audio -no-boot-anim -gpu swiftshader_indirect -memory 4096 -port 5556'
  Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{CommandLine=$cmd} | Out-Null
  "started emulator"
}
function Wait-Boot {
  for ($i = 0; $i -lt 60; $i++) {
    if (Test-Alive) {
      $b = & $adb -s emulator-5556 shell getprop sys.boot_completed 2>$null
      if ($b -and $b.Trim() -eq '1') { return $true }
    }
    Start-Sleep -Seconds 2
  }
  return $false
}

if (-not (Test-Alive)) { Start-Emu; if (-not (Wait-Boot)) { "boot failed"; exit 1 } }
& $adb -s emulator-5556 shell settings put global animator_duration_scale 1 | Out-Null
& $adb -s emulator-5556 shell am force-stop com.peakvision.between_us | Out-Null
& $adb -s emulator-5556 shell am start -n com.peakvision.between_us/.MainActivity | Out-Null
Start-Sleep -Seconds $wait
if ($page -ne 0) {
  $x = @(0, 405, 675, 945)[$page]
  & $adb -s emulator-5556 shell input tap $x 2280 | Out-Null
  Start-Sleep -Seconds 3
}
$target = "$out\$($names[$page]).png"
& $adb -s emulator-5556 shell screencap -p /sdcard/shot.png | Out-Null
Remove-Item $target -ErrorAction SilentlyContinue
& $adb -s emulator-5556 pull /sdcard/shot.png $target | Out-Null
if (Test-Path $target) { "page $page -> $((Get-Item $target).Length) bytes" } else { "page $page FAILED" }