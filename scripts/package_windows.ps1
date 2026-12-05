# Builds the Windows release bundle that can be copied to another PC.
# Usage: powershell -ExecutionPolicy Bypass -File scripts/package_windows.ps1
param(
    [string]$Version = "0.1.9"
)

$ErrorActionPreference = "Stop"
$root = Resolve-Path (Join-Path $PSScriptRoot "..")
# Flutter is installed outside PATH on this machine; make the script portable.
if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
    $candidates = @($env:FLUTTER_ROOT, "E:\App\flutter", "$env:LOCALAPPDATA\flutter")
    foreach ($candidate in $candidates) {
        if ($candidate -and (Test-Path (Join-Path $candidate "bin\flutter.bat"))) {
            $env:Path = (Join-Path $candidate "bin") + ";" + $env:Path
            break
        }
    }
}
$app = Join-Path $root "apps\flutter_app"
$release = Join-Path $app "build\windows\x64\runner\Release"
$stage = Join-Path $root "dist\MusicTagStudio-$Version-windows-x64"
$zip = Join-Path $root "dist\MusicTagStudio-$Version-windows-x64.zip"

Push-Location $app
try {
    flutter build windows --release
} finally {
    Pop-Location
}

if (-not (Test-Path (Join-Path $release "music_tag_studio.exe"))) {
    throw "Release build not found at $release"
}

if (Test-Path $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
New-Item -ItemType Directory -Force -Path $stage | Out-Null
Copy-Item -Path (Join-Path $release "*") -Destination $stage -Recurse -Force
Copy-Item -Path (Join-Path $root "LICENSE") -Destination $stage -Force

# Bundle the MSVC runtime so a clean Windows machine can start the app even
# without the Visual C++ redistributable installed.
$crtDir = Get-ChildItem "C:\Program Files (x86)\Microsoft Visual Studio" `
    -Recurse -Filter "msvcp140.dll" -ErrorAction SilentlyContinue |
    Where-Object { $_.FullName -match "\\x64\\Microsoft\.VC\d+\.CRT\\msvcp140\.dll$" } |
    Select-Object -First 1
if ($crtDir) {
    foreach ($dll in @("msvcp140.dll", "vcruntime140.dll", "vcruntime140_1.dll")) {
        $candidate = Join-Path $crtDir.DirectoryName $dll
        if (Test-Path $candidate) { Copy-Item $candidate $stage -Force }
    }
} else {
    Write-Warning "MSVC runtime not found; the target PC may need the VC++ redistributable."
}

@"
MusicTag Studio $Version (Windows x64)

1. Keep all files in this folder together.
2. Run music_tag_studio.exe.

Do not move the exe out of this folder: it needs data\, flutter_windows.dll,
music_core.dll and the bundled runtime DLLs.

Phase 1-7 features:
- Real tag and artwork reading for MP3, FLAC, M4A, OGG, OPUS, WAV, APE, AAC.
- Verified tag/artwork writes for MP3, FLAC, M4A, OGG, OPUS, WAV and AAC.
- SQLite library, incremental folder scan, search, albums/artists/genres.
- Single-track editor, batch editor, batch rename, normalization, front covers.
- Edit and rename history with verified undo.
- Optional MusicBrainz and Cover Art Archive matching, cached locally.

Settings > Run storage self-test exercises the transactional write path.
Android and iOS builds are published separately on GitHub Releases.
"@ | Set-Content -Path (Join-Path $stage "README.txt") -Encoding UTF8

if (Test-Path $zip) { Remove-Item -LiteralPath $zip -Force }
Compress-Archive -Path (Join-Path $stage "*") -DestinationPath $zip -CompressionLevel Optimal
$hash = (Get-FileHash -Path $zip -Algorithm SHA256).Hash
"$hash  $(Split-Path $zip -Leaf)" | Set-Content -Path "$zip.sha256" -Encoding ASCII

Write-Output "Bundle: $stage"
Write-Output "Zip:    $zip"
Write-Output "SHA256: $hash"
