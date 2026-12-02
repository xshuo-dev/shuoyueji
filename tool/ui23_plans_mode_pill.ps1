$ErrorActionPreference = 'Stop'
Set-Location (Split-Path -Parent $PSScriptRoot)
$path = 'lib/features/timeline/timeline_screen.dart'
$text = [System.IO.File]::ReadAllText($path)
$nl = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }

function L([string]$s) { ($s -split "`r?`n") -join $nl }

# 1. Header extent 58 -> 66 (4dp shell padding above/below + 48dp pill + 10dp gap).
$old = L(@'
  @override
  double get maxExtent => 58;

  @override
  double get minExtent => 58;
'@)
$new = L(@'
  @override
  double get maxExtent => 66;

  @override
  double get minExtent => 66;
'@)
if (-not $text.Contains($old)) { throw 'extent anchor missing' }
$text = $text.Replace($old, $new)

# 2. Replace the underline tab pair with the original full-width pill pair.
$oldTabs = L(@'
/// Two serif section labels with a short rose underline. The old full-width
/// pill read as a form control and consumed 72dp of every scroll position.
class _ModeTabs extends StatelessWidget {
  const _ModeTabs({
    required this.activeMode,
    required this.planCount,
    required this.noteCount,
    required this.onChanged,
    required this.strings,
  });

  final PlansNotesMode activeMode;
  final int planCount;
  final int noteCount;
  final ValueChanged<PlansNotesMode> onChanged;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _tab(
          context,
          mode: PlansNotesMode.plan,
          label: strings.plansSectionTitle,
          count: planCount,
          tabKey: const ValueKey('plans-notes-mode-plan'),
        ),
        const SizedBox(width: 22),
        _tab(
          context,
          mode: PlansNotesMode.note,
          label: strings.notesSectionTitle,
          count: noteCount,
          tabKey: const ValueKey('plans-notes-mode-note'),
        ),
      ],
    );
  }
'@)
$newTabs = L(@'
/// The original cream pill pair: two equal halves inside one glass shell, the
/// active half filled with rose. It is the page's only mode control, so it keeps
/// the full width and the 48dp touch target instead of shrinking to bare labels.
class _ModeTabs extends StatelessWidget {
  const _ModeTabs({
    required this.activeMode,
    required this.planCount,
    required this.noteCount,
    required this.onChanged,
    required this.strings,
  });

  final PlansNotesMode activeMode;
  final int planCount;
  final int noteCount;
  final ValueChanged<PlansNotesMode> onChanged;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final t = ShuoTokens.of(context);
    final shell = context.isDarkTheme
        ? t.nightElevated.withValues(alpha: 0.45)
        : t.surface.withValues(alpha: 0.62);
    final border = context.isDarkTheme
        ? t.nightHairline
        : t.hairline.withValues(alpha: 0.9);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: shell,
        borderRadius: BorderRadius.circular(t.radiusPill),
        border: Border.all(color: border, width: 0.8),
      ),
      child: Row(
        children: [
          Expanded(
            child: _tab(
              context,
              mode: PlansNotesMode.plan,
              label: strings.plansSectionTitle,
              count: planCount,
              tabKey: const ValueKey('plans-notes-mode-plan'),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _tab(
              context,
              mode: PlansNotesMode.note,
              label: strings.notesSectionTitle,
              count: noteCount,
              tabKey: const ValueKey('plans-notes-mode-note'),
            ),
          ),
        ],
      ),
    );
  }
'@)
if (-not $text.Contains($oldTabs)) { throw 'mode tabs header anchor missing' }
$text = $text.Replace($oldTabs, $newTabs)

# 3. Rewrite the pill body (was an underline + left aligned label).
$oldTab = L(@'
    final active = mode == activeMode;
    return Semantics(
      selected: active,
      button: true,
      child: ShuoPressable(
        key: tabKey,
        onTap: active ? null : () => onChanged(mode),
        enabled: !active,
        minHeight: t.tapTarget,
        borderRadius: BorderRadius.circular(t.radiusSm),
        semanticLabel: '$label $count',
        child: AnimatedContainer(
          duration: t.durationBase,
          curve: t.curveStandard,
          padding: const EdgeInsets.only(top: 10, bottom: 8),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: active ? t.roseDeep : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
'@)
$newTab = L(@'
    final active = mode == activeMode;
    return Semantics(
      selected: active,
      button: true,
      child: ShuoPressable(
        key: tabKey,
        onTap: active ? null : () => onChanged(mode),
        enabled: !active,
        minHeight: t.tapTarget,
        borderRadius: BorderRadius.circular(t.radiusPill),
        semanticLabel: '$label $count',
        child: AnimatedContainer(
          duration: t.durationBase,
          curve: t.curveStandard,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? t.rose : Colors.transparent,
            borderRadius: BorderRadius.circular(t.radiusPill),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
'@)
if (-not $text.Contains($oldTab)) { throw 'tab body anchor missing' }
$text = $text.Replace($oldTab, $newTab)

# 4. Active pill uses white text on rose.
$oldStyle = L(@'
              Text(
                label,
                style: t.typography.section.copyWith(
                  fontSize: 16,
                  color: active ? t.ink : t.inkMute,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
'@)
$newStyle = L(@'
              Text(
                label,
                style: t.typography.section.copyWith(
                  fontSize: 16,
                  color: active ? Colors.white : t.inkSoft,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
'@)
if (-not $text.Contains($oldStyle)) { throw 'label style anchor missing' }
$text = $text.Replace($oldStyle, $newStyle)

$oldCount = L(@'
              Text(
                '$count',
                style: t.typography.caption.copyWith(
                  color: active ? t.roseDeep : t.inkMute,
                  fontWeight: FontWeight.w600,
                ),
              ),
'@)
$newCount = L(@'
              Text(
                '$count',
                style: t.typography.caption.copyWith(
                  color: active
                      ? Colors.white.withValues(alpha: 0.82)
                      : t.inkMute,
                  fontWeight: FontWeight.w600,
                ),
              ),
'@)
if (-not $text.Contains($oldCount)) { throw 'count style anchor missing' }
$text = $text.Replace($oldCount, $newCount)

[System.IO.File]::WriteAllText($path, $text)
Write-Host 'plans mode pill restored'
