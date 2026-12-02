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
