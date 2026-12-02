$ErrorActionPreference = 'Stop'
Set-Location F:\Between-Us

$map = @(
  @{ file='lib/features/home/home_screen.dart'; pairs=@(
      @('const Color(0xFF2A2225)','ShuoAccents.heroShadeTop'),
      @('const Color(0xFF251D20)','ShuoAccents.heroShadeMid'),
      @('const Color(0xFF211B1D)','ShuoAccents.heroShadeBottom')
    ); import="import '../../shared/design/shuo_accents.dart';" },
  @{ file='lib/features/notifications/notifications_screen.dart'; pairs=@(
      @('const Color(0xFF211B21)','ShuoAccents.notificationNightEnd'),
      @('const Color(0xFFF6EAE8)','ShuoAccents.notificationCreamEnd')
    ); import="import '../../shared/design/shuo_accents.dart';" },
  @{ file='lib/shared/widgets/ambient_effect.dart'; pairs=@(
      @('Color(0xFFE8B3BF)','ShuoAccents.petalRose'),
      @('Color(0xFFF2C9D2)','ShuoAccents.petalMist'),
      @('Color(0xFFF7E3DF)','ShuoAccents.petalCream'),
      @('Color(0xFFB98190)','ShuoAccents.roseDust'),
      @('Color(0xFFD8BA93)','ShuoAccents.champagneWarm'),
      @('const Color(0xFF7A3543)','ShuoAccents.roseDeepInk'),
      @('const Color(0xFF6E3442)','ShuoAccents.roseDeepShade')
    ); import="import '../design/shuo_accents.dart';" },
  @{ file='lib/shared/widgets/journal_empty_illustration.dart'; pairs=@(
      @('Color(0xFF5E424B)','ShuoAccents.envelopeFillDark')
    ); import="import '../design/shuo_accents.dart';" },
  @{ file='lib/shared/widgets/page_visual_language.dart'; pairs=@(
      @('const Color(0xFF231D1F)','ShuoAccents.surfaceTertiaryDark')
    ); import="import '../design/shuo_accents.dart';" },
  @{ file='lib/shared/widgets/paper_atmosphere.dart'; pairs=@(
      @('Color(0xFF8A6A5C)','ShuoAccents.paperWarmBrown'),
      @('Color(0xFFB07C7C)','ShuoAccents.paperRose'),
      @('Color(0xFFC6A177)','ShuoAccents.paperGold')
    ); import="import '../design/shuo_accents.dart';" },
  @{ file='lib/shared/widgets/petal_drift.dart'; pairs=@(
      @('Color(0xFFE8B3BF)','ShuoAccents.petalRose')
    ); import="import '../design/shuo_accents.dart';" }
)

foreach ($entry in $map) {
  $path = $entry.file
  $text = [System.IO.File]::ReadAllText($path)
  $changed = 0
  foreach ($p in $entry.pairs) {
    $old = $p[0]; $new = $p[1]
    if ($text.Contains($old)) {
      $n = ([regex]::Matches($text, [regex]::Escape($old))).Count
      $text = $text.Replace($old, $new)
      $changed += $n
    }
  }
  $eol = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }
  if (-not $text.Contains($entry.import)) {
    # insert after the final import line
    $lines = $text -split [regex]::Escape($eol)
    $lastImport = -1
    for ($i = 0; $i -lt $lines.Count; $i++) {
      if ($lines[$i].TrimStart().StartsWith("import ")) { $lastImport = $i }
    }
    if ($lastImport -ge 0) {
      $before = $lines[0..$lastImport]
      $after = if ($lastImport + 1 -lt $lines.Count) { $lines[($lastImport+1)..($lines.Count-1)] } else { @() }
      $lines = @($before) + @($entry.import) + @($after)
      $text = ($lines -join $eol)
    }
  }
  [System.IO.File]::WriteAllText($path, $text)
  Write-Output ("{0}: {1} literals replaced" -f $path, $changed)
}
