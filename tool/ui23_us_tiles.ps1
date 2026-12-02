# UI 2.3 correction — the "us" tab modules go back to the original two-column
# icon tiles (a single-column chevron list read as a generic settings page and
# lost the couple-space feel). Tokens + ShuoPressable stay; stock InkWell does not.
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path -Parent $PSScriptRoot)

$path = 'lib/features/settings/settings_screen.dart'
$text = [System.IO.File]::ReadAllText($path)
$nl = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }
$L = { param([string]$s) ($s -split "`r?`n") -join $nl }

$pattern = '(?s)class _SpaceModule extends StatelessWidget \{.*?(?=/// Small icon container used in cards\.)'
if (-not [regex]::IsMatch($text, $pattern)) { throw 'space module block not found' }

$block = @'
class _SpaceModule extends StatelessWidget {
  const _SpaceModule({
    super.key,
    required this.isDark,
    required this.title,
    required this.entries,
    this.cardKey = 'us-space-module-card',
  });

  final bool isDark;
  final String title;
  final List<_SpaceModuleEntryData> entries;
  final String cardKey;

  @override
  Widget build(BuildContext context) {
    final tokens = ShuoTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          // The label sits on the night plate up top and on the pale wash
          // further down, so light mode keeps the cream chip it always had and
          // dark mode keeps bare gold type.
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: isDark
                  ? null
                  : tokens.surface.withValues(alpha: 0.84),
              borderRadius: BorderRadius.circular(tokens.radiusSm - 2),
            ),
            child: Padding(
              padding: isDark
                  ? EdgeInsets.zero
                  : const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Text(
                title,
                style: tokens.typography.overline.copyWith(
                  fontSize: 10.5,
                  letterSpacing: 1.6,
                  color: isDark ? tokens.goldSoft : tokens.roseInk,
                ),
              ),
            ),
          ),
        ),
        SizedBox(
          key: ValueKey(cardKey),
          width: double.infinity,
          child: DecoratedBox(
            decoration: _usPaper(context, isDark),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
              child: LayoutBuilder(
                builder: (context, constraints) => Wrap(
                  spacing: 10,
                  runSpacing: 12,
                  children: [
                    for (final entry in entries)
                      SizedBox(
                        width: (constraints.maxWidth - 10) / 2,
                        child: _SpaceModuleEntry(data: entry, isDark: isDark),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SpaceModuleEntryData {
  const _SpaceModuleEntryData({
    required this.icon,
    required this.label,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
}

/// Icon over label, the shape this tab has always used. Two of these per card
/// read as a couple's shelf of keepsakes; a chevron list reads as settings.
class _SpaceModuleEntry extends StatelessWidget {
  const _SpaceModuleEntry({required this.data, required this.isDark});

  final _SpaceModuleEntryData data;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final t = ShuoTokens.of(context);
    final enabled = data.onTap != null;
    final labelColor = enabled
        ? (isDark ? AppTheme.warmWhite90 : AppTheme.textPrimary)
        : (isDark ? AppTheme.warmWhite60 : AppTheme.warmGray400);

    return Semantics(
      button: enabled,
      enabled: enabled,
      label: data.label,
      child: ShuoPressable(
        key: ValueKey('us-space-entry-${data.label}'),
        onTap: data.onTap,
        enabled: enabled,
        semanticLabel: data.label,
        minHeight: t.tapTarget,
        borderRadius: BorderRadius.circular(t.radiusLg),
        child: Opacity(
          opacity: enabled ? 1.0 : 0.42,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isDark
                        ? AppTheme.rose.withValues(alpha: 0.14)
                        : AppTheme.blushMist,
                    border: Border.all(
                      color: AppTheme.blush.withValues(
                        alpha: isDark ? 0.30 : 0.50,
                      ),
                      width: 0.9,
                    ),
                  ),
                  child: Icon(
                    data.icon,
                    size: 20,
                    color: isDark ? AppTheme.goldSoft : AppTheme.roseInk,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  data.label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: t.typography.label.copyWith(
                    fontSize: 12.5,
                    height: 1.3,
                    letterSpacing: 0.1,
                    fontWeight: FontWeight.w500,
                    color: labelColor,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

'@

$text = [regex]::Replace($text, $pattern, { param($m) (& $L $block) }, 'None')
[System.IO.File]::WriteAllText($path, $text)
Write-Host "patched us module tiles"
