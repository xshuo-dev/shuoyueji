# UI 2.3 correction — align the "us" tab tests with the restored grouping.
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path -Parent $PSScriptRoot)

$path = 'test/widget_test.dart'
$text = [System.IO.File]::ReadAllText($path)
$nl = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }

$group = (@'
    final spaceSection = find.byKey(const ValueKey('us-space-section'));
    expect(
      find.descendant(of: spaceSection, matching: find.text('Anniversaries')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: spaceSection, matching: find.text('My profile')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: spaceSection, matching: find.text('Settings & more')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: spaceSection, matching: find.text('Space status')),
      findsOneWidget,
    );
    final interactionSection = find.byKey(
      const ValueKey('us-interaction-section'),
    );
    expect(
      find.descendant(
        of: interactionSection,
        matching: find.text('Our everyday'),
      ),
      findsOneWidget,
    );
'@ -split "`r?`n") -join $nl

$patternA = "(?s)    expect\(find\.byKey\(const ValueKey\('us-space-section'\)\), findsOneWidget\);\s*final spaceSection = find\.byKey\(const ValueKey\('us-space-section'\)\);\s*expect\(\s*find\.descendant\(of: spaceSection, matching: find\.text\('Our everyday'\)\),\s*findsOneWidget,\s*\);\s*expect\(\s*find\.descendant\(of: spaceSection, matching: find\.text\('View more'\)\),\s*findsNothing,\s*\);\s*final managementSection = find\.byKey\(\s*const ValueKey\('us-management-section'\),\s*\);\s*expect\(\s*find\.descendant\(\s*of: managementSection,\s*matching: find\.text\('Space status'\),\s*\),\s*findsOneWidget,\s*\);\s*expect\(\s*find\.descendant\(of: spaceSection, matching: find\.text\('Calendar'\)\),\s*findsNothing,\s*\);\s*expect\(\s*find\.descendant\(of: spaceSection, matching: find\.text\('Plans'\)\),\s*findsNothing,\s*\);\s*expect\(\s*find\.descendant\(of: spaceSection, matching: find\.text\('Notes'\)\),\s*findsNothing,\s*\);\s*expect\(\s*find\.descendant\(of: spaceSection, matching: find\.text\('Settings'\)\),\s*findsNothing,\s*\);"

if (-not [regex]::IsMatch($text, $patternA)) { throw 'unpaired us assertions not found' }
$text = [regex]::Replace(
  $text,
  $patternA,
  { param($m) "    expect(find.byKey(const ValueKey('us-space-section')), findsOneWidget);" + $nl + $group },
  'None')

$patternB = "(?s)    final spaceSection = find\.byKey\(const ValueKey\('us-space-section'\)\);\s*expect\(\s*find\.descendant\(of: spaceSection, matching: find\.text\('View more'\)\),\s*findsNothing,\s*\);.*?final managementSection = find\.byKey\(\s*const ValueKey\('us-management-section'\),\s*\);\s*expect\(\s*find\.descendant\(\s*of: managementSection,\s*matching: find\.text\('Space status'\),\s*\),\s*findsOneWidget,\s*\);"

if (-not [regex]::IsMatch($text, $patternB)) { throw 'paired us assertions not found' }
$text = [regex]::Replace($text, $patternB, { param($m) $group.TrimEnd("`r", "`n") }, 'None')

[System.IO.File]::WriteAllText($path, $text)
Write-Host 'patched us grouping tests'
