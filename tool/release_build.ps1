# Release build with the required Supabase client defines.
#
# A release build of this app refuses to start unless both values are present
# (see lib/app/supabase_config.dart -> assertReleaseReady). Never bake a
# production key into the repository: export it in the shell first.
#
# Usage (PowerShell):
#   $env:SUPABASE_URL = 'https://<project-ref>.supabase.co'
#   $env:SUPABASE_ANON_KEY = '<publishable or anon key from the secret store>'
#   pwsh -NoProfile -File tool/release_build.ps1
#
# The script is deliberately strict about what counts as production:
#   * the URL must be https and end in .supabase.co
#   * loopback / emulator hosts (localhost, 127.0.0.1, 10.0.2.2, 10.0.3.2,
#     192.168.*, *.local) are rejected
#   * the local stack's publishable key is rejected by value
#   * secret keys (sb_secret_*, or a JWT whose role is service_role) are
#     rejected outright: they must never ship inside a client
#   * nothing is printed except a masked fingerprint of the key
#
# Optional:
#   -Verify                 install on a connected device/emulator and check the
#                           start log (refuses to run for a local-stack build)
#   -OutDir <path>          where to copy the artifact (default build/release)
#   -AllowLocalStack        build against the local stack for device testing.
#                           The artifact is prefixed NOT-SHIPPABLE- and -Verify
#                           still works; production checks are skipped.

param(
  [switch]$Verify,
  [string]$OutDir = 'build/release',
  [switch]$AllowLocalStack
)

$ErrorActionPreference = 'Stop'
Set-Location (Split-Path -Parent $PSScriptRoot)

# The publishable key of the local Supabase stack used by the test runbooks.
# It is public by design, so it is the one client key that may appear in the
# repo - and exactly the one that must never reach a shippable build.
$LocalStackKey = 'sb_publishable_ACJWlzQHlZjBrEguHvfOxg_3BJgxAaH'
$LocalHosts = @(
  'localhost', '127.0.0.1', '0.0.0.0', '::1', '::',
  '10.0.2.2', '10.0.3.2', '10.0.2.15'
)

$url = $env:SUPABASE_URL
$key = $env:SUPABASE_ANON_KEY

if ([string]::IsNullOrWhiteSpace($url) -or [string]::IsNullOrWhiteSpace($key)) {
  throw @'
SUPABASE_URL and SUPABASE_ANON_KEY must both be set in the environment.
A release build without them throws at startup:
  Bad state: Release build must pass SUPABASE_URL and SUPABASE_ANON_KEY via --dart-define.

Set them from your secret store, for example:
  $env:SUPABASE_URL = 'https://<project-ref>.supabase.co'
  $env:SUPABASE_ANON_KEY = '<publishable key>'
'@
}

$url = $url.Trim()
$key = $key.Trim()

# --- never ship a secret key ------------------------------------------------
if ($key -like 'sb_secret_*') {
  throw 'SUPABASE_ANON_KEY is a secret key (sb_secret_...). Secret keys bypass RLS and must never be embedded in a client build.'
}

# A legacy service-role key is a JWT whose payload carries "role":"service_role".
$jwtPayload = $null
if ($key.Split('.').Count -eq 3) {
  try {
    $b64 = $key.Split('.')[1].Replace('-', '+').Replace('_', '/')
    switch ($b64.Length % 4) {
      2 { $b64 += '==' }
      3 { $b64 += '=' }
    }
    $jwtPayload = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($b64))
  } catch {
    $jwtPayload = $null
  }
}
if ($jwtPayload -and $jwtPayload -match '"role"\s*:\s*"service_role"') {
  throw 'SUPABASE_ANON_KEY is a service_role JWT. It bypasses RLS and must never be embedded in a client build.'
}
if ($key -match 'service_role') {
  throw 'SUPABASE_ANON_KEY mentions service_role. Refusing to build a client that carries a privileged key.'
}

# --- production shape checks ------------------------------------------------
$isLocalStack = $false
$parsed = $null
if (-not [Uri]::TryCreate($url, [UriKind]::Absolute, [ref]$parsed)) {
  throw "SUPABASE_URL is not an absolute URI: $url"
}

