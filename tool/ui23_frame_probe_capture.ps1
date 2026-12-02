$ErrorActionPreference = 'Stop'
Set-Location 'F:\Between-Us'
$adb = 'C:\Users\24866\AppData\Local\Android\Sdk\platform-tools\adb.exe'
$dev = 'emulator-5556'
$pkg = 'com.peakvision.between_us'
$out = 'docs\ui-2.3\device\release\frame-probe-samples.txt'

Write-Host '== install profile build with probe =='
& $adb -s $dev install -r build\app\outputs\flutter-apk\app-profile.apk | Select-Object -Last 1
& $adb -s $dev shell am force-stop $pkg | Out-Null
& $adb -s $dev logcat -c
Start-Sleep -Seconds 2
& $adb -s $dev shell am start -n "$pkg/.MainActivity" | Out-Null
Start-Sleep -Seconds 10

Write-Host '== steady state: home animation 15 s =='
Start-Sleep -Seconds 15

Write-Host '== tab switch cycle =='
foreach ($t in @(@(400,2255), @(675,2255), @(945,2255), @(135,2255))) {
  & $adb -s $dev shell input tap $t[0] $t[1] | Out-Null
  Start-Sleep -Seconds 4
}
Start-Sleep -Seconds 3

$lines = & $adb -s $dev logcat -d 2>$null |
  Where-Object { $_ -match 'frame-probe|\[Perf\] tab\.select|\[Perf\] home\.first_frame|\[Perf\] home_shell_mounted|\[Perf\] bootstrap_done|\[Perf\] main_start' } |
  ForEach-Object { $_.Trim() }

$header = @(
  '# UI 2.3 frame-probe samples (2026-11-27)',
  '# Device: AVD ui23_release_verify (android-35 google_apis x86_64, pixel_6,',
  '#         4096 MB, renderer "Android Emulator OpenGL ES Translator").',
  '# Build: flutter build apk --profile --dart-define=UI23_FRAME_PROBE=true',
  '#        (profile = AOT, same code path as release; only debuggable flag set)',
  '# Source: adb logcat, captured by tool/ui23_frame_probe_capture.ps1.',
  '# build_ms / raster_ms are FrameTiming percentiles per ~3 s window.',
  '# The emulator renders through a software GL translator, so raster numbers',
  '# describe the host GPU path, not a phone GPU. See',
  '# RELEASE_ACCEPTANCE_SUPPLEMENT.md section 4.',
  ''
)
Set-Content -Path $out -Value ($header + $lines) -Encoding UTF8
Write-Host "probe lines=$($lines.Count) bytes=$((Get-Item $out).Length)"

Write-Host '== restore the shipped release APK =='
& $adb -s $dev install -r build\release\between-us-20261127-124217-release.apk | Select-Object -Last 1
& $adb -s $dev shell am force-stop $pkg | Out-Null
& $adb -s $dev logcat -c
Start-Sleep -Seconds 2
& $adb -s $dev shell am start -W -n "$pkg/.MainActivity" | Select-String -Pattern 'Status|TotalTime' | ForEach-Object { $_.Line.Trim() }
Start-Sleep -Seconds 8
& $adb -s $dev logcat -d 2>$null | Select-String -Pattern 'Bootstrap ready|frame-probe' | ForEach-Object { $_.Line.Trim() } | Select-Object -First 4
