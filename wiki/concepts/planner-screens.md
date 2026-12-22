---
title: Planner and creator studio screens
tags: [flutter, planner, studio, navigation]
sources: [Design canvas "TravelHues traveler and creator app mock", rounds 5 and 6]
updated: 2026-12-22
---

# Planner and creator studio screens

Built from the round 5 and 6 design mock. API contracts: `travelhues-api/wiki/concepts/trip-planner.md`.

## Look

`lib/shared/hue/hue_kit.dart` holds the design's kit: cream ground `#F6F3EE`, ink `#191613`, green `#1F3D35`, peach `#F4B183`, Fraunces for headings and Plus Jakarta Sans for text (via `google_fonts`), white 22 px cards, pill chips (44 px tall), sand segmented controls, kind marks (FLY, STAY, DO, EAT, SEE, GO…), sheets and toasts. `StockArt` draws the bundled illustrations in `assets/stock/*.svg` (krabi, bangkok, bali, japan, halong, lagoon, georgia, dunes, tea, korea; p1–p3 are avatars) with `flutter_svg`; any other value is treated as a media URL.

## Tabs

| Role | Tabs (path) |
|------|-------------|
| Traveler | Home `/`, Discover `/discover`, Trips `/trips`, Help `/help`, Me `/me` |
| Creator (`tcc`) | Home `/storefront`, Trips `/creator/trips`, Create `/creator/create`, Shop `/creator/shop`, Earn `/creator/earn` |

Earlier tab screens stay reachable inside the new branches: `/explore`, `/search`, `/hues` (Discover), `/plans` (Trips), `/account` (Me); `/creator-account` (creator Home), `/studio` and `/storefront/new` (Create), `/storefront/profile` (Shop). `/creator/*` needs a creator session; travelers are sent home.

## Traveler screens (`lib/features/planner/`)

| Path | Screen |
|------|--------|
| `/welcome` | First run for travelers: interests, passport country (sets `country`, used for visa rules), home airport; then "Plan a Thailand trip" (`/trips/new?to=Thailand`) |
| `/` | Next-trip hero with booking progress, quick actions (plan, visa and entry sheet from `GET /planner/entry` (Thailand when no trip yet), bookings, ask a creator), creator and TravelHues trip rails, sample partner deals, creators to follow |
| `/discover` | Search, source segment, mood chips, trip cards |
| `/trips` | Plans with progress; plan a new trip |
| `/trips/new` → `browse` / `ai` / `self` | Place, areas (tapped in visit order), dates (specific or flexible), people (counters only for Friends and Family), style, then the three ways to plan. Answers live in `newTripProvider` so they survive sign-in |
| `/trips/new/ai` | `ai_plan_screen.dart`: write what the trip should be, get a day-by-day draft, ask for changes, save. Says so when the agent is down and the standard plan is shown |
| `/trips/new/self` | `self_plan_screen.dart`: "Have you booked your flights?" and "Are your stays booked?", each with Yes, booked / Not yet and "Skip for now" above Next, then empty dated or numbered days. State lives in `selfPlanProvider` |
| `/trips/plan/:id` | Workspace: map of the day (Google map with pins and the road route when items have places, else a drawing), day tabs, nights stepper, items with Book (three quotes, or "I already booked it" which opens the item sheet), quick buttons under each day (Place, Text, Get around, Ideas), a prompt when a night has no stay, partner picks. The menu holds "Places and nights" and, for flexible trips, "Set dates". Tapping an item opens its sheet (`plan_extras.dart`): Open in Google Maps, booking status, tickets and vouchers (attach PDF / pictures, open by signed link, remove), booking code and notes. The item sheet also changes day and time and removes the item. Bookings tab lists what is still to sort; Before you go tab with the entry header (headline, passport, checked date, official sources) and the checklist (tap for steps and links, dates from the trip's first day) |
| `/t/:id` | Template detail with locked days and the mock UPI unlock sheet |
| `/help` | Canned answers from saved trips, creators to ask, community placeholder |
| `/me` | Stats and account rows, become a creator |

## Creator screens (`lib/features/creator_studio/`)

| Path | Screen |
|------|--------|
| `/creator/setup` | Guided setup, every step can be skipped and saves on its own: photo and bio, services, call hours (only with calls on), promo item, first trip, go live. `?step=` opens one step |
| `/storefront` | Setup progress until finished, earnings card, stats, quick actions, "needs you" to-dos, links to services, hours and profile |
| `/creator/services`, `/creator/hours` | Prices, reply times and the "Take bookings" switch; weekly hours and time off |
| `/creator/inbox` | DMs / calls / custom plan orders (commerce `/me/creator/orders`); a row opens `/orders/:id` |
| `/creator/trips`, `/creator/trips/:id` | Itineraries and group trips; trip detail with price, links, publish |
| `/creator/build` | Basics → stays (partner A / B / own link) → days (catalog, reels, tips) → price and publish |
| `/creator/group`, `/creator/groups/:id` | Group trip form; manage seats, money and people |
| `/creator/shop` | Storefront section order, featured trip, reel links; promo items (add, edit, hide), sample brand offers. Boost shows only when payments are open |
| `/creator/earn` | Earnings by source |

## Bookings (`lib/features/orders/`)

`/orders` lists a traveler's calls and DMs; `/orders/:id` is one page for both sides (question or time, thread, meeting link, deliver, decline and refund, mark done). Travelers book from the shelves on `/u/:username` (`CreatorShelves`). When the API says `paymentsOpen: false` the pay button is off and reads "Booking opens soon"; when open it is a test payment.

## Thailand first

Thailand is the first destination preset. Visa and entry rules come from the API ([entry-rules.md](../../../travelhues-api/wiki/concepts/entry-rules.md)); the app shows the date they were checked and links only to official sites.

## Honest labels

Flight fares and stays in `travel_booking.dart` are samples with links to live Skyscanner and Booking.com searches. Partner prices, deals, brand offers, unlock payments and boosts are sample or mock data in the API; the screens say so ("Sample offers", "test payment"). The Help tab's AI answers are canned, not a model.

## Tests

`test/new_trip_test.dart` covers the questions, the AI plan and planning it yourself. `test/planner_screens_test.dart` renders the plan workspace, the Before you go checklist with steps and the item sheet with a ticket, template detail, studio home, build wizard and shop with fake repositories. `test/creator_setup_test.dart` covers setup, hours, answering a DM and the public shelves.
