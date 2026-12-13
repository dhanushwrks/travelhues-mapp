# travelhues-mapp

Flutter iOS/Android client mirroring **travelhues-app** for travelers, creators (TCC), and admin — role-conditional shells and the same Nest API.

## Project wiki

Dev dictionary: [`wiki/index.md`](wiki/index.md) (schema: [`wiki/SCHEMA.md`](wiki/SCHEMA.md)).

## Prerequisites

- Flutter stable on `PATH` (this machine: `~/development/flutter/bin`)
- Android Studio / SDK for Android; full Xcode for iOS device builds

```bash
export PATH="$HOME/development/flutter/bin:$PATH"
flutter doctor
```

## Run

```bash
cd travelhues-mapp
flutter pub get
flutter run
```

Optional defines (defaults match travelhues-app):

```bash
flutter run \
  --dart-define=API_BASE_URL=https://13.235.93.245.sslip.io \
  --dart-define=SUPABASE_URL=https://qiwhjjeaidwxhlnsmiug.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=your_key
```

### Test accounts

Sign-in pages can show one-tap test accounts (a traveler and/or a creator).
Nothing is committed: copy `test_logins.example.json` to `test_logins.json`
(git-ignored), fill in the accounts, and run:

```bash
flutter run --dart-define-from-file=test_logins.json
```

Builds without those values show no test buttons. "Continue as guest" is always
on the traveler sign-in page.

### Android APK from GitHub

The **Android APK** workflow (`.github/workflows/android-apk.yml`) analyzes,
tests and builds a release APK on each push to `main` or a `claude/` branch, on
pull requests, and from **Run workflow** in the Actions tab. Download it from
the run's **Artifacts** section. To include the test-account buttons, add the
repository secrets `TEST_TRAVELER_EMAIL`, `TEST_TRAVELER_PASSWORD`,
`TEST_CREATOR_EMAIL` and `TEST_CREATOR_PASSWORD`. The APK is signed with debug
keys, so it installs by side-loading but is not ready for the Play Store.

## Roles

| Role | Home | Bottom nav |
|------|------|------------|
| traveler / guest | Explore `/` | Explore · Search · Hues · My plans · Profile |
| tcc | Storefront `/storefront` | Home · Stories · Create · Storefront · Profile |
| admin | `/admin` | (admin stub; profile still available) |

Auth: `POST /auth/login|signup` with Bearer session in secure storage (`th_access`, `th_role`, …).

## Layout

```
lib/
  core/       # env, theme, api, session, router
  features/   # auth, explore, stories, hues, account, …
  shared/     # models, repositories, placeholders
```
