#Requires -Version 7
<#
.SYNOPSIS
  Builds the Android app and publishes it as an update for every phone.
.EXAMPLE
  ./tool/publish_android.ps1 -Notes 'Bloqueo con huella.'
.EXAMPLE
  ./tool/publish_android.ps1 -Notes 'Prueba' -BuildOnly
#>
param(
    # What is new, shown to the user.
    [Parameter(Mandatory)][ValidateLength(1, 1000)][string]$Notes,
    # Build and check the APK, publish nothing.
    [switch]$BuildOnly
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Phones only take updates signed with the key of the installed app.
$signer = 'c2ef8b96797df24a4c23bc39dff5951c8de49fb0e0d62563cc888bbed38b4d44'
$captureInbox = 'ordo.aapp@gmail.com'
$maxBytes = 50MB
$keep = 3

$repo = Split-Path $PSScriptRoot
$app = "$repo/app"

# Runs a program and stops when it fails. Its output is returned.
function Invoke-Tool([string]$Name, [string[]]$Arguments) {
    $output = & $Name @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Name $($Arguments[0..1] -join ' ') failed ($LASTEXITCODE)." }
    $output
}

function Invoke-Sql([string]$Sql, [switch]$Write) {
    # From a file: accents and quotes arrive as they are.
    $file = New-TemporaryFile
    try {
        Set-Content $file $Sql -Encoding utf8NoBOM
        $mode = $Write ? '--yes' : '--read-only'
        $json = Invoke-Tool npx @('supabase', 'db', 'query', '--remote', $mode, '--output-format', 'json', '--file', "$file")
        $text = $json -join "`n"
        $start = $text.IndexOf('{')
        if ($start -lt 0) { throw 'The database gave no answer.' }
        , @(($text.Substring($start) | ConvertFrom-Json).rows)
    } finally { Remove-Item $file }
}

Push-Location $repo
try {
    if (Invoke-Tool git @('status', '--porcelain')) {
        if (-not $BuildOnly) { throw 'There are uncommitted changes: publish only what is in Git.' }
        Write-Warning 'Building with uncommitted changes.'
    }

    # One more than the last version published.
    $releases = @()
    if (-not $BuildOnly) {
        $releases = Invoke-Sql 'select version_code, path from public.app_releases order by version_code desc'
    }
    # Hand-made builds are version 1.
    $code = $releases.Count ? [int]$releases[0].version_code + 1 : 2
    $base = (Select-String -Path "$app/pubspec.yaml" -Pattern '^version:\s*(\d+\.\d+)\.').Matches[0].Groups[1].Value
    $name = "$base.$code"

    $ref = (Get-Content "$repo/supabase/.temp/project-ref" -Raw).Trim()
    $keys = (Invoke-Tool npx @('supabase', 'projects', 'api-keys', '--output-format', 'json')) -join "`n" | ConvertFrom-Json
    $key = @($keys.keys | Where-Object type -EQ 'publishable')[0].api_key
    if ($key -notlike 'sb_publishable_*') { throw 'No publishable key found.' }

    Write-Host "Building Ordo $name..."
    Push-Location $app
    try {
        # Only 64-bit phones: with every architecture it goes over $maxBytes.
        Invoke-Tool flutter @(
            'build', 'apk', '--release', '--target-platform', 'android-arm64', "--build-number=$code", "--build-name=$name",
            "--dart-define=SUPABASE_URL=https://$ref.supabase.co",
            "--dart-define=SUPABASE_PUBLISHABLE_KEY=$key",
            "--dart-define=CAPTURE_INBOX_ADDRESS=$captureInbox"
        ) | Out-Host
    } finally { Pop-Location }

    $apk = "$app/build/app/outputs/flutter-apk/app-release.apk"
    $sdk = $env:ANDROID_HOME ?? "$env:LOCALAPPDATA/Android/Sdk"
    $tools = (Get-ChildItem "$sdk/build-tools" -Directory | Sort-Object { [version]($_.Name -replace '-.*') } | Select-Object -Last 1).FullName
    $certs = (Invoke-Tool "$tools/apksigner.bat" @('verify', '--print-certs', $apk)) -join "`n"
    if ($certs -notmatch "SHA-256 digest: $signer") { throw 'Signed with another key: phones would refuse it.' }
    $badging = (Invoke-Tool "$tools/aapt2.exe" @('dump', 'badging', $apk)) -join "`n"
    if ($badging -notmatch "name='com\.ordo\.ordo' versionCode='$code'") { throw 'The APK is not the version expected.' }
    $size = (Get-Item $apk).Length
    if ($size -gt $maxBytes) { throw "The APK is too big to publish: $size bytes." }
    $sha = (Get-FileHash $apk -Algorithm SHA256).Hash.ToLowerInvariant()

    if ($BuildOnly) {
        Write-Host "Ready, not published: $apk ($name, $size bytes, $sha)"
        return
    }

    # The file first: a release is only offered once it can be downloaded.
    $path = "android/ordo-$code.apk"
    # The CLI takes "C:" for a protocol, so the path is relative.
    Invoke-Tool npx @('supabase', '--experimental', 'storage', 'cp', 'app/build/app/outputs/flutter-apk/app-release.apk', "ss:///app-releases/$path",
        '--remote', '--yes', '--content-type', 'application/vnd.android.package-archive') | Out-Host
    $text = $Notes.Replace("'", "''")
    $null = Invoke-Sql -Write @"
insert into public.app_releases (version_code, version_name, path, size_bytes, sha256, notes)
values ($code, '$name', '$path', $size, '$sha', '$text');
"@
    $now = Invoke-Sql "select sha256 from public.app_releases where version_code = $code"
    if ($now.Count -ne 1 -or $now[0].sha256 -ne $sha) { throw 'The release was not saved.' }
    Write-Host "Published: Ordo $name."

    # The free plan has 1 GB: only the last versions keep their file.
    foreach ($old in @($releases | Select-Object -Skip ($keep - 1))) {
        if ($old.path -notmatch '^android/ordo-\d+\.apk$') { continue }
        # First out of the list, so that nobody is offered a missing file.
        $null = Invoke-Sql -Write "delete from public.app_releases where version_code = $($old.version_code);"
        Invoke-Tool npx @('supabase', '--experimental', 'storage', 'rm', "ss:///app-releases/$($old.path)", '--remote', '--yes') | Out-Host
    }
} finally { Pop-Location }
