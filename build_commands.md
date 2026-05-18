# Build / run commands (with `.env`)

This repo supports **desktop Google Drive OAuth** on Windows/Linux via `--dart-define-from-file=.env`.

> The values in `.env` are compiled into the app at build/run time via `String.fromEnvironment(...)`.

## 0) One-time setup

1. Create your local `.env` (do **not** commit it):

```powershell
Copy-Item .env.example .env
```

2. If you need secrets (OAuth secret / API tokens), copy the secrets template for reference:

```powershell
Get-Content .env.secrets.example
```

…then paste those keys into your local `.env` and fill in real values.

> Runtime overrides: the app also supports an in-app Runtime env editor (Settings → Runtime env).
> Those values win over build-time `.env` values.

3. Edit `.env` and set:

- `GOOGLE_OAUTH_DESKTOP_CLIENT_ID`
- `GOOGLE_OAUTH_DESKTOP_CLIENT_SECRET`

Optional (Finance FX auto-fetch):

- `FINANCE_FX_PROVIDER`
- `FINANCE_FX_API_KEY`

4. Fetch dependencies:

```powershell
flutter pub get
```

> If you just pulled new changes and builds suddenly fail, doing `flutter pub get` again (and in rare cases `flutter clean`) usually fixes it.

## 1) Run (Windows)

```powershell
flutter run -d windows --dart-define-from-file=.env
```

## 2) Build release (Windows)

```powershell
flutter build windows --release --dart-define-from-file=.env
```

Output is under:

- `build\windows\x64\runner\Release\`

## 3) Run / build (Linux)

```bash
flutter run -d linux --dart-define-from-file=.env
```

```bash
flutter build linux --release --dart-define-from-file=.env
```

## 4) Run / build (macOS)

```bash
flutter run -d macos --dart-define-from-file=.env
```

```bash
flutter build macos --release --dart-define-from-file=.env
```

## 5) Run / build (iOS)

```bash
flutter run -d ios
```

```bash
flutter build ios --release
```

### iOS note (Diary lock)

The app uses **device authentication** (PIN/password/biometrics) to lock the Diary.

- iOS requires `NSFaceIDUsageDescription` in `ios/Runner/Info.plist`.
- This repo already includes it.

## 6) Run tests

Drive sync is disabled in widget/unit tests, so `.env` is not required.

```powershell
flutter test
```

## 7) Android builds (no `.env`)

Android Google sign-in **does not** read the desktop OAuth `--dart-define` values.

```powershell
flutter build apk --release
```

```powershell
flutter build appbundle --release
```

## 8) Notes

- If you use VS Code launch configs, they should include:
  - `--dart-define-from-file=.env`
- `.env` should stay local. Use `.env.example` for documentation.