# Normalize the host before the loopback match: `[::1]` -> `::1` and
# `localhost.` -> `localhost` (defense in depth; .NET already canonicalizes
# 127.1 / 0x7f.0.0.1 / 2130706433 into 127.0.0.1).
$hostName = $parsed.Host.ToLowerInvariant().Trim('[', ']').TrimEnd('.')
if ($LocalHosts -contains $hostName -or $hostName -like '192.168.*' -or $hostName -like '*.local') {
  $isLocalStack = $true
}

if ($isLocalStack -and -not $AllowLocalStack) {
  throw @"
SUPABASE_URL points at a local host ($hostName). That is the device-test stack, not production.
Re-run with -AllowLocalStack to build a NOT-SHIPPABLE artifact for device testing, or export the
production URL: https://<project-ref>.supabase.co
"@
}

if (-not $isLocalStack) {
  if ($parsed.Scheme -ne 'https') {
    throw "SUPABASE_URL must use https for a production build (got $($parsed.Scheme))."
  }
  if (-not $hostName.EndsWith('.supabase.co')) {
    throw "SUPABASE_URL host must be <project-ref>.supabase.co for a production build (got $hostName)."
  }
  if ($key -eq $LocalStackKey) {
    throw 'The key is the local stack publishable key. Production needs the key from the project dashboard (Settings -> API).'
  }
  if ($key -like 'sb_publishable_*') {
    Write-Host 'note: key is a publishable key (new format) - make sure it belongs to the production project.' -ForegroundColor Yellow
  }
}

# --- build -----------------------------------------------------------------
# Only a fingerprint is ever printed: the key itself stays in the environment.
$fingerprint = (Get-FileHash -InputStream ([IO.MemoryStream]::new([Text.Encoding]::UTF8.GetBytes($key))) -Algorithm SHA256).Hash.Substring(0, 12)
Write-Host "target     : $(if ($isLocalStack) { 'LOCAL STACK (not shippable)' } else { 'production' })"
Write-Host "SUPABASE_URL       : $url"
Write-Host "SUPABASE_ANON_KEY  : sha256:$fingerprint… (masked, length $($key.Length))"
Write-Host ''

& "D:\flutter\flutter\bin\flutter.bat" build apk --release --no-version-check `
  "--dart-define=SUPABASE_URL=$url" "--dart-define=SUPABASE_ANON_KEY=$key"
if ($LASTEXITCODE -ne 0) { throw "flutter build apk failed with exit code $LASTEXITCODE" }

$apk = 'build/app/outputs/flutter-apk/app-release.apk'
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$prefix = if ($isLocalStack) { 'NOT-SHIPPABLE-' } else { '' }
$copy = Join-Path $OutDir "$($prefix)between-us-$stamp-release.apk"
Copy-Item $apk $copy

$size = (Get-Item $copy).Length
$hash = (Get-FileHash $copy -Algorithm SHA256).Hash
Write-Host ''
Write-Host "artifact : $copy"
Write-Host "bytes    : $size"
Write-Host "sha256   : $hash"
if ($isLocalStack) {
  Write-Host 'WARNING  : this APK talks to a local stack. Do not publish it.' -ForegroundColor Yellow
}

$apksigner = 'C:\Users\24866\AppData\Local\Android\Sdk\build-tools\37.0.0\apksigner.bat'
if (Test-Path $apksigner) {
  & $apksigner verify --print-certs $copy 2>&1 | Select-String -Pattern 'certificate DN|SHA-256 digest' | ForEach-Object { $_.Line.Trim() }
}

if ($Verify) {
  $adb = 'C:\Users\24866\AppData\Local\Android\Sdk\platform-tools\adb.exe'
  $devices = (& $adb devices) | Select-String -Pattern '\sdevice$'
  if (-not $devices) { throw 'No device/emulator in state "device"; cannot verify.' }
  & $adb install -r $copy
  & $adb shell am force-stop com.peakvision.between_us
  & $adb logcat -c
  & $adb shell am start -W -n com.peakvision.between_us/.MainActivity
  Start-Sleep -Seconds 8
  $pidApp = (& $adb shell pidof com.peakvision.between_us).Trim()
  if (-not $pidApp) { throw 'The app is not running after launch; the release build is broken.' }
  & $adb logcat -d --pid=$pidApp | Select-String -Pattern 'Supabase\]|Perf\]|Bad state' | ForEach-Object { $_.Line.Trim() }
}
