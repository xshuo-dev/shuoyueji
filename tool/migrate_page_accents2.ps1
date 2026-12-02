$ErrorActionPreference = 'Stop'
Set-Location F:\Between-Us

function Invoke-Replace {
  param([string]$Path, [string[]]$Old, [string[]]$New, [string]$Import)

  $text = [System.IO.File]::ReadAllText($Path)
  $total = 0
  for ($i = 0; $i -lt $Old.Count; $i++) {
    $o = $Old[$i]
    if ($text.Contains($o)) {
      $n = [regex]::Matches($text, [regex]::Escape($o)).Count
      $text = $text.Replace($o, $New[$i])
      $total += $n
    }
  }

  if ($Import -and -not $text.Contains($Import)) {
    $eol = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }
    $lines = $text -split [regex]::Escape($eol)
    $lastImport = -1
    for ($i = 0; $i -lt $lines.Count; $i++) {
      if ($lines[$i].TrimStart().StartsWith("import ")) { $lastImport = $i }
    }
    if ($lastImport -ge 0) {
      $before = @($lines[0..$lastImport])
      $after = if ($lastImport + 1 -lt $lines.Count) { @($lines[($lastImport+1)..($lines.Count-1)]) } else { @() }
      $lines = $before + @($Import) + $after
      $text = ($lines -join $eol)
    }
  }

  [System.IO.File]::WriteAllText($Path, $text)
  Write-Output ("{0}: {1} replaced" -f $Path, $total)
}

Invoke-Replace -Path 'lib/shared/widgets/page_visual_language.dart' `
  -Old @('const Color(0xFF231D1F)') -New @('ShuoAccents.surfaceTertiaryDark') `
  -Import "import '../design/shuo_accents.dart';"

Invoke-Replace -Path 'lib/shared/widgets/journal_empty_illustration.dart' `
  -Old @('Color(0xFF5E424B)') -New @('ShuoAccents.envelopeFillDark') `
  -Import "import '../design/shuo_accents.dart';"

Invoke-Replace -Path 'lib/shared/widgets/petal_drift.dart' `
  -Old @('Color(0xFFE8B3BF)') -New @('ShuoAccents.petalRose') `
  -Import "import '../design/shuo_accents.dart';"

Invoke-Replace -Path 'lib/features/notifications/notifications_screen.dart' `
  -Old @('Color(0xFF211B21)', 'Color(0xFFF6EAE8)') `
  -New @('ShuoAccents.notificationNightEnd', 'ShuoAccents.notificationCreamEnd') `
  -Import "import '../../shared/design/shuo_accents.dart';"
