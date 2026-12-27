# travelhues-mapp overview

The Travelhues app, Android first: travellers plan a trip with Niya (our AI), by themselves or from a creator's trip, keep their bookings in it, and use it on the way. Creators build trips and run their page. Everyone signs in first. The website has no signed-in features; admins use their own website.

What each build added and what was seen on a phone: [releases.md](releases.md).

## Run

```bash
export PATH="$HOME/development/flutter/bin:$PATH"
flutter pub get
flutter run
```

The API address is `https://api.travelhues.in` unless `API_BASE_URL` (dart-define) says otherwise.

## Code map

| Area | Path |
|------|------|
| Entrypoint | `lib/main.dart`, `lib/app.dart` |
| Env / theme / session / router | `lib/core/` |
| Features | `lib/features/` |
| Models + API repo | `lib/shared/` |
| Trip planner (traveler tabs, plans, templates) | `lib/features/planner/`, see [concepts/planner-screens.md](concepts/planner-screens.md) |
| Discover and search | `lib/features/discover/` |
| Place, country and state pages, Explore India | `lib/features/places/`, `lib/features/india/` |
| Reels to places, saved places | `lib/features/reels/` |
| Sign-in, tour, welcome questions, account | `lib/features/auth/`, `intro/`, `onboarding/`, `account/` |
| Calls, DMs and requests | `lib/features/orders/` |
| Notifications | `lib/features/notifications/` |
| Creator studio (home, trips, build, group trips, shop, earn) | `lib/features/creator_studio/` |
| Older screens: stories, finds, videos, notebooks with travellers and expenses | `lib/features/stories/`, `studio/`, `hues/`, `trips/`, `plans/` |
| Design kit and stock art | `lib/shared/hue/`, `assets/stock/` |

## Related

- [ecosystem.md](ecosystem.md)
- [concepts/domain-glossary.md](concepts/domain-glossary.md)
- [parity-backlog.md](parity-backlog.md)
