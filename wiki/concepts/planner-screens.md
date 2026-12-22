---
title: Planner and creator studio screens
tags: [flutter, planner, studio, navigation]
sources: [Design canvas "TravelHues traveler and creator app mock", rounds 5 and 6]
updated: 2026-12-21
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
| `/trips/new` → `browse` / `ai` / `self` | Five questions, then the three ways to plan. Answers live in `newTripProvider` so they survive sign-in |
| `/trips/plan/:id` | Workspace: map of the day (Google map with pins and the road route when items have places, else a drawing), day tabs, nights stepper, items with Book (three quotes, or "I already booked it" which opens the item sheet), add sheet (Google place search for the day's stop, saved reels, stays, activities, food, commute, note), partner picks. Tapping an item opens its sheet (`plan_extras.dart`): Open in Google Maps, booking status, tickets and vouchers (attach PDF / pictures, open by signed link, remove), booking code and notes. Bookings tab; Before you go tab with the entry header (headline, passport, checked date, official sources) and the checklist (tap for steps and links, dates from the trip's first day) |
| `/t/:id` | Template detail with locked days and the mock UPI unlock sheet |
| `/help` | Canned answers from saved trips, creators to ask, community placeholder |
| `/me` | Stats and account rows, become a creator |

## Creator screens (`lib/features/creator_studio/`)

| Path | Screen |
|------|--------|
| `/storefront` | Earnings card, stats, quick actions, "needs you" to-dos |
| `/creator/inbox` | DMs / calls / custom plan orders with a reply thread (commerce `/me/creator/orders`) |
| `/creator/trips`, `/creator/trips/:id` | Itineraries and group trips; trip detail with price, links, publish |
| `/creator/build` | Basics → stays (partner A / B / own link) → days (catalog, reels, tips) → price and publish |
| `/creator/group`, `/creator/groups/:id` | Group trip form; manage seats, money and people |
| `/creator/shop` | Storefront section order, featured trip, reel links; marketplace products, boost, brand offers |
| `/creator/earn` | Earnings by source |

## Thailand first

Thailand is the first destination preset. Visa and entry rules come from the API ([entry-rules.md](../../../travelhues-api/wiki/concepts/entry-rules.md)); the app shows the date they were checked and links only to official sites.

## Honest labels

Partner prices, deals, brand offers, unlock payments and boosts are sample or mock data in the API; the screens say so ("Sample offers", "test payment"). The Help tab's AI answers are canned, not a model.

## Tests

`test/planner_screens_test.dart` renders the plan workspace, the Before you go checklist with steps and the item sheet with a ticket, template detail, studio home, build wizard and shop with fake repositories.
