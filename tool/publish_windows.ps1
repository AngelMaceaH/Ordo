#Requires -Version 7
<#
.SYNOPSIS
  Builds the Windows app and publishes it as an update for every PC. The same
  ZIP installs Ordo by hand on a new PC.
.EXAMPLE
  ./tool/publish_windows.ps1 -Notes 'Nuevo reporte anual.'
.EXAMPLE
  ./tool/publish_windows.ps1 -Notes 'Prueba' -BuildOnly
#>
param(
    # What is new, shown to the user.
    [Parameter(Mandatory)][ValidateLength(1, 1000)][string]$Notes,
    # Build and check the ZIP, publish nothing.
    [switch]$BuildOnly
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$maxBytes = 50MB
$keep = 3
# Installed by hand, the first with updates: published ones have to be newer.
$handCode = 9

$repo = Split-Path $PSScriptRoot
$app = "$repo/app"

. "$PSScriptRoot/release.ps1"

# The C++ libraries that a PC may lack, from the compiler's own copy.
function Get-RuntimeFiles {
    $vswhere = "${env:ProgramFiles(x86)}/Microsoft Visual Studio/Installer/vswhere.exe"
    $folder = Invoke-Tool $vswhere @('-products', '*', '-property', 'installationPath') |
        ForEach-Object { Get-ChildItem "$_/VC/Redist/MSVC/*/x64/Microsoft.VC*.CRT" -Directory -ErrorAction Ignore } |
        Sort-Object { [version]$_.Parent.Parent.Name } | Select-Object -Last 1
    if (-not $folder) { throw 'The Visual C++ libraries were not found.' }
    'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll' | ForEach-Object { Get-Item "$folder/$_" }
}

Push-Location $repo
try {
    if (Invoke-Tool git @('status', '--porcelain')) {
        if (-not $BuildOnly) { throw 'There are uncommitted changes: publish only what is in Git.' }
        Write-Warning 'Building with uncommitted changes.'
    }

    # One more than the last version published for Windows; Android counts apart.
    $releases = @()
    if (-not $BuildOnly) {
        $releases = Invoke-Sql 'select version_code, path from public.windows_releases order by version_code desc'
    }
    $code = $releases.Count ? [int]$releases[0].version_code + 1 : $handCode + ($BuildOnly ? 0 : 1)
    $base = (Select-String -Path "$app/pubspec.yaml" -Pattern '^version:\s*(\d+\.\d+)\.').Matches[0].Groups[1].Value
    $name = "$base.$code"
    $defines = Get-DartDefines $repo

    Write-Host "Building Ordo $name..."
    # Deleted first: files of older builds would go in the ZIP.
    $built = "$app/build/windows/x64/runner/Release"
    if (Test-Path $built) { Remove-Item $built -Recurse -Force }
    Push-Location $app
    try {
        Invoke-Tool flutter (@('build', 'windows', '--release', "--build-number=$code", "--build-name=$name") + $defines) | Out-Host
    } finally { Pop-Location }
    $version = (Get-Item "$built/ordo.exe").VersionInfo.ProductVersion
    if ($version -ne "$name+$code") { throw "The app is not the version expected: $version." }

    # Instalar Ordo.cmd, and Ordo/ with the launcher and this version's folder.
    $stage = "$app/build/windows/package"
    if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
    $folder = "$stage/Ordo/app-$code"
    $null = New-Item $folder -ItemType Directory
    Copy-Item "$built/*" $folder -Recurse -Exclude 'native_assets.json'
    Get-RuntimeFiles | Copy-Item -Destination $folder
    Copy-Item "$app/build/windows/x64/launcher/Release/ordo_launcher.exe" "$stage/Ordo/ordo.exe"
    # cmd.exe needs Windows line endings, whatever Git left.
    $cmd = (Get-Content "$PSScriptRoot/windows/Instalar Ordo.cmd") -join "`r`n"
    Set-Content "$stage/Instalar Ordo.cmd" $cmd -Encoding ascii

    $zip = "$app/build/windows/Ordo-$name-Windows.zip"
    Compress-Archive "$stage/*" $zip -Force
    $size = (Get-Item $zip).Length
    if ($size -gt $maxBytes) { throw "The ZIP is too big to publish: $size bytes." }
    $sha = (Get-FileHash $zip -Algorithm SHA256).Hash.ToLowerInvariant()

    if ($BuildOnly) {
        Write-Host "Ready, not published: $zip ($name, $size bytes, $sha)"
        return
    }

    # The file first: a release is only offered once it can be downloaded.
    $path = "windows/ordo-$code.zip"
    # The CLI takes "C:" for a protocol, so the path is relative.
    Invoke-Tool npx @('supabase', '--experimental', 'storage', 'cp', "app/build/windows/Ordo-$name-Windows.zip", "ss:///app-releases/$path",
        '--remote', '--yes', '--content-type', 'application/zip') | Out-Host
    $text = $Notes.Replace("'", "''")
    $null = Invoke-Sql -Write @"
insert into public.windows_releases (version_code, version_name, path, size_bytes, sha256, notes)
values ($code, '$name', '$path', $size, '$sha', '$text');
"@
    $now = Invoke-Sql "select sha256 from public.windows_releases where version_code = $code"
    if ($now.Count -ne 1 -or $now[0].sha256 -ne $sha) { throw 'The release was not saved.' }
    Write-Host "Published: Ordo $name for Windows. To install it by hand: $zip"

    # The free plan has 1 GB: only the last versions keep their file.
    foreach ($old in @($releases | Select-Object -Skip ($keep - 1))) {
        if ($old.path -notmatch '^windows/ordo-\d+\.zip$') { continue }
        # First out of the list, so that nobody is offered a missing file.
        $null = Invoke-Sql -Write "delete from public.windows_releases where version_code = $($old.version_code);"
        Invoke-Tool npx @('supabase', '--experimental', 'storage', 'rm', "ss:///app-releases/$($old.path)", '--remote', '--yes') | Out-Host
    }
} finally { Pop-Location }
