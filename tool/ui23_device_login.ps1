$ErrorActionPreference = 'Stop'
$adb = 'C:\Users\24866\AppData\Local\Android\Sdk\platform-tools\adb.exe'
$dev = 'emulator-5556'
$dir = 'F:\Between-Us\docs\ui-2.3\device\release'
$pkg = 'com.peakvision.between_us'

function Tap([int]$x, [int]$y) { & $adb -s $dev shell input tap $x $y | Out-Null }
function Type-Text([string]$t) { & $adb -s $dev shell input text $t | Out-Null }
function Dump([string]$name) {
  & $adb -s $dev shell uiautomator dump "/sdcard/$name.xml" | Out-Null
  $local = Join-Path $env:TEMP "$name.xml"
  & $adb -s $dev pull "/sdcard/$name.xml" $local 2>$null | Out-Null
  return [xml](Get-Content $local)
}
function Node-Center($node) {
  if (-not $node) { return $null }
  $m = [regex]::Match($node.bounds, '\[(\d+),(\d+)\]\[(\d+),(\d+)\]')
  if (-not $m.Success) { return $null }
  $cx = [int]( ([int]$m.Groups[1].Value + [int]$m.Groups[3].Value) / 2 )
  $cy = [int]( ([int]$m.Groups[2].Value + [int]$m.Groups[4].Value) / 2 )
  return ,@($cx, $cy)
}

& $adb -s $dev shell am force-stop $pkg | Out-Null
Start-Sleep -Seconds 2
& $adb -s $dev shell am start -n "$pkg/.MainActivity" | Out-Null
Start-Sleep -Seconds 9

$xml = Dump 'l1'
$edits = $xml.SelectNodes('//node') | Where-Object { $_.class -eq 'android.widget.EditText' }
Write-Host "found $($edits.Count) EditText nodes"
if ($edits.Count -lt 2) { throw 'expected two text fields on the sign-in screen' }

$c = Node-Center $edits[0]
Tap $c[0] $c[1]
Start-Sleep -Seconds 2
Type-Text 'ui23.verify@example.com'
Start-Sleep -Seconds 2

$xml = Dump 'l2'
$edits = $xml.SelectNodes('//node') | Where-Object { $_.class -eq 'android.widget.EditText' }
$c = Node-Center $edits[1]
Tap $c[0] $c[1]
Start-Sleep -Seconds 2
Type-Text 'Ui23Verify!2026'
Start-Sleep -Seconds 2

$xml = Dump 'l3'
$edits = $xml.SelectNodes('//node') | Where-Object { $_.class -eq 'android.widget.EditText' }
$login = $xml.SelectNodes('//node') | Where-Object { $_.'content-desc' -eq '登录' } | Select-Object -First 1
Write-Host ("email=['{0}'] password_len={1}" -f $edits[0].text, $edits[1].text.Length)
& $adb -s $dev exec-out screencap -p > "$dir\11-login-filled.png"

$c = Node-Center $login
if (-not $c) { throw 'login button not found' }
Write-Host "tapping login at $($c[0]),$($c[1])"
Tap $c[0] $c[1]
Start-Sleep -Seconds 12

& $adb -s $dev exec-out screencap -p > "$dir\12-after-login.png"
Write-Host "screenshot bytes=$((Get-Item "$dir\12-after-login.png").Length)"
$appPid = (& $adb -s $dev shell pidof $pkg).Trim()
& $adb -s $dev logcat -d --pid=$appPid 2>$null | Select-String -Pattern 'Perf\]|Bootstrap|space|sign|auth' | Select-Object -Last 12 | ForEach-Object { $_.Line }
