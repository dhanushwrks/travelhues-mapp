# Parity backlog (Phase 5+)

Shipped: Flutter scaffold, role shells (cross-fading tabs, selected-state icons), auth (email + Google), Explore, story detail, Hues, Account, Search, Deals, Destinations, Creators, **My plans** list/desk, **itinerary planner** (Timeline/Map), and — added in this pass:

- **Creator onboarding** — `/join` waitlist (8 steps, last two optional) → request received → admin accepts → `/join/:token` invite redemption (4 steps: account, name and handle, country and birthday, main channel) → guided setup at `/creator/setup`. Paste-an-invite dialog on creator login; `travelhues://open/join/<token>` deep link.
- **Traveler onboarding** — signup → `/welcome` (interests + home airport).
- **Public creator profile** `/u/:username`, creator **Storefront** tab (own profile), **Saved** (`/account/saved`), **Edit profile** (`/account/edit`).
- **Creator shell** — Home (stats + "get your page ready" checklist), Stories (studio), Create hub, **New story** form.
- **Admin desk** `/admin` — waitlist (pending/accepted/declined), accept → creates invite and shows copyable link, invites list with revoke.
- **Google OAuth** — `onAuthStateChange` → `POST /auth/session` (needs `io.supabase.travelhues://login-callback/` in Supabase redirect URLs).
- **Rupees everywhere** — `lib/core/format.dart` (`formatInr`, Indian digit grouping). The API field `avgCostThb` actually holds rupees.
- **Motion system** — `lib/shared/widgets/motion.dart` (staggered `FadeSlideIn`, `Pressable`, shimmer skeletons, shake-on-error, success badge, confetti, ambient backdrop).

- **Studio (creator) and trips (traveler)** — shared `StoryDeskScreen` / forms (`lib/features/studio`): create/edit story (cover upload, map pin), add/edit finds (photos, packed tips/booking/reference, ₹ price, archive), plan builder (days, reorderable blocks, stop picker), blogs, archive/restore. Traveler trips reuse the same screens at `/plans/:slug`.
- **Shorts** — `/studio/short`: ≤8 MB upload or direct link, tied to a story / plan / find.
- **Purchases** — public story detail shows locked finds/plans/blogs with ₹ price; `showPurchaseSheet` records the purchase (no payment, same as web); blog reader and itinerary lock gate.
- **Trip setup** — `/plans/new` walks destination, a purchased or free itinerary (or scratch), dates, getting there, and friends. `POST /trips/:slug/apply-itinerary` clones the plan into the traveller's private trip. Resume from My plans when setup is still open. The web app does not have this.

- **Intro tour** — `/intro` (`lib/features/intro/`): five slides (plan with creators, everything in one place, travel together and split costs, trip assistant, step-by-step day). One dashed route line runs under the pager and acts as the progress indicator. Shown once, only to signed-out first-timers landing on `/` (`shouldShowIntro`); deep links, sign-in and creator invites are never interrupted. Replay from Profile and My plans. Slide 4 (assistant) and slide 5 (reminders) carry a "Coming soon" tag controlled by `IntroFlags` in `intro_content.dart` — flip the flag when the feature ships.

