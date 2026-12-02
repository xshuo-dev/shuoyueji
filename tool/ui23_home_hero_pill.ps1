# UI 2.3 correction — restore the couple-signature pill in every hero state.
# The pill carries the waiting hint when unpaired, so gating it on "has a photo"
# dropped the waiting copy entirely. Original design always shows it.
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path -Parent $PSScriptRoot)

$path = 'lib/features/home/home_screen.dart'
$lines = [System.IO.File]::ReadAllLines($path)
$out = New-Object System.Collections.Generic.List[string]

$i = 0
$removedGate = 0
$dedented = 0
$removedDecl = 0
while ($i -lt $lines.Count) {
  $line = $lines[$i]

  # Drop the dead declaration together with its two comment lines.
  if ($line -match '^\s*final heroHasPhoto =$') {
    if ($out.Count -ge 3) {
      $out.RemoveRange($out.Count - 3, 3)
    }
    # skip until the closing `;`
    while ($i -lt $lines.Count -and $lines[$i] -notmatch ';\s*$') { $i++ }
    # skip the blank line that followed the declaration
    $i++
    if ($i -lt $lines.Count -and $lines[$i].Trim() -eq '') { $i++ }
    $removedDecl++
    continue
  }

  # Drop the gate, then dedent its body by two spaces.
  if ($line -match '^(\s*)if \(heroHasPhoto\)$') {
    $removedGate++
    $i++
    $depth = 0
    $started = $false
    while ($i -lt $lines.Count) {
      $body = $lines[$i]
      $out.Add('  ' + $body.Substring(2))
      $dedented++
      foreach ($ch in $body.ToCharArray()) {
        if ($ch -eq '(' -or $ch -eq '[' -or $ch -eq '{') { $depth++; $started = $true }
        elseif ($ch -eq ')' -or $ch -eq ']' -or $ch -eq '}') { $depth-- }
      }
      $i++
      if ($started -and $depth -le 0) { break }
    }
    continue
  }

  $out.Add($line)
  $i++
}

if ($removedGate -ne 1) { throw "expected exactly one hero gate, removed $removedGate" }
if ($removedDecl -ne 1) { throw "expected exactly one heroHasPhoto declaration, removed $removedDecl" }

[System.IO.File]::WriteAllLines($path, $out)
Write-Host "hero gate removed; dedented $dedented line(s)"
