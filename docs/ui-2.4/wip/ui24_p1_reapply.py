"""Re-apply the UI 2.4 home cover treatment after the parallel writer restored
the monogram variant. CRLF-safe, anchor-asserted."""

from pathlib import Path

path = Path("lib/features/home/home_screen.dart")
text = path.read_text(encoding="utf-8")
crlf = "\r\n" in text
if crlf:
    text = text.replace("\r\n", "\n")


def swap(old: str, new: str) -> None:
    global text
    assert text.count(old) == 1, (text.count(old), old[:60])
    text = text.replace(old, new)


swap("  static const double _photoHeight = 184;", "  static const double _photoHeight = 200;")

swap(
    """    final showDaysCard = isPaired && daysTogether != null;
""",
    """    final showDaysCard = isPaired && daysTogether != null;

    final selfLabel = selfName.trim().isEmpty
        ? strings.selfFallbackName
        : selfName.trim();
    final partnerLabel = partnerName.trim().isEmpty
        ? strings.partnerFallbackName
        : partnerName.trim();
    // Without a photo the cover is set as the couple's magazine cover: their
    // names in the display serif carry the card instead of an upload glyph.
    final pairLabel = isPaired
        ? '$selfLabel  ×  $partnerLabel'
        : strings.homeHeroWaitingForPartner;
""",
)

swap(
    """          if (isPaired)
            Positioned(
              right: 16,
              top: 10,
              child: _MonogramWatermark(
                selfInitial: _HomeHeader._initialOf(
                  selfName,
                  strings.selfFallbackName,
                ),
                partnerInitial: _HomeHeader._initialOf(
                  partnerName,
                  strings.partnerFallbackName,
                ),
                isDark: isDark,
              ),
            ),
""",
    "",
)

swap(
    """          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.add_photo_alternate_outlined,
                  size: 34,
                  color: isDark ? AppTheme.goldSoft : AppTheme.roseInk,
                ),
                const SizedBox(height: 10),
                Text(
                  strings.coverEmptyTitle,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: isDark ? AppTheme.warmWhite90 : AppTheme.ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  strings.coverEmptyHint,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
                  ),
                ),
              ],
            ),
          ),
""",
    """          Align(
            alignment: Alignment.bottomLeft,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  pairLabel,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.displaySerif.copyWith(
                    fontSize: isPaired ? 26 : 19,
                    height: 1.2,
                    color: inkColor,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  strings.coverEmptyHint,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppTheme.radiusPill),
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.06)
                        : AppTheme.paper.withValues(alpha: 0.72),
                    border: Border.all(
                      color: isDark
                          ? AppTheme.blush.withValues(alpha: 0.28)
                          : AppTheme.rose.withValues(alpha: 0.32),
                      width: 0.9,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.add_photo_alternate_outlined,
                        size: 15,
                        color: isDark ? AppTheme.goldSoft : AppTheme.roseInk,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        strings.coverEmptyTitle,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: isDark ? AppTheme.warmWhite90 : AppTheme.roseInk,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
""",
)

# Drop the now-unused watermark widget class.
start = text.index("class _MonogramWatermark extends StatelessWidget {")
end = text.index("class _", start + 10)
text = text[:start] + text[end:]

if crlf:
    text = text.replace("\n", "\r\n")
path.write_text(text, encoding="utf-8")
print("home cover re-applied; crlf:", crlf)
