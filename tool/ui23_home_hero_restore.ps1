# UI 2.3 correction — restore the original _HomeHero widget verbatim.
# The typographic-cover redesign invented a serif name block and dropped the
# original empty-cover composition (monogram + icon + title + hint), which also
# duplicated the "waiting for partner" copy shown in the pill below.
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path -Parent $PSScriptRoot)

$work = 'lib/features/home/home_screen.dart'
$headPath = 'tool/_head_home_screen.txt'

$head = (& git show HEAD:lib/features/home/home_screen.dart) -join "`n"
$cur = [System.IO.File]::ReadAllText($work)
$nl = if ($cur.Contains("`r`n")) { "`r`n" } else { "`n" }

function Get-ClassBlock([string]$text, [string]$className) {
  $pattern = "(?s)class $className extends StatelessWidget \{.*?\r?\n\}\r?\n"
  $m = [regex]::Match($text, $pattern)
  if (-not $m.Success) { throw "class $className not found" }
  return $m.Value
}

$headHero = (Get-ClassBlock $head '_HomeHero' -split "`r?`n") -join $nl
$curHero = Get-ClassBlock $cur '_HomeHero'

if (-not $cur.Contains($curHero)) { throw 'current _HomeHero block not locatable verbatim' }
$cur = $cur.Replace($curHero, $headHero + $nl)
[System.IO.File]::WriteAllText($work, $cur)
Write-Host "restored _HomeHero from HEAD ($($headHero.Length) chars)"
