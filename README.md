# Disciplo

Disciplo is a focus + missions (quests) app with a light RPG-style progression system.

## Progression rules

- XP required to reach the next level increases after every level-up.
- On each level-up, the AI auto-allocates **2–3 stat points** based on what you did that level.
- Every **5 levels**, you earn **+1 stat point** that you can allocate manually.

## Cloud sync (Google Drive)

This app includes an optional Google Drive sync that stores backups in your Google Drive **AppData** folder (hidden from the normal Drive UI).

### What it does

- Uploads a single `focus_flutter_latest.json` (plus an optional daily snapshot)
- Downloading will **overwrite local data**
- Optional **Auto-upload** toggle (best-effort, debounced)
- Optional **Drive is primary storage** mode (bidirectional sync: pull remote changes / push local changes)
- Detects **sync conflicts** (both local + Drive changed since last upload) and asks you to resolve
- Optional **backup encryption** (passphrase-based; use the same passphrase on all devices)

### Setup notes

Google Drive sync requires Google OAuth configuration:

1. Create a Google Cloud project
2. Enable **Google Drive API**
3. Configure **OAuth consent screen**
4. Configure OAuth client IDs for your target platforms (Android/iOS/Web)

If OAuth is not configured, sign-in may appear to work but Drive upload/download can fail.

#### Windows/Linux (desktop) notes

Google sign-in on Windows/Linux uses a **desktop OAuth** flow (browser-based) and requires a **Desktop** OAuth client ID/secret.

1. In Google Cloud Console, create an **OAuth client ID → Desktop app**
2. Enable **Google Drive API** for the project
3. Run the app with desktop credentials via `--dart-define` (recommended: keep them in a local `.env`):

- Put values in `.env`:
	- `GOOGLE_OAUTH_DESKTOP_CLIENT_ID`
	- `GOOGLE_OAUTH_DESKTOP_CLIENT_SECRET`
- Then run:
	- `flutter run --dart-define-from-file=.env`

##### `.env` templates (recommended)

This repo includes templates to make setup easier while keeping secrets out of git:

- Copy `.env.example` → `.env` (safe/public-ish config)
- Use `.env.secrets.example` as a reference for which **secret** keys you may need (do **not** commit real secrets)

The real `.env` is gitignored.

#### Windows (Gradle) note

If your repo is on a different drive than your Pub cache (e.g. repo on `D:` but Pub cache on `C:`), some Android Gradle unit-test tasks can fail due to "different roots" path relativization.

This repo includes a build directory workaround in `android/build.gradle.kts` that keeps Pub-cache plugin build outputs on their own drive.

#### Android note: `google-services.json` / secret scanning

If GitHub Security → Secret scanning reports a Google API key leak in `android/app/google-services.json`, treat it as compromised:

- **Do not commit** `android/app/google-services.json` (this repo now ignores it).
- **Rotate / restrict** the key in Google Cloud / Firebase (recommended): restrict by Android package name + SHA-1 fingerprints and restrict API usage.
- Add your own local `android/app/google-services.json` for Android builds (you can copy `android/app/google-services.json.example` and fill values, or generate one via Firebase / FlutterFire tooling).

## Getting started

This is a Flutter app. Open the project in VS Code, then run it on a device/emulator.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## Installing the built app (desktop & mobile)

This repo includes small helper installers to register built artifacts with
the system so the app appears in the app launcher / Start Menu / Launchpad.

- Linux: `scripts/install_linux_app.sh` — copies icons and writes a `.desktop` entry.
- macOS: `scripts/install_macos_app.sh /path/to/Disciplo.app [--user]` — copies the `.app` bundle to `/Applications` or `~/Applications`.
- Windows: `scripts/install_windows_app.ps1 -ExePath C:\path\to\Disciplo.exe [-IconPath C:\path\to\icon.ico]` — installs the exe into `%LOCALAPPDATA%` and creates a Start Menu shortcut.

Notes:
- Android builds already include launcher entries via the manifest; build a release APK/AAB with `flutter build apk` or `flutter build appbundle` to install on devices.
- Web apps use `web/index.html` favicon; web platforms do not use an "app drawer" in the native sense.
- For Linux packaging into a distro package (DEB/AppImage/Flatpak), use the provided `.desktop` template at `linux/disciplo.desktop.template` as a starting point.

If you want, I can:
- add adaptive Android icon XML resources (mipmap-anydpi-v26) so modern launchers get adaptive icons,
- generate an Electron/NSIS or Inno Setup installer for Windows,
- or add a CI task to produce DEB/AppImage/AppImageHub uploads.
