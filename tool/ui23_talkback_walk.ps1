$ErrorActionPreference = 'Stop'
$adb = 'C:\Users\24866\AppData\Local\Android\Sdk\platform-tools\adb.exe'
$dev = 'emulator-5556'
$pkg = 'com.peakvision.between_us'
$dir = 'F:\Between-Us\docs\ui-2.3\device\release\talkback'
New-Item -ItemType Directory -Force -Path $dir | Out-Null

function Tap([int]$x, [int]$y) { & $adb -s $dev shell input tap $x $y | Out-Null }
function DoubleTap([int]$x, [int]$y) {
  Tap $x $y
  Start-Sleep -Milliseconds 120
  Tap $x $y
}
function Dump([string]$name) {
  & $adb -s $dev shell uiautomator dump "/sdcard/$name.xml" | Out-Null
  $local = Join-Path $dir "$name.xml"
  & $adb -s $dev pull "/sdcard/$name.xml" $local 2>$null | Out-Null
  return $local
}
function Shot([string]$name) {
  & $adb -s $dev exec-out screencap -p > (Join-Path $dir "$name.png")
}

# Enable TalkBack and make sure it is the only accessibility service running.
& $adb -s $dev shell settings put secure accessibility_enabled 1 | Out-Null
& $adb -s $dev shell settings put secure enabled_accessibility_services com.google.android.marvin.talkback/com.google.android.marvin.talkback.TalkBackService | Out-Null
& $adb -s $dev shell input keyevent KEYCODE_WAKEUP | Out-Null
& $adb -s $dev shell wm dismiss-keyguard | Out-Null
Start-Sleep -Seconds 4

$tabs = @(
  @{ name = '01-home'; x = 135; y = 2255 },
  @{ name = '02-calendar'; x = 400; y = 2255 },
  @{ name = '03-plans'; x = 675; y = 2255 },
  @{ name = '04-us'; x = 945; y = 2255 }
)

& $adb -s $dev shell am force-stop $pkg | Out-Null
Start-Sleep -Seconds 2
& $adb -s $dev shell am start -n "$pkg/.MainActivity" | Out-Null
Start-Sleep -Seconds 9

foreach ($tab in $tabs) {
  DoubleTap $tab.x $tab.y
  Start-Sleep -Seconds 3
  $xml = Dump "tb-$($tab.name)"
  Shot "tb-$($tab.name)"
  Write-Host "captured $($tab.name)"
}

# Report the accessibility tree shape per page: node count, labelled count and
# any content-desc that appears more than once (a duplicate announcement risk).
Get-ChildItem $dir -Filter 'tb-*.xml' | ForEach-Object {
  [xml]$doc = Get-Content $_.FullName
  $nodes = $doc.SelectNodes('//node')
  $labelled = $nodes | Where-Object { $_.'content-desc' -or $_.text }
  $descs = $labelled | ForEach-Object {
    if ($_.'content-desc') { $_.'content-desc' } elseif ($_.text) { $_.text }
  }
  $dup = $descs | Group-Object | Where-Object { $_.Count -gt 1 -and $_.Name.Trim() -ne '' }
  Write-Host ("== {0}: nodes={1} labelled={2} duplicates={3}" -f $_.Name, $nodes.Count, $labelled.Count, ($dup | Measure-Object).Count)
  foreach ($d in $dup) {
    $label = $d.Name -replace "`r|`n", ' / '
    Write-Host ("   dup x{0}: {1}" -f $d.Count, $label)
  }
}
