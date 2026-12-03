# Exercises the production guards in tool/release_build.ps1 without building:
# every case must throw before `flutter build apk` is reached.
$ErrorActionPreference = 'Continue'
Set-Location (Split-Path -Parent $PSScriptRoot)

$cases = @(
  @{ name = 'no env';            url = $null; key = $null },
  @{ name = 'local host';        url = 'http://10.0.2.2:54321'; key = 'sb_publishable_somethingelse' },
  @{ name = 'localhost plain';   url = 'http://localhost:54321'; key = 'sb_publishable_somethingelse' },
  @{ name = 'local stack key';   url = 'https://abcdefghijklmnop.supabase.co'; key = 'sb_publishable_ACJWlzQHlZjBrEguHvfOxg_3BJgxAaH' },
  @{ name = 'secret key';        url = 'https://abcdefghijklmnop.supabase.co'; key = ('sb_' + 'secret_' + 'placeholder_for_guard_test') },
  @{ name = 'service_role jwt';  url = 'https://abcdefghijklmnop.supabase.co'; key = 'eyJhbGciOiJIUzI1NiJ9.eyJyb2xlIjoic2VydmljZV9yb2xlIn0.signature' },
  @{ name = 'http scheme';       url = 'http://abcdefghijklmnop.supabase.co'; key = 'sb_publishable_somethingelse' },
  @{ name = 'wrong host';        url = 'https://example.com'; key = 'sb_publishable_somethingelse' },
  @{ name = 'ipv6 loopback';     url = 'https://[::1]:54321'; key = 'sb_publishable_somethingelse' },
  @{ name = 'trailing dot local'; url = 'https://localhost.:54321'; key = 'sb_publishable_somethingelse' },
  @{ name = 'suffix attack';     url = 'https://x.supabase.co.evil.com'; key = 'sb_publishable_somethingelse' }
)

$passed = 0
foreach ($c in $cases) {
  if ($c.url) { $env:SUPABASE_URL = $c.url } else { Remove-Item Env:\SUPABASE_URL -ErrorAction SilentlyContinue }
  if ($c.key) { $env:SUPABASE_ANON_KEY = $c.key } else { Remove-Item Env:\SUPABASE_ANON_KEY -ErrorAction SilentlyContinue }

  $out = & pwsh -NoProfile -File tool\release_build.ps1 2>&1 | Out-String
  $blocked = $out -match 'SUPABASE_URL and SUPABASE_ANON_KEY must both be set|local host|local stack publishable key|secret key|service_role|must use https|must be <project-ref>'
  $startedBuild = $out -match 'flutter build apk|Start-Build|Running Gradle'
  $verdict = if ($blocked -and -not $startedBuild) { 'BLOCKED (ok)'; $passed++ } else { 'NOT BLOCKED (bad)' }
  Write-Host ("{0,-18} {1}" -f $c.name, $verdict)
}
Write-Host "guards passed: $passed / $($cases.Count)"
Remove-Item Env:\SUPABASE_URL -ErrorAction SilentlyContinue
Remove-Item Env:\SUPABASE_ANON_KEY -ErrorAction SilentlyContinue
