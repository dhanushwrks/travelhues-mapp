# TravelHues ecosystem

Four repositories share product vocabulary and API contracts.

| Repo | Role | Default local |
|------|------|----------------|
| `travelhues-app` | Consumer/creator Next.js PWA | `npm run dev` → `:3000` |
| `travelhues-mapp` | Flutter traveler + creator + admin mobile | `flutter run` |
| `travelhues-api` | NestJS API + Supabase content | `npm run start:dev` → `:4000` |
| `travelhues-admin` | Story/settings admin desk | `npm run dev -- --port 3002` |

## Integration

- Mapp calls the API via `API_BASE_URL` (default matches web `NEXT_PUBLIC_API_URL`).
- Session: secure storage keys `th_access`, `th_role`, `th_username`, `th_name`; requests send `Authorization: Bearer`.
- Admin routes still expect API admin auth; creator flows use `intent: tcc` login.
- Content schema: `travelhues-api/supabase/migrations/`.
