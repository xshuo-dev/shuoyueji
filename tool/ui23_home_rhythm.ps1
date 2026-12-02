# Home page: restore the original composition rhythm on top of the glass scene.
# 1) quick actions back to a 2x2 grid, 2) the empty next-date row becomes a real
# glass card instead of a flat stock ListTile, 3) the header returns to the
# date + space eyebrow / brand / slogan stack from UI 2.2.
$ErrorActionPreference = 'Stop'
Set-Location F:\Between-Us
$p = 'lib\features\home\home_screen.dart'
$raw = [System.IO.File]::ReadAllText($p)
$crlf = $raw.Contains("`r`n")
$nl = if ($crlf) { "`r`n" } else { "`n" }
function L([string]$text) {
  $parts = $text -split "`r?`n"
  return ($parts -join $nl)
}

# ---------------- 1. quick actions -> 2x2 ----------------
$startMarker = '  @override' + $nl + '  Widget build(BuildContext context) {' + $nl + '    return Row('
$qaStart = $raw.IndexOf('class _QuickActions extends StatelessWidget {')
if ($qaStart -lt 0) { throw 'anchor: _QuickActions not found' }
$qaEnd = $raw.IndexOf('class _DreamyQuickTile extends StatelessWidget {')
if ($qaEnd -lt 0) { throw 'anchor: _DreamyQuickTile not found' }
$qaBlock = $raw.Substring($qaStart, $qaEnd - $qaStart)

$newQa = (L @'
class _QuickActions extends StatelessWidget {
  const _QuickActions({
    required this.strings,
    required this.onWriteNote,
    required this.onCreatePlan,
    required this.onOpenPlansNotes,
    required this.onOpenCalendar,
  });

  final AppStrings strings;
  final VoidCallback onWriteNote;
  final VoidCallback onCreatePlan;
  final VoidCallback onOpenPlansNotes;
  final VoidCallback onOpenCalendar;

  @override
  Widget build(BuildContext context) {
    // Two columns, not four. A four-across row at 412dp shrinks every tile to
    // an icon-sized square, and the labels stop reading as actions; the 2x2
    // grid keeps the icon-plus-label pairing legible over the busy plate.
    Widget pair(Widget left, Widget right) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: left),
          const SizedBox(width: 10),
          Expanded(child: right),
        ],
      );
    }

    return Column(
      children: [
        pair(
          _DreamyQuickTile(
            key: const ValueKey('home-quick-note'),
            icon: Icons.edit_note_rounded,
            label: strings.writeNoteLabel,
            onTap: onWriteNote,
          ),
          _DreamyQuickTile(
            key: const ValueKey('home-quick-plan'),
            icon: Icons.add_circle_outline_rounded,
            label: strings.createPlanLabel,
            onTap: onCreatePlan,
          ),
        ),
        const SizedBox(height: 10),
        pair(
          _DreamyQuickTile(
            key: const ValueKey('home-quick-calendar'),
            icon: Icons.calendar_month_outlined,
            label: strings.goCalendarLabel,
            onTap: onOpenCalendar,
          ),
          _DreamyQuickTile(
            key: const ValueKey('home-quick-plans'),
            icon: Icons.auto_stories_outlined,
            label: strings.plansNotesTab,
            onTap: onOpenPlansNotes,
          ),
        ),
      ],
    );
  }
}

'@
) + $nl

$raw = $raw.Substring(0, $qaStart) + $newQa + $raw.Substring($qaEnd)

# ---------------- 2. empty next-date row -> glass card ----------------
$oldEmpty = L @'
                  else
                    ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
                      ),
                      tileColor: isDark
                          ? AppTheme.nightSurface
                          : AppTheme.paper,
                      leading: const Icon(
                        Icons.calendar_today_outlined,
                        color: AppTheme.roseDeep,
                      ),
                      title: Text(strings.nextDateEmpty),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: widget.onOpenCalendar,
                    ),
'@
if (-not $raw.Contains($oldEmpty)) { throw 'anchor: empty next-date ListTile not found' }

$newEmpty = L @'
                  else
                    ShuoPressable(
                      onTap: widget.onOpenCalendar,
                      borderRadius: BorderRadius.circular(AppTheme.radiusXl),
                      semanticLabel: strings.homeNextDateLabel,
                      child: PageSurfaceCard(
                        variant: PageSurfaceVariant.secondary,
                        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                        child: Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isDark
                                    ? AppTheme.darkBlush
                                    : AppTheme.blushMist,
                                border: Border.all(
                                  color: isDark
                                      ? Colors.white.withValues(alpha: 0.08)
                                      : Colors.white,
                                  width: 0.8,
                                ),
                              ),
                              child: Icon(
                                Icons.calendar_today_outlined,
                                size: 18,
                                color: isDark
                                    ? AppTheme.goldSoft
                                    : AppTheme.roseDeep,
                              ),
                            ),
                            const SizedBox(width: 13),
                            Expanded(
                              child: Text(
                                strings.nextDateEmpty,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.displaySerif.copyWith(
                                  fontSize: 17,
                                  height: 1.2,
                                  color: ink,
                                ),
                              ),
                            ),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 20,
                              color: muted,
                            ),
                          ],
                        ),
                      ),
                    ),
'@
$raw = $raw.Replace($oldEmpty, $newEmpty)

# ---------------- 3. header eyebrow / brand / slogan ----------------
$oldHeader = L @'
                const SizedBox(height: 8),
                Text(
                  dateLabel,
                  style: AppTheme.labelOverline.copyWith(
                    fontSize: 9,
                    letterSpacing: 1.2,
                    color: isDark ? AppTheme.goldSoft : AppTheme.roseDeep,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  strings.homeGreeting,
                  style: AppTheme.displaySerif.copyWith(
                    fontSize: 21.5,
                    height: 1.1,
                    letterSpacing: 0.2,
                    color: ink,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  strings.homeGreetingLine,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 11.5,
                    height: 1.45,
                    letterSpacing: 0.1,
                    color: muted,
                  ),
                ),
'@
if (-not $raw.Contains($oldHeader)) { throw 'anchor: header greeting block not found' }

$newHeader = L @'
                const SizedBox(height: 4),
                Text(
                  strings.brandSlogan,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 11.5,
                    height: 1.45,
                    letterSpacing: 0.1,
                    color: muted,
                  ),
                ),
'@
$raw = $raw.Replace($oldHeader, $newHeader)

$oldBrand = L @'
                        children: [
                          Text(
                            strings.brandName,
'@
if (-not $raw.Contains($oldBrand)) { throw 'anchor: brand name text not found' }

$newBrand = L @'
                        children: [
                          Text(
                            '$dateLabel · ${strings.spaceSection}',
                            style: AppTheme.labelOverline.copyWith(
                              fontSize: 9,
                              letterSpacing: 1.2,
                              color: isDark
                                  ? AppTheme.goldSoft
                                  : AppTheme.roseDeep,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            strings.brandName,
'@
$raw = $raw.Replace($oldBrand, $newBrand)

[System.IO.File]::WriteAllText($p, $raw)
Write-Output "patched $p"
