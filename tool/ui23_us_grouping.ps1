# UI 2.3 correction — restore the original "us" tab grouping.
# Before: 我们的互动 (问答/计划笔记/纪念日) + 共同回忆 (4) + 个人资料与管理 (5).
# After:  我们的空间 (纪念日/我的资料/设置与更多/空间状态)
#         共同回忆   (时光信箱/100 件事/时光轴/年度报告/节日惊喜/回忆导出)
#         我们的互动 (每日恋爱问答/计划笔记)
# Nothing is dropped: the two 2.4 additions move into their own group instead of
# replacing the space group the design had.
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path -Parent $PSScriptRoot)

$path = 'lib/features/settings/settings_screen.dart'
$text = [System.IO.File]::ReadAllText($path)
$nl = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }
$L = { param([string]$s) ($s -split "`r?`n") -join $nl }

# 1) Call site: space -> memories -> interaction.
$callPattern = '(?s)_buildMemoriesSection\(\s*context,\s*strings,\s*isDark: isDark,\s*isPaired: isPaired,\s*\),\s*const SizedBox\(height: 18\),\s*_buildSpaceSection\(\s*context,\s*strings,\s*isPaired: isPaired,\s*isDark: isDark,\s*selfName: selfName,\s*partnerName: partnerName,\s*\),\s*const SizedBox\(height: 18\),\s*_buildManagementSection\(context, strings, isDark: isDark\),'
if (-not [regex]::IsMatch($text, $callPattern)) { throw 'us call site not found' }

$callBlock = @'
_buildSpaceSection(
            context,
            strings,
            isPaired: isPaired,
            isDark: isDark,
            partnerName: partnerName,
          ),
          const SizedBox(height: 18),
          _buildMemoriesSection(
            context,
            strings,
            isDark: isDark,
            isPaired: isPaired,
          ),
          const SizedBox(height: 18),
          _buildInteractionSection(
            context,
            strings,
            isDark: isDark,
            isPaired: isPaired,
            selfName: selfName,
            partnerName: partnerName,
          ),
'@
$text = [regex]::Replace($text, $callPattern, { param($m) (& $L $callBlock).TrimEnd("`r", "`n") }, 'None')

# 2) Replace the three section builders with the restored three.
$methodPattern = '(?s)  Widget _buildSpaceSection\(.*?(?=  String _resolvedSelfName\()'
if (-not [regex]::IsMatch($text, $methodPattern)) { throw 'us section methods not found' }

$methods = @'
  Widget _buildSpaceSection(
    BuildContext context,
    AppStrings strings, {
    required bool isPaired,
    required bool isDark,
    required String? partnerName,
  }) {
    final controller = AppScope.of(context);

    return _SpaceModule(
      key: const ValueKey('us-space-section'),
      isDark: isDark,
      title: strings.spaceSection,
      entries: [
        _SpaceModuleEntryData(
          icon: Icons.favorite_border,
          label: strings.anniversarySectionTitle,
          onTap: () => _openPartnerScreen(
            controller,
            strings,
            isPaired: isPaired,
            partnerName: partnerName,
            title: strings.anniversarySectionTitle,
          ),
        ),
        _SpaceModuleEntryData(
          icon: Icons.badge_outlined,
          label: strings.profileEntryTooltip,
          onTap: () => _openProfileScreen(controller, strings),
        ),
        _SpaceModuleEntryData(
          icon: Icons.settings_outlined,
          label: strings.settingsMoreTitle,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const SettingsMoreScreen()),
          ),
        ),
        _SpaceModuleEntryData(
          icon: Icons.info_outline,
          label: strings.spaceStatusLabel,
          onTap: isPaired
              ? () => _openSpaceStatusScreen(
                  controller,
                  strings,
                  partnerName: _resolvedPartnerName(controller),
                )
              : null,
        ),
      ],
    );
  }

  // ─── Helper methods ─────────────────────────────────────────────────

  Widget _buildMemoriesSection(
    BuildContext context,
    AppStrings strings, {
    required bool isDark,
    required bool isPaired,
  }) {
    return _SpaceModule(
      key: const ValueKey('us-memories-section'),
      isDark: isDark,
      title: strings.memoriesSectionTitle,
      cardKey: 'us-memories-module-card',
      entries: [
        _SpaceModuleEntryData(
          icon: Icons.mark_email_unread_outlined,
          label: strings.timeLettersTitle,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const TimeLettersScreen()),
          ),
        ),
        _SpaceModuleEntryData(
          icon: Icons.checklist_rounded,
          label: strings.bucketListTitle,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const BucketListScreen()),
          ),
        ),
        _SpaceModuleEntryData(
          icon: Icons.timeline_rounded,
          label: strings.timelineTitle,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const MemoryTimelineScreen(),
            ),
          ),
        ),
        _SpaceModuleEntryData(
          icon: Icons.insights_outlined,
          label: strings.annualReportTitle,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const AnnualReportScreen()),
          ),
        ),
        _SpaceModuleEntryData(
          icon: Icons.celebration_outlined,
          label: strings.festivalTitle,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const FestivalScreen()),
          ),
        ),
        _SpaceModuleEntryData(
          icon: Icons.ios_share_outlined,
          label: strings.exportTitle,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const MemoryExportScreen()),
          ),
        ),
      ],
    );
  }

  Widget _buildInteractionSection(
    BuildContext context,
    AppStrings strings, {
    required bool isDark,
    required bool isPaired,
    required String selfName,
    required String? partnerName,
  }) {
    final controller = AppScope.of(context);
    final spaceId = controller.currentSpaceId;
    final selfProfileId = controller.selfProfileId;

    return _SpaceModule(
      key: const ValueKey('us-interaction-section'),
      isDark: isDark,
      title: strings.interactionSectionTitle,
      cardKey: 'us-interaction-module-card',
      entries: [
        _SpaceModuleEntryData(
          icon: Icons.auto_awesome_outlined,
          label: strings.dailyQuestionTitle,
          onTap: isPaired && spaceId != null && selfProfileId != null
              ? () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => DailyQaHistoryScreen(
                      spaceId: spaceId,
                      selfProfileId: selfProfileId,
                      selfName: selfName,
                      partnerName: partnerName ?? strings.partnerFallbackName,
                    ),
                  ),
                )
              : null,
        ),
        _SpaceModuleEntryData(
          icon: Icons.edit_calendar_outlined,
          label: strings.plansNotesTab,
          onTap: isPaired
              ? () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        const PlansNotesScreen(mode: PlansNotesMode.plan),
                  ),
                )
              : null,
        ),
      ],
    );
  }

'@

$text = [regex]::Replace($text, $methodPattern, { param($m) (& $L $methods) }, 'None')
[System.IO.File]::WriteAllText($path, $text)
Write-Host 'patched us grouping'
