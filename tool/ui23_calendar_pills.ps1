# UI 2.3 correction — restore the original filter pill row (branded, not stock
# FilterChip) and make the calendar masthead legible on the light moon-lake plate.
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path -Parent $PSScriptRoot)

$path = 'lib/features/anniversaries/anniversaries_screen.dart'
$text = [System.IO.File]::ReadAllText($path)
$nl = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }
$L = { param([string]$s) ($s -split "`r?`n") -join $nl }

# 1) Masthead was forced dark-on-background; the original left it to the theme,
#    which on the pale plate means ink on a light surface.
$before = $text
$text = $text.Replace(
  'subtitle: strings.calendarPageSubtitle,' + $nl + '    onDarkBackground: true,',
  'subtitle: strings.calendarPageSubtitle,' + $nl + '    onDarkBackground: isDark,')
if ($text -eq $before) { throw 'masthead anchor not found' }

# 2) Replace the underline-tab filter row with a branded stadium pill row.
$pattern = '(?s)class _CalendarFilterBar extends StatelessWidget \{.*?(?=// ─── Selected Entry Card)'
if (-not [regex]::IsMatch($text, $pattern)) { throw 'filter bar block not found' }

$block = @'
class _CalendarFilterBar extends StatelessWidget {
  const _CalendarFilterBar({
    required this.activeFilter,
    required this.onSelected,
  });

  final CalendarFilter activeFilter;
  final ValueChanged<CalendarFilter> onSelected;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final tokens = ShuoTokens.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final chips = <Widget>[
      for (final filter in const [
        CalendarFilter.all,
        CalendarFilter.anniversary,
        CalendarFilter.datePlan,
        CalendarFilter.reminder,
        CalendarFilter.cycle,
      ])
        _CalendarFilterPill(
          label: strings.calendarFilterLabel(filter),
          active: filter == activeFilter,
          dotColor: _dotColor(tokens, isDark, filter),
          onTap: () => onSelected(filter),
        ),
    ];

    // At large text sizes a single scrolling row would cut the last pill in
    // half at rest; wrap instead so every filter stays fully legible.
    final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.15;
    if (largeText) {
      return Wrap(spacing: 6, runSpacing: 6, children: chips);
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      // Trailing room so the last pill can come fully into view instead of
      // ending flush against the screen edge.
      padding: const EdgeInsets.only(right: 20),
      child: Row(
        children: [
          for (final (index, chip) in chips.indexed) ...[
            if (index > 0) const SizedBox(width: 6),
            chip,
          ],
        ],
      ),
    );
  }

  /// Dot keeps the filter's own colour identity even while the pill is filled,
  /// matching the legend below the row.
  static Color _dotColor(
    ShuoTokens tokens,
    bool isDark,
    CalendarFilter filter,
  ) => switch (filter) {
    CalendarFilter.all => tokens.goldSoft,
    CalendarFilter.anniversary => tokens.rose,
    CalendarFilter.datePlan => tokens.gold,
    CalendarFilter.reminder => tokens.success,
    CalendarFilter.cycle => isDark ? tokens.lavenderSoft : tokens.wine,
  };
}

/// Stadium pill: the cream chip is part of the page's visual language (it pairs
/// with the legend dots), so it stays — but it is rebuilt on tokens with a real
/// tap target instead of the stock [FilterChip].
class _CalendarFilterPill extends StatelessWidget {
  const _CalendarFilterPill({
    required this.label,
    required this.active,
    required this.dotColor,
    required this.onTap,
  });

  final String label;
  final bool active;
  final Color dotColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = ShuoTokens.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final foreground = active ? Colors.white : t.ink;
    final fill = active
        ? t.rose
        : (isDark
              ? t.nightElevated.withValues(alpha: 0.45)
              : t.surface.withValues(alpha: 0.66));
    final border = active
        ? t.rose
        : (isDark ? t.nightHairline : t.hairline);

    return Semantics(
      selected: active,
      button: true,
      child: ShuoPressable(
        onTap: onTap,
        minHeight: t.tapTarget,
        semanticLabel: label,
        borderRadius: BorderRadius.circular(t.radiusPill),
        child: AnimatedContainer(
          duration: t.durationBase,
          curve: t.curveStandard,
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(t.radiusPill),
            border: Border.all(color: border, width: t.borderDefault),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 5,
                height: 5,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: active
                      ? Colors.white.withValues(alpha: 0.85)
                      : dotColor,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.2,
                  letterSpacing: 0.2,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                  color: foreground,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

'@

$replacement = & $L $block

$text = [regex]::Replace($text, $pattern, { param($m) $replacement }, 'None')

[System.IO.File]::WriteAllText($path, $text)
Write-Host "patched $path (nl=$($nl -eq "`r`n" ? 'CRLF' : 'LF'))"
