#requires -Version 7
# P7 scene-layer hex migration.
# Extracts every Color(0xAARRGGBB) literal from the scene art files, groups them
# into hue families, ranks each family by luminance, and rewrites the literals to
# named constants in lib/shared/scenes/scene_accents.dart.
# Values are preserved byte-for-byte; only the reference changes.
$ErrorActionPreference = 'Stop'
$root = 'F:\Between-Us'
Set-Location $root

$files = @(
  'lib/shared/scenes/ambient_scene_art.dart',
  'lib/shared/scenes/art/maple_galaxy_accents.dart',
  'lib/shared/scenes/art/rose_moon_accents.dart',
  'lib/shared/scenes/scene_static_painters.dart',
  'lib/shared/scenes/scene_animated_painters.dart',
  'lib/shared/scenes/raster_scene_animations.dart'
)

$pat = [regex]'Color\(0x([0-9A-Fa-f]{8})\)'

# ---- 1. collect unique values ----
$values = [System.Collections.Generic.HashSet[string]]::new()
foreach ($f in $files) {
  $txt = [System.IO.File]::ReadAllText((Join-Path $root $f))
  foreach ($m in $pat.Matches($txt)) { [void]$values.Add($m.Groups[1].Value.ToUpper()) }
}

function Get-Family([string]$hex) {
  $r = [Convert]::ToInt32($hex.Substring(2, 2), 16) / 255.0
  $g = [Convert]::ToInt32($hex.Substring(4, 2), 16) / 255.0
  $b = [Convert]::ToInt32($hex.Substring(6, 2), 16) / 255.0
  $max = [Math]::Max($r, [Math]::Max($g, $b)); $min = [Math]::Min($r, [Math]::Min($g, $b))
  $d = $max - $min
  $l = ($max + $min) / 2.0
  $s = if ($d -eq 0) { 0 } else { $d / (1 - [Math]::Abs(2 * $l - 1)) }
  if ($s -lt 0.14) { return 'neutral' }
  if ($d -eq 0) { $h = 0 }
  elseif ($max -eq $r) { $h = 60 * ((($g - $b) / $d) % 6) }
  elseif ($max -eq $g) { $h = 60 * ((($b - $r) / $d) + 2) }
  else { $h = 60 * ((($r - $g) / $d) + 4) }
  if ($h -lt 0) { $h += 360 }
  if ($h -ge 330 -or $h -lt 12) { if ($l -lt 0.30) { return 'wine' } return 'rose' }
  if ($h -lt 30) { if ($s -lt 0.35) { return 'sand' } return 'clay' }
  if ($h -lt 50) { return 'amber' }
  if ($h -lt 70) { return 'gold' }
  if ($h -lt 160) { return 'sage' }
  if ($h -lt 200) { return 'lake' }
  if ($h -lt 250) { return 'sky' }
  if ($h -lt 290) { if ($s -lt 0.20) { return 'lilac' } return 'violet' }
  return 'plum'
}

function Get-Lum([string]$hex) {
  $r = [Convert]::ToInt32($hex.Substring(2, 2), 16) / 255.0
  $g = [Convert]::ToInt32($hex.Substring(4, 2), 16) / 255.0
  $b = [Convert]::ToInt32($hex.Substring(6, 2), 16) / 255.0
  return 0.2126 * $r + 0.7152 * $g + 0.0722 * $b
}

# ---- 2. family + rank ----
$entries = foreach ($v in $values) {
  [pscustomobject]@{ Hex = $v; Family = (Get-Family $v); Lum = (Get-Lum $v) }
}
$map = @{}
$byFamily = $entries | Group-Object Family
foreach ($grp in $byFamily) {
  $i = 0
  foreach ($e in ($grp.Group | Sort-Object Lum)) {
    $i++
    $map[$e.Hex] = ('{0}{1:D2}' -f $e.Family, $i)
  }
}

# ---- 3. emit palette ----
$sb = [System.Text.StringBuilder]::new()
[void]$sb.AppendLine("import 'dart:ui' show Color;")
[void]$sb.AppendLine('')
[void]$sb.AppendLine('/// Scene accent palette for the immersive backgrounds.')
[void]$sb.AppendLine('///')
[void]$sb.AppendLine('/// Every gradient stop, glow and vignette colour used by the scene')
[void]$sb.AppendLine('/// painters lives here instead of as a bare hex literal at the call site.')
[void]$sb.AppendLine('/// Names follow a colour family plus a luminance ladder (01 = darkest),')
[void]$sb.AppendLine('/// so a scene can reach for "one step warmer" without inventing a new')
[void]$sb.AppendLine('/// value. Values are unchanged from the original hand-tuned art.')
[void]$sb.AppendLine('abstract final class SceneAccents {')
foreach ($grp in ($byFamily | Sort-Object Name)) {
  [void]$sb.AppendLine("  // ${grp.Name}")
  $i = 0
  foreach ($e in ($grp.Group | Sort-Object Lum)) {
    $i++
    $name = $map[$e.Hex]
    [void]$sb.AppendLine("  static const $name = Color(0x$($e.Hex));")
  }
  [void]$sb.AppendLine('')
}
[void]$sb.AppendLine('}')
$palettePath = Join-Path $root 'lib/shared/scenes/scene_accents.dart'
[System.IO.File]::WriteAllText($palettePath, $sb.ToString(), [System.Text.UTF8Encoding]::new($false))

# ---- 4. rewrite call sites ----
$counts = @{}
foreach ($f in $files) {
  $p = Join-Path $root $f
  $txt = [System.IO.File]::ReadAllText($p)
  $n = 0
  $new = $pat.Replace($txt, {
    param($m)
    $h = $m.Groups[1].Value.ToUpper()
    return "SceneAccents.$($map[$h])"
  })
  $n = $pat.Matches($txt).Count
  if ($n -gt 0) {
    [System.IO.File]::WriteAllText($p, $new, [System.Text.UTF8Encoding]::new($false))
  }
  $counts[$f] = $n
}

Write-Output "palette constants: $($map.Count)"
foreach ($k in $counts.Keys) { Write-Output ("{0}: {1} replaced" -f $k, $counts[$k]) }
