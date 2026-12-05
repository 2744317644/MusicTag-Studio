# Release and Installation Guide

MusicTag Studio is distributed as a portable Windows bundle, a signed Android
APK and an unsigned iOS IPA. The iOS IPA must be signed with your own Apple
developer identity before it can be installed on a device.

## Download

Use the latest GitHub Release:
https://github.com/2744317644/MusicTag-Studio/releases/latest

Each release contains:

- `MusicTagStudio-<version>-windows-x64.zip`
- `MusicTagStudio-<version>-android.apk`
- `MusicTagStudio-<version>-ios-unsigned.ipa`
- `SHA256SUMS.txt`

Verify a download:

```powershell
Get-FileHash .\MusicTagStudio-*-windows-x64.zip -Algorithm SHA256
```

## Windows

1. Download and unzip the portable bundle.
2. Keep `music_tag_studio.exe`, `data\`, `flutter_windows.dll`,
   `music_core.dll`, the MSVC runtime DLLs, `LICENSE` and `README.txt` together.
3. Run `music_tag_studio.exe`.

No installer is required. The application stores its SQLite library under the
user's application support directory and never writes to the install folder.

## Android

1. Enable installation from your file manager or browser when prompted.
2. Install `MusicTagStudio-<version>-android.apk`.
3. Open MusicTag Studio and import files or a folder.

The APK is signed with the project's pinned release key. Android only accepts an
update if it is signed with the same key, so the signing key must be backed up.

### Signing key backup

The release key is stored as GitHub Actions secrets
(`ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`,
`ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`). Keep an offline copy of the
keystore and passwords. Losing the key means future APKs cannot update installed
copies.

## iOS

The IPA is intentionally unsigned. To install it:

1. Unzip the IPA and re-sign `Payload/Runner.app` with your Apple developer
   identity and provisioning profile.
2. Install the signed app with Xcode, Apple Configurator, or your MDM.

Use the same bundle identifier `com.musictagstudio.musicTagStudio` or update the
identifier consistently in the Xcode project before signing.

## Mobile file model

Android and iOS import **managed copies** into the app's storage. The original
document is never modified. Editing a managed copy does not write back to the
original SAF document or security-scoped file.

## Build from source

Requirements:

- Flutter stable with Windows desktop support
- Rust stable (MSVC toolchain on Windows)
- Visual Studio Build Tools with the Windows SDK

```powershell
git clone https://github.com/2744317644/MusicTag-Studio.git
cd MusicTag-Studio
cargo test -p music_core
cd apps/flutter_app
flutter pub get
flutter analyze
flutter test
flutter build windows --release
cd ../..
pwsh -File scripts/package_windows.ps1 -Version 0.1.4
pwsh -File scripts/verify_release.ps1 -Version 0.1.4
```

Android and iOS are built by GitHub Actions because Apple tooling is required
for iOS.

## Known limitations

- iOS and Android artifacts are CI-built but not device-tested in this
  environment.
- Mobile imports are managed copies; in-place write-back is not implemented.
- APE is read-only.
- M4A `covr` cannot preserve picture type/description.
- Cover Art Archive downloads depend on `archive.org` reachability.
- Batch operations are capped at 500 tracks and are not resumable.
- The Windows distribution is a portable bundle, not an MSI/EXE installer.
