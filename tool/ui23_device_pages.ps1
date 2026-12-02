$ErrorActionPreference = 'Stop'
$adb = 'C:\Users\24866\AppData\Local\Android\Sdk\platform-tools\adb.exe'
$dev = 'emulator-5556'
$dir = 'F:\Between-Us\docs\ui-2.3\device\release'
$pkg = 'com.peakvision.between_us'

function Shot([string]$name) {
  & $adb -s $dev exec-out screencap -p > (Join-Path $dir "$name.png")
  Write-Host ("  shot {0} = {1} bytes" -f $name, (Get-Item (Join-Path $dir "$name.png")).Length)
}
function Dump([string]$name) {
  & $adb -s $dev shell uiautomator dump "/sdcard/$name.xml" | Out-Null
  $local = Join-Path $env:TEMP "$name.xml"
  & $adb -s $dev pull "/sdcard/$name.xml" $local 2>$null | Out-Null
  $xml = [xml](Get-Content $local)
  Copy-Item $local (Join-Path $dir "ui-$name.xml") -Force
  return $xml
}
function Center($node) {
  $m = [regex]::Match($node.bounds, '\[(\d+),(\d+)\]\[(\d+),(\d+)\]')
  if (-not $m.Success) { return $null }
  $cx = [int](([int]$m.Groups[1].Value + [int]$m.Groups[3].Value) / 2)
  $cy = [int](([int]$m.Groups[2].Value + [int]$m.Groups[4].Value) / 2)
  return ,@($cx, $cy)
}
function TapLabel([string]$label) {
  $xml = Dump 'nav'
  $node = $xml.SelectNodes('//node') | Where-Object { $_.'content-desc' -like ($label + '*') -and $_.class -eq 'android.widget.Button' } | Select-Object -First 1
  if (-not $node) { throw "label not found: $label" }
  $c = Center $node
  & $adb -s $dev shell input tap $c[0] $c[1] | Out-Null
  Start-Sleep -Seconds 4
}

$tab = 0
foreach ($page in @(@('首页','home'), @('日历','calendar'), @('计划笔记','plans'), @('我们','us'))) {
  $tab++
  Write-Host "== $($page[1]) =="
  TapLabel $page[0]
  Start-Sleep -Seconds 2
  Shot ("13-{0:D2}-{1}-top" -f $tab, $page[1])

  # scroll through the page and grab a second frame
  for ($i = 0; $i -lt 3; $i++) {
    & $adb -s $dev shell input swipe 540 1700 540 700 260 | Out-Null
    Start-Sleep -Milliseconds 700
  }
  Start-Sleep -Seconds 2
  Shot ("14-{0:D2}-{1}-scrolled" -f $tab, $page[1])

  # back to the top for the next tab
  for ($i = 0; $i -lt 4; $i++) {
    & $adb -s $dev shell input swipe 540 700 540 1800 200 | Out-Null
    Start-Sleep -Milliseconds 400
  }
}

Write-Host 'done'
