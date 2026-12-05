# Verifies the release bundles and writes SHA256SUMS.txt.
# Usage: powershell -ExecutionPolicy Bypass -File scripts/verify_release.ps1
param(
    [string]$Version = "0.1.4",
    [string]$Dist = ""
)

$ErrorActionPreference = "Stop"
$root = Resolve-Path (Join-Path $PSScriptRoot "..")
if ([string]::IsNullOrWhiteSpace($Dist)) {
    $Dist = Join-Path $root "dist"
}
$Dist = (Resolve-Path $Dist).Path

Add-Type -AssemblyName System.IO.Compression.FileSystem

function Get-ZipEntries([string]$Path) {
    $archive = [System.IO.Compression.ZipFile]::OpenRead($Path)
    try {
        return @($archive.Entries | ForEach-Object { $_.FullName })
    } finally {
        $archive.Dispose()
    }
}

function Assert-Entry([string[]]$Entries, [string]$Name) {
    if (-not ($Entries | Where-Object { $_ -eq $Name })) {
        throw "missing entry: $Name"
    }
}

$windowsZip = Join-Path $Dist "MusicTagStudio-$Version-windows-x64.zip"
if (-not (Test-Path $windowsZip)) {
    throw "missing Windows bundle: $windowsZip"
}

$windowsEntries = Get-ZipEntries $windowsZip
foreach ($name in @(
    "music_tag_studio.exe",
    "flutter_windows.dll",
    "music_core.dll",
    "LICENSE",
    "README.txt"
)) {
    Assert-Entry $windowsEntries $name
}
Write-Output "Windows bundle OK: $($windowsEntries.Count) entries"

$files = @($windowsZip)

$apk = Join-Path $Dist "MusicTagStudio-$Version-android.apk"
if (Test-Path $apk) {
    $apkEntries = Get-ZipEntries $apk
    Assert-Entry $apkEntries "AndroidManifest.xml"
    Assert-Entry $apkEntries "classes.dex"
    if (-not ($apkEntries | Where-Object { $_ -match '^META-INF/.*\.(RSA|DSA|EC)$' })) {
        throw "APK has no v1 signature block"
    }
    Write-Output "Android APK OK: $($apkEntries.Count) entries, signed"
    $files += $apk
} else {
    Write-Output "Android APK not present locally (CI verifies the pinned certificate)"
}

$ipa = Join-Path $Dist "MusicTagStudio-$Version-ios-unsigned.ipa"
if (Test-Path $ipa) {
    $ipaEntries = Get-ZipEntries $ipa
    Assert-Entry $ipaEntries "Payload/Runner.app/Info.plist"
    if ($ipaEntries | Where-Object { $_ -match '^Payload/Runner\.app/_CodeSignature/' }) {
        throw "iOS IPA unexpectedly contains a root _CodeSignature"
    }
    Write-Output "iOS IPA OK: unsigned Payload/Runner.app"
    $files += $ipa
} else {
    Write-Output "iOS IPA not present locally (CI verifies it is unsigned)"
}

$lines = @()
foreach ($file in $files) {
    $hash = (Get-FileHash -Path $file -Algorithm SHA256).Hash.ToLowerInvariant()
    $size = (Get-Item $file).Length
    $name = Split-Path $file -Leaf
    Write-Output ("{0}  {1}  {2} bytes" -f $hash, $name, $size)
    $lines += "$hash  $name"
}
$lines | Set-Content -Path (Join-Path $Dist "SHA256SUMS.txt") -Encoding ASCII
Write-Output "Wrote $(Join-Path $Dist 'SHA256SUMS.txt')"