- **First run and sign-in** — the intro ends on "Get started", which opens the traveler sign-in page (email and password, Continue with Google, Continue as creator, Continue as guest) with Home behind it; Skip on a first run does the same. Optional one-tap test accounts come from `--dart-define-from-file=test_logins.json` (`TEST_TRAVELER_*`, `TEST_CREATOR_*`); nothing is committed.
- **Trip setup from a destination** — a story's "Plan a trip to <place>" opens `/plans/new?story=<slug>` with that place picked and asks "Where in <country>?"; Explore with a country chosen offers `/plans/new?country=<code>`, which limits the search to that country. Choosing "Plan it myself" ends setup in the itinerary builder (`/plans/:slug/plans/new?days=N`, the port of web `plan-form.tsx`), which can add a new find from its stop picker.
- **Create itinerary builder** — `lib/features/studio/plan_form_screen.dart` follows web `plan-form.tsx` and `plan-schedule.tsx`: name and about, reservation suggestions (trips too), day tabs with title (150 characters) and brief, each day's schedule of notes and finds with drag to reorder and "Add item here?", and a "Getting there" sheet between finds with a mode grid, Maps time and distance, cost and notes. Reordering keeps a leg's mode, cost and notes and estimates the time again, as on web. Saving asks first; a new trip itinerary opens straight after. Creators' story plans use the same page.
- **Plan it myself** — skipping or not picking a creator or Travelhues itinerary in trip setup ends in the builder, and so does finishing a resumed trip that still has no itinerary.
- **Places in each country** — Explore shows a second moving row of places under the country bubbles (all open countries, or just the chosen one): the well-known list in `lib/features/trips/country_places.dart` (Bali and Jakarta, Bangkok and Phuket, Singapore City and Sentosa) plus story destinations. A tap opens `/plans/new?country=<code>&place=<name>&lat=..&lng=..` with that place picked under "Where in <country>?". Add a row to `popularPlaces` to list another place.

- **Creator profile and account** — `EditProfileScreen` matches web: username change with live availability check, date of birth, up to five social links, intro video (≤ 8 MB, add / replace / remove). `/account/settings` (`AccountSettingsScreen`): hide profile (creators), set or change password, disable, delete. The creator Profile tab is now `CreatorAccountScreen` (no Saved / Flight deals rows).
- **Story highlight** — story desk card backed by the newest hue linked to the story (same rule as API `highlightForStory`); replace posts a short with the story preselected, remove deletes that hue. The web form's highlight input is a mock.
- **Plan reservations and commute details** — the plan builder edits itinerary-level reservation suggestions (`plan_reservations.dart`) and per-stop commute cost and notes. Trip plans still pass their cloned reservations through untouched.

- **Google Maps** — maps and the pin picker use `google_maps_flutter`; place search and routing go through the API (`/maps/places`, `/maps/route`), live since 2026-12-13. The plan builder has "Estimate from Maps" (from the previous stop on the same day; unlike web it does not re-estimate after reordering). Maps SDK keys: `GOOGLE_MAPS_ANDROID_KEY` (Gradle property or env), `GOOGLE_MAPS_IOS_KEY` in the untracked `ios/Flutter/MapsKeys.xcconfig`, and the script tag in `web/index.html`; all fall back to the key shared with web. No map on macOS.

## Next

0. **Intro follow-ups** — local reminders from itinerary commute times (then drop the slide 5 tag), AI booking import / trip assistant (needs an LLM endpoint), per-trip packing list, offline reservations. Copying a creator plan into a trip, and an invite link with an editor or viewer role, shipped on the Flutter app.

1. **Trip collaboration notes** — Trip-level reservations (flight, bus, train, drive, stay, event, with files), travellers, inbox, vault, chat, and shared expenses are done in `lib/features/trips`; the web app does not have them yet. Android accepts a shared text link, and the iOS Share Extension target opens the app with that link. The extension uses the app group `group.com.travelhues.travelhuesMapp`, which must be enabled on the Apple developer account before an iOS share can be signed. Chat registers this install for push; delivery starts when a Firebase token is sent to `POST /me/devices`.
2. **Post** — omitted: the web Post flow is a local-only mock with no API.
3. **Admin analytics / settings / manage** against `/admin/*` (waitlist + invites are done).
4. **Guest hues limits** — persist guest shorts count like web cookie.
5. **Handle availability pre-signup** — `/usernames/:u/available` currently requires auth.
6. **Creator follow-ups** — push when a DM or call is booked (no sender in the API yet), group trip sign-up screen for travelers, payout details.
7. **Polish** — splash, HLS-tuned playback, place search in the pin picker.
