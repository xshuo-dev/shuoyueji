# Restore the translucent glass surface recipe that UI 2.2 shipped: cards sit on
# the scene plate as tinted glass, not as opaque paper that hides it.
$ErrorActionPreference = 'Stop'
Set-Location F:\Between-Us
$p = 'lib\shared\widgets\page_visual_language.dart'
$raw = [System.IO.File]::ReadAllText($p)
$crlf = $raw.Contains("`r`n")
$nl = if ($crlf) { "`r`n" } else { "`n" }
$lines = [System.Collections.Generic.List[string]]($raw -split "`r?`n")

$startIdx = -1
for ($i = 0; $i -lt $lines.Count; $i++) {
  if ($lines[$i] -match 'Opaque paper, not glass') { $startIdx = $i - 1; break }
}
if ($startIdx -lt 0) { throw 'anchor: glass comment not found' }
# back up to the "final effectiveRadius" line
while ($startIdx -gt 0 -and $lines[$startIdx] -notmatch 'final effectiveRadius') { $startIdx-- }

$endIdx = -1
for ($i = $startIdx; $i -lt $lines.Count; $i++) {
  if ($lines[$i] -match 'boxShadow: isDark \? null : tokens\.shadowCard,') { $endIdx = $i; break }
}
if ($endIdx -lt 0) { throw 'anchor: boxShadow line not found' }

$new = @'
    final effectiveRadius = radius ?? tokens.radiusXl;
    final effectivePadding = padding ?? EdgeInsets.all(tokens.cardPadding);

    // Glass, not paper. The authored scene plate is the page's material, so a
    // card has to tint it rather than cover it: a 0.66–0.72 fill keeps the
    // background readable through the surface, while the hairline edge and the
    // single soft shadow keep the card edge unambiguous on busy areas.
    final baseFill = switch ((variant, isDark)) {
      (PageSurfaceVariant.primary, false) => tokens.surface.withValues(
        alpha: 0.72,
      ),
      (PageSurfaceVariant.secondary, false) => tokens.surfaceMuted.withValues(
        alpha: 0.66,
      ),
      (PageSurfaceVariant.tertiary, false) => tokens.surfaceSunken.withValues(
        alpha: 0.56,
      ),
      (PageSurfaceVariant.primary, true) => tokens.nightSurface.withValues(
        alpha: 0.68,
      ),
      (PageSurfaceVariant.secondary, true) => tokens.nightElevated.withValues(
        alpha: 0.60,
      ),
      (PageSurfaceVariant.tertiary, true) => ShuoAccents
          .surfaceTertiaryDark
          .withValues(alpha: 0.52),
    };
    final fill = fillOpacity == null
        ? baseFill
        : baseFill.withValues(alpha: fillOpacity!.clamp(0.0, 1.0));

    final border = switch ((variant, isDark)) {
      (PageSurfaceVariant.primary, false) => tokens.hairline,
      (PageSurfaceVariant.secondary, false) => tokens.hairline.withValues(
        alpha: 0.8,
      ),
      (PageSurfaceVariant.tertiary, false) => tokens.hairlineStrong.withValues(
        alpha: 0.7,
      ),
      (PageSurfaceVariant.primary, true) => Colors.white.withValues(alpha: 0.08),
      (PageSurfaceVariant.secondary, true) => Colors.white.withValues(
        alpha: 0.07,
      ),
      (PageSurfaceVariant.tertiary, true) => Colors.white.withValues(alpha: 0.06),
    };

    return Container(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(effectiveRadius),
        border: Border.all(color: border, width: 0.8),
        boxShadow: isDark ? null : tokens.shadowCard,
'@ -split "`n" | ForEach-Object { $_.TrimEnd("`r") }

$lines.RemoveRange($startIdx, $endIdx - $startIdx + 1)
$lines.InsertRange($startIdx, [string[]]$new)

[System.IO.File]::WriteAllText($p, ($lines -join $nl))
Write-Output "patched $p (glass restored, radiusXl default)"

# PageInsetPanel also became opaque in ui23; inset panels sit inside glass cards,
# so they keep a light tint of their own instead of a second opaque block.
$raw2 = [System.IO.File]::ReadAllText($p)
$old2 = "        color: isDark ? tokens.nightSurface : tokens.surfaceMuted," + $nl + "        borderRadius: BorderRadius.circular(tokens.radiusMd),"
$new2 = "        color: isDark" + $nl + "            ? tokens.nightElevated.withValues(alpha: 0.55)" + $nl + "            : tokens.surfaceMuted.withValues(alpha: 0.55)," + $nl + "        borderRadius: BorderRadius.circular(tokens.radiusMd),"
if ($raw2.Contains($old2)) {
  [System.IO.File]::WriteAllText($p, $raw2.Replace($old2, $new2))
  Write-Output 'patched PageInsetPanel (translucent)'
} else {
  Write-Output 'PageInsetPanel anchor not matched - left unchanged'
}
