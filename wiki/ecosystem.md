# TravelHues ecosystem

Five repositories share product vocabulary and API contracts.

| Repo | Role | Default local |
|------|------|----------------|
| `travelhues-mapp` | The product: Flutter app for travellers and creators, Android first | `flutter run` |
| `travelhues-api` | The one backend: NestJS API + Supabase | `npm run start:dev` → port **4000** |
| `travelhues-admin` | Admin website, admin.travelhues.in | `npm run dev -- --port 3002` |
| `travelhues-app` | Public website app.travelhues.in: trips, places, creators, joining by invite. No sign-in | `npm run dev` → port **3000** |
| `travelhues-landingpage` | travelhues.in: landing page, waitlist, privacy, terms. No wiki of its own | `node build.mjs` |

## Integration

- Mapp calls the API via `API_BASE_URL` (default `https://api.travelhues.in`).
- Session: secure storage keys `th_access`, `th_role`, `th_username`, `th_name`; requests send `Authorization: Bearer`.
- Everyone signs in first. Creators sign in with `intent: tcc`; the team uses the admin website.
- Content schema: `travelhues-api/supabase/migrations/`.
