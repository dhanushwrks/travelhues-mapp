# travelhues-mapp overview

Flutter mobile client mirroring **travelhues-app**: stories, hues, plans, storefront/studio (TCC), and admin stubs — role-conditional navigation.

## Run

```bash
export PATH="$HOME/development/flutter/bin:$PATH"
flutter pub get
flutter run
```

API base defaults to the same host as the web app (`API_BASE_URL` dart-define).

## Code map

| Area | Path |
|------|------|
| Entrypoint | `lib/main.dart`, `lib/app.dart` |
| Env / theme / session / router | `lib/core/` |
| Features | `lib/features/` |
| Models + API repo | `lib/shared/` |
| Trip collaboration (travellers, reservations, expenses) | `lib/features/trips/`, routes under `/plans/:slug/*` |
| Trip planner (traveler tabs, plans, templates) | `lib/features/planner/`, see [concepts/planner-screens.md](concepts/planner-screens.md) |
| Creator studio (home, trips, build, group trips, shop, earn) | `lib/features/creator_studio/` |
| Design kit and stock art | `lib/shared/hue/`, `assets/stock/` |

## Related

- [ecosystem.md](ecosystem.md)
- [concepts/domain-glossary.md](concepts/domain-glossary.md)
- [parity-backlog.md](parity-backlog.md)
