# UI 2.3 correction — bring back the monogram watermark the restored hero uses.
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path -Parent $PSScriptRoot)

$work = 'lib/features/home/home_screen.dart'
$head = (& git show HEAD:lib/features/home/home_screen.dart) -join "`n"
$cur = [System.IO.File]::ReadAllText($work)
$nl = if ($cur.Contains("`r`n")) { "`r`n" } else { "`n" }

$pattern = "(?s)class _MonogramWatermark extends StatelessWidget \{.*?\r?\n\}\r?\n"
$m = [regex]::Match($head, $pattern)
if (-not $m.Success) { throw '_MonogramWatermark not found in HEAD' }
$block = ($m.Value -split "`r?`n") -join $nl

if ($cur.Contains('class _MonogramWatermark')) { Write-Host 'already present'; exit 0 }

$anchor = 'class _HomeHero extends StatelessWidget {'
if (-not $cur.Contains($anchor)) { throw '_HomeHero anchor missing' }
$cur = $cur.Replace($anchor, $block + $nl + $anchor)
[System.IO.File]::WriteAllText($work, $cur)
Write-Host "restored _MonogramWatermark ($($block.Length) chars)"
