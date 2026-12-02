# UI 2.3 correction — the restored 2-column "us" grid needs a scroll guard
# before tapping the space-status tile, and the section is 2 rows tall now.
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path -Parent $PSScriptRoot)

$p = 'test/widget_test.dart'
$t = [System.IO.File]::ReadAllText($p)

$oldTap = "    expect(spaceStatusEntry, findsOneWidget);`r`n    await tester.tap(spaceStatusEntry);"
$newTap = "    expect(spaceStatusEntry, findsOneWidget);`r`n    await tester.ensureVisible(spaceStatusEntry);`r`n    await tester.pumpAndSettle();`r`n    await tester.tap(spaceStatusEntry);"
if (-not $t.Contains($oldTap)) { throw 'tap guard anchor missing' }
$t = $t.Replace($oldTap, $newTap)

$oldH = 'expect(tester.getSize(spaceModuleCard).height, lessThan(220));'
$newH = 'expect(tester.getSize(spaceModuleCard).height, lessThan(240));'
if (-not $t.Contains($oldH)) { throw 'height anchor missing' }
$t = $t.Replace($oldH, $newH)

[System.IO.File]::WriteAllText($p, $t)
Write-Host 'patched widget_test guards'
