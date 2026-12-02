$ErrorActionPreference = 'Stop'
Set-Location (Split-Path -Parent $PSScriptRoot)
$path = 'lib/features/timeline/timeline_screen.dart'
$text = [System.IO.File]::ReadAllText($path)
$nl = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }
$text = $text.Replace(
  '    final shell = context.isDarkTheme',
  "    final isDark = Theme.of(context).brightness == Brightness.dark;${nl}    final shell = isDark")
$text = $text.Replace('    final border = context.isDarkTheme', '    final border = isDark')
[System.IO.File]::WriteAllText($path, $text)
Write-Host 'isDark fixed'
