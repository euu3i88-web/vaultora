# Vaultora — Offline Encrypted Vault

Flutter Android project for a local-only personal file vault.

## Included
- Master password setup on first launch and password prompt on later launches.
- Master password change: verifies the current password, re-encrypts stored file copies and the encrypted index with a newly derived key, then updates the local salt.
- AES-256-GCM authenticated encryption for imported file contents and vault index.
- PBKDF2-HMAC-SHA256 key derivation (210,000 iterations).
- Folder creation with optional individual folder access passwords.
- Change or remove folder passwords.
- Import multiple files, decrypt a temporary copy, and delete encrypted vault copies.
- Dark Material 3 UI.

## Important limitations and safety
- Forgotten master password means the encrypted vault cannot be decrypted. There is no reset, bypass, or recovery service. Do not uninstall the app or clear its data; keep the password safe.
- Folder passwords are access gates in the app UI. They are not separate encryption keys; files are encrypted with the master key.
- Importing creates an encrypted COPY. The original remains in its original Gallery/Downloads/File Manager location until the user deletes it manually.
- Export creates a decrypted copy in app cache. It must be removed after use. This starter does not provide secure in-app media preview.
- Large videos may use substantial memory because the current importer reads selected files into memory. Production should add streaming encryption and file-size testing.
- Android cannot let an ordinary app hide other installed apps or read their private app data.
- This starter has not undergone an independent security audit or physical-device QA. Test thoroughly before storing sensitive information or publishing.

## Build
```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```
APK output: `build/app/outputs/flutter-apk/app-release.apk`

## Codemagic
1. Upload this source ZIP to a Git repository.
2. Add the repository to Codemagic and use the included `codemagic.yaml`.
3. This workflow does NOT require a `vaultora_keystore` entry. It signs the APK using the build machine's debug signing key.
4. Download `app-release.apk` from build artifacts.

### Signing warning
An installable APK must be signed. This project uses a debug signing key automatically to avoid a manual keystore setup for initial testing. This is not a recommended permanent publisher identity: the signing key may differ between build environments, and future updates may not install over previous builds. For a stable public Uptodown app and updates, create and securely keep your own long-lived release keystore in Codemagic. Do not put that keystore in this ZIP or in GitHub.

## Uptodown preparation
Before submission, choose a unique application ID, app name/icon, prepare screenshots and a privacy policy, test the APK on physical devices, and check Uptodown's current submission requirements. Upload a signed release APK, not source ZIP.


## Analyzer compatibility
The source uses `Color.withValues(alpha: ...)` instead of the deprecated `withOpacity`.
The Codemagic analyze step uses `--no-fatal-infos` because the Flutter SDK version in the build image may emit SDK-level informational deprecation notices (including the `material.dart` import notice). Analyzer warnings and errors remain build-stopping.
