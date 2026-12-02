# UI 2.3 P3 accessibility polish.
#
# Four defects observed in the TalkBack dumps under
# docs/ui-2.3/device/release/talkback:
#   1. ShuoButton announced its label twice (outer Semantics + inner Text).
#   2. The home avatar cluster read "去我们 / 小 / 阿 / &" instead of one label.
#   3. The notification bell merged its unread badge text into the label.
#   4. The us-tab AppBar icons reused the tile names ("设置与更多", "我的资料"),
#      so two different controls shared one name.
# The hero verbosity reported earlier is gone: ShuoPressable now excludes child
# semantics when it carries a label, and the dump shows a single "更换封面".

$ErrorActionPreference = 'Stop'
Set-Location (Split-Path -Parent $PSScriptRoot)

function Read-Text([string]$path) { [System.IO.File]::ReadAllText((Resolve-Path $path)) }
function Save-Text([string]$path, [string]$text) { [System.IO.File]::WriteAllText((Resolve-Path $path), $text) }

# The repo mixes CRLF and LF files; anchors must match the target byte for byte,
# so every block is joined with the ending that file actually uses.
$script:NL = "`r`n"
function L([string]$text) { ($text -split "`r?`n") -join $script:NL }
function Use-File([string]$path) {
  $raw = Read-Text $path
  $script:NL = if (([regex]::Matches($raw, "`r`n")).Count -gt 0) { "`r`n" } else { "`n" }
  return $raw
}

# --- 1. ShuoButton: one node, one announcement -------------------------------
$p = 'lib/shared/design/shuo_button.dart'
$t = Use-File $p
$old = L @'
    return Semantics(
      button: true,
      enabled: _enabled,
      label: semanticLabel ?? label,
      child: ShuoPressable(
'@
$new = L @'
    // The label lives here, so the inner text must not publish a second node:
    // without the exclusion every button is announced twice ("写答案, 写答案").
    // onTap has to move up with it, because the pressable's own semantics are
    // excluded along with the text.
    return Semantics(
      button: true,
      enabled: _enabled,
      label: semanticLabel ?? label,
      excludeSemantics: true,
      onTap: _enabled ? onPressed : null,
      child: ShuoPressable(
'@
if (-not $t.Contains($old)) { throw 'shuo_button anchor missing' }
Save-Text $p $t.Replace($old, $new)

# --- 2 + 3. home header: avatar cluster and bell ----------------------------
$p = 'lib/features/home/home_screen.dart'
$t = Use-File $p

$old = L @'
          Semantics(
            button: true,
            label: strings.goUsLabel,
            child: GestureDetector(
              key: const ValueKey('home-header-pair'),
'@
$new = L @'
          // The cluster is a pair of initials plus an ampersand; announcing
          // those glyphs adds nothing to "去我们", so the children are dropped.
          Semantics(
            button: true,
            label: strings.goUsLabel,
            excludeSemantics: true,
            onTap: onOpenUs,
            child: GestureDetector(
              key: const ValueKey('home-header-pair'),
'@
if (-not $t.Contains($old)) { throw 'avatar cluster anchor missing' }
$t = $t.Replace($old, $new)

$old = L @'
    return Semantics(
      button: true,
      label: count > 0
          ? '${strings.notificationsTitle}，$count'
          : strings.notificationsTitle,
      child: GestureDetector(
        key: const ValueKey('home-notifications-bell'),
'@
$new = L @'
    // The badge is drawn as text inside the button; the count already lives in
    // the label, so the digit must not be announced a second time.
    return Semantics(
      button: true,
      label: count > 0
          ? '${strings.notificationsTitle}，$count'
          : strings.notificationsTitle,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        key: const ValueKey('home-notifications-bell'),
'@
if (-not $t.Contains($old)) { throw 'bell anchor missing' }
$t = $t.Replace($old, $new)
Save-Text $p $t

# --- 4. distinct names for the us-tab AppBar icons -------------------------
$p = 'lib/app/app_strings.dart'
$t = Use-File $p
$anchor = '  String get answerAction =>'
$insert = L @'
  // The masthead icons open the same screens as two tiles below, so they need
  // their own names: two controls with one name confuse screen-reader users.
  String get settingsOpenLabel =>
      _resolve(zhCn: '打开设置', zhTw: '開啟設定', en: 'Open settings', ja: '設定を開く', ko: '설정 열기');
  String get profileOpenLabel => _resolve(
    zhCn: '打开我的资料',
    zhTw: '開啟我的資料',
    en: 'Open my profile',
    ja: 'プロフィールを開く',
    ko: '내 프로필 열기',
  );
'@
$t = $t.Replace($anchor, $insert + "`r`n" + $anchor)
Save-Text $p $t

$p = 'lib/features/settings/settings_screen.dart'
$t = Use-File $p
$old = L @'
        key: const ValueKey('us-settings-icon'),
        icon: Icons.settings_outlined,
        tooltip: strings.settingsMoreTitle,
'@
$new = L @'
        key: const ValueKey('us-settings-icon'),
        icon: Icons.settings_outlined,
        tooltip: strings.settingsOpenLabel,
'@
if (-not $t.Contains($old)) { throw 'settings icon anchor missing' }
$t = $t.Replace($old, $new)
$old = L @'
        icon: Icons.person_outline,
        tooltip: strings.profileEntryTooltip,
'@
$new = L @'
        icon: Icons.person_outline,
        tooltip: strings.profileOpenLabel,
'@
if (-not $t.Contains($old)) { throw 'profile icon anchor missing' }
$t = $t.Replace($old, $new)
Save-Text $p $t

Write-Host 'P3 accessibility patch applied'
