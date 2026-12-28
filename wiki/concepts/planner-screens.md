---
title: Planner and creator studio screens
tags: [flutter, planner, studio, navigation]
sources: [Design canvas "TravelHues traveler and creator app mock", rounds 5 and 6]
updated: 2026-12-28
---

# Planner and creator studio screens

Built from the round 5 and 6 design mock. API contracts: `travelhues-api/wiki/concepts/trip-planner.md`.

## Look

`lib/shared/hue/hue_kit.dart` holds the kit. It follows the website's landing page (`globals.css` in travelhues-app): ground `#F4F7F6`, ink `#12232A`, muted `#4A6168`, lines `#C9D8DB`, Sora for everything (via `google_fonts`), white 22 px cards with an outline, pill buttons and chips (44 px tall). Red `Hue.brand` `#E12E2F` is for buttons and what is chosen; `Hue.link`, slightly deeper, is for small words and icons you can tap. Green only means done or good. Segmented controls, kind marks (FLY, STAY, DO, EAT, SEE, GO…), sheets and toasts are in the same file. `HueWordmark` and `HueLogo` are the real red Travelhues logo from `assets/brand/`. `StockArt` draws the bundled illustrations in `assets/stock/*.svg` (krabi, bangkok, bali, japan, halong, lagoon, georgia, dunes, tea, korea, malaysia; p1–p3 are avatars) with `flutter_svg`; any other value is treated as a media URL.

## Tabs

| Role | Tabs (path) |
|------|-------------|
| Traveler | Home `/`, Discover `/discover`, **Plan** (opens a sheet), Trips `/trips`, Me `/me`. Help is a page, `/help` |
| Creator (`tcc`) | Home `/storefront`, Inbox `/creator/inbox`, Create `/creator/create`, Trips `/creator/trips`, Shop `/creator/shop`. The old web app still has Earn as a tab and no Inbox; here `/creator/earn` opens from Home |

**Everyone signs in first**, on one page for all: there is no guest mode. A creator account has two sides, travelling and creating. Sign-in always opens the traveller side; `SwitchSide` on Me and on the creator's Profile changes it (`SessionController.openSide`), and the phone remembers the side. `Session.role` is the side that is open, `Session.isCreator` says whether there is another. A link to a creator tab opens the creator side by itself. `openToAll` in `router.dart` lists the only pages that open without an account (`/intro`, `/login*`, `/signup`, `/join*`); any other address leads to `signInPage`, which picks the sign-in page (or the team's) and comes back to that address after. `main.dart` waits for the saved session (3 seconds at most) so Home never flashes first.

Earlier tab screens stay reachable inside the new branches: `/hues` (Discover; `/explore` and `/search` now lead to `/discover`), `/plans` (Trips); `/creator-account` (creator Home), `/studio` and `/storefront/new` (Create), `/storefront/profile` (Shop). `/creator/*` needs a creator session; travelers are sent home.

## Traveler screens (`lib/features/planner/`)

| Path | Screen |
|------|--------|
| `/intro` | First-run tour (`lib/features/intro/`): five slides, each a bundled scene with a small animated piece of the app over it (`intro_mocks.dart`). Show only what the app does today. Shown once per phone, before signing in; ends in Create account or I have an account; "Sign in" at the top goes straight to `/login`. Opened again from inside the app it says Close |
| `/welcome` | First questions for a new traveler, only those not answered yet: passport (search any country, with India, Nepal and United States as tags under it; what was found by search shows in the field, so the tags stay three; sets `country`, used for visa rules), home city (`HomePicker`; sets `homeCity` and `homeAirport`), interests, countries visited (`countriesTraveled`, only for them). "Skip for now" saves nothing, so nobody is taken for Indian. Then a first step: plan with Niya, join a trip, ready-made trips. Every traveler sign-in goes past `/welcome?new=1&next=<page>`, which sends anyone who already has a `country` on to that page or Home; a friend's trip, an invite or a booking being kept comes first (`landingAfterLogin`). `FinishSetupCard` on Home names what is still missing until it is put away |
| `/` | `home_screen.dart`. With a trip: the hero and "Get ready" (what is still to book or prepare; checks tick off in place, with Undo). Without one: `HomeStart` (`home_start.dart`): the season cards (`GET /planner/seasons`) as large pictures that change by themselves every 5 seconds, round and round, and can be swiped (they wait while touched, while someone types and when out of sight, and stay still when the phone asks for less motion), with `TripLine` over the lower edge to type or say a trip (`/trips/new?wish=`). The line suggests what the picture shows ("8 days in Japan"); with nothing typed, its arrow and the picture both open `/trips/new?to=&from=&until=&budget=` with it all filled in. When the season cards do not load there is only the line. Then four ways on in one card (Bookings or Ready-made, Visa & entry, Saved, Ask Niya; not New trip or Me, which the bar below has), the season cards for someone with a trip (`season_cards.dart`), the best places of the coming months, one month at a time (`month_guides_rail.dart`, `GET /planner/month-guides`; a tap opens `/place/:id?month=` when the card has a `page`, else `/best/:id`), mood buttons over a swipeable deck of trips, creators' trip videos (`trip_reels.dart`, below), things to do (`GET /planner/activities`, booked on Klook or GetYourGuide or added to the next trip), destinations, Thai, Indonesian or Malay phrases to flip, creators, creators' trips side by side, then `home_destinations.dart`: what a trip costs in each country at Budget, Comfort or Luxury (a tap opens `/trips/new?to=&budget=`), and visa-free countries, shown only for an Indian or unset passport country; a tap says what to carry and links the official page. "Where to?" leaves out the visa-free ones then. Say that costs are our rough guide. The page title scrolls away. No sample deals |
| `/place/:id`, `/country/:id`, `/state/:id` | `lib/features/places/place_page_screen.dart`: a page about a place, a country or a state of India (`GuideKind`). A live map lies behind a sheet, with one coloured dot for each spot and no names on it. A tap on a dot, or on the round button, opens the map: chips choose the kinds, and cards along the bottom move the map (`spot_map.dart`). On the sheet every list is a row of photo cards to swipe (`CardRail`, `PhotoCard` in `place_parts.dart`). A place has six tabs, a state five: overview, places, food, festivals and arts, history. "Ask Niya" stays at the bottom (`ask_place_sheet.dart`, counts toward the AI allowance). `?month=` opens that month. "Where to?" on Home opens a country's page when it has one, else a new trip. A place we did not look into has fewer parts and says so. Each line names its source (`guide_parts.dart`). **From a trip**: the name over the days of a stop (`StopHead` in `place_for_trip.dart`) is also the way to its page, with a photo and "Explore" ("Explore Bali" over Ubud). It opens the page with `?trip=&day=&town=`. One place for each job: the stop is where someone reads, Add is where things go onto a day. So the best sights and places to eat of the page are also in Add, under Things to do and Food (`BestHere`), for the day picked there, and say "On day 2" once they are in the trip. Creators see the same six tiles as travellers, and their own two under "Extras, if you like". `ForTrip` carries that through the page and the pages it opens: sights, food, activities and nearby cards then go onto a day of that trip, "Plan a trip here" is hidden, and other hotels are not shown when the nights there are booked. A place without a page of its own opens its island (Ubud opens Bali) or its country; notes that are for the whole country say so |
| `/best/:id` | Old links to a place of the month: goes to `/place/:id?month=` |
| `/india` | `lib/features/india/india_screen.dart`: tap a state on the map, places near you, then the states by region |
| `/watch`, `/pro` | Creators' videos full screen; what Pro gives. See the sections below |
| `/discover` | `lib/features/discover/`: one search over states, countries, towns, sights in India, trips and creators, and three tabs. Places: creators' videos (`WatchBlock`), Explore India by region (`StateCard`, "On the map" opens `/india`), near you, best places by month, countries, and towns by country (`GET /planner/guide/places`). Trips: mood, by anyone, creators or TravelHues, short videos. Creators: `CreatorCard`. Links: `?tab=Trips`, `?source=Creators`, `?country=`, `?q=` |
| `/trips` | Plans with progress, then "Past trips" with the latest first and no progress; plan a new trip, or add a past one (`/trips/new?past=1`). `myPlansProvider` puts past trips last, so the first of the list is one to plan whenever there is one |
| `/trips/new` | One page. Say the trip in a sentence (`POST /planner/wish` fills the answers) or open Where, When, Getting there, Who, Style. Getting there (`getting_there.dart`) is optional: the town they start from (filled from the home airport), how they go (Flight, Train, Bus, Drive, Taxi; only inside India, from `modes` of `GET /planner/areas`) and the part of the day they arrive and leave. It opens by itself once, after the dates. "Plan it with AI" reads an unread sentence first, so typing it is enough. "Start with empty days" saves at once. Ready-made trips are linked below. Answers live in `newTripProvider` so they survive sign-in and browsing ready-made trips; leaving the page or saving a trip clears them, so a new trip starts empty. A trip they have been on: see "Trips that already happened" |
| `/trips/new/ai` | `ai_plan_screen.dart`: the draft is written right away (one quiet retry when the agent is busy). While Niya writes or changes it, `writing_page.dart` covers the screen: a short playful line ("Packing your luggage") with its own moving picture in a round frame, another every 4 seconds. The pictures (`travel_scenes.dart`, 15 of them, drawn in code) fit any trip and never show its route or places. `playfulLines` picks the lines by how they travel (a plane only for a flight or when not chosen) or for a change to the plan. A line must never sound like a real booking; the small line under it says what Niya is really doing. It says it can take a minute and shows no percentage; with less motion every picture stands still, finished. Day 1 starts with the arrival and the last day ends with the departure; Change shows the other ways with their usual time, and the way home follows the way there. Remove items, tap a change or say one, then "Save this trip". Says so when the standard plan is shown, and why when the day's AI requests are used up (`Draft.stopped`): a guest gets "Sign in and ask Niya", and she writes the plan when they are back. Signing in to save keeps the plan on screen |
| `/trips/plan/:id/packing` | `packing.dart`: your own packing list, seen by nobody else on the trip. Starts from ideas for this trip or the list of an earlier one; type several things with commas in the field at the bottom; one card per group, folded when it was packed before, with + to add to it and its ideas as chips; tap to tick, swipe to remove with Undo, the dots rename or move; "Hide packed"; "Untick all for the way home" when all is packed. `PackingCard` opens it from the overview and Before you go |
| `/trips/plan/:id` | The trip, three tabs. **Plan** opens on the overview (`plan_overview.dart`): cover, one next step (getting there and home: flights abroad, one of five ways inside India; then each stay, then move; `plan_steps.dart`), bookings and checklist progress, route, map and every day in one line. The day strip starts with "Overview"; a day opens all days in one scroll under a map that stays in place and follows the day you scroll to (it can be hidden), nights stepper per place, drag to reorder or into another day, swipe to remove with Undo. **Bookings**: everything booked with tap-to-copy codes and tickets, then what is still to sort. **Before you go**: see below. The bottom bar holds the assistant and "+". `?day=` opens a day (during the trip, today is the default), `?tab=` opens a tab, `?ask=` opens the assistant with a question. Shared trips refresh every 30 seconds; viewers cannot change anything |
| `/trips/plan/:id/view` | `itinerary_view.dart`: the trip to read, like an itinerary page on the website. Day chips and the map stay at the top; the overview has Dates, Places and People to set (`plan_edits.dart`), then a line per day; a day has numbered stops, how to get to the next one, notes, Book now, tonight's stay and the next day. Swipe between days. A pin and its stop light up together. "Edit day N" opens the same day in the plan and back. `?day=` opens a day. Opened from the book icon in the plan |
| (sheet) Add a booking | `add_booking_sheet.dart`: upload a ticket or type it. There is no pasting; an email or message shared from another app opens here and is read. Shows what was found, with the day, before saving |
| (sheet) Plan it together | `share_trip_sheet.dart`: "Can edit" or "Can only look", then for the owner the email field (`invite_by_email.dart`), "Share the link" for every other way, the trip code, people, leave. Addresses typed or pasted become chips; a tap on one puts it back in the field. How it went is said in the sheet for each address: those that went out move under the field, those that did not stay as chips to send again. The words come from the server (`POST /plans/:id/invite/email`). Nothing is remembered once the sheet closes |
| (sheet) Trip assistant | `ask_sheet.dart`: answers and proposed changes with checkboxes; applied changes can be undone |
| `/trips/join/:code` | See the invite, then join. Also reached from `travelhues://open/trips/join/CODE` and "Join with a code" in Trips |
| `/trips/add` | A booking shared into the app (text, PDF or picture; files on Android only): choose the trip, then the Add a booking sheet. `MainActivity.kt` checks that Android lets the app read the file before the share plugin sees it, because the plugin crashes on one it cannot open, and drops an old share when the app is reopened from Recents. The plugin also reports the app's own links (invites, the Google sign-in return with its tokens): `isOwnLink` keeps those out |
| `/t/:id` | A creator's trip: day chips, an overview of the days, then a day's stops. No map: creators' trips have no coordinates. "Use this trip" asks when and who (`showMakeYours`) and copies it. Locked days and the mock UPI unlock sheet |
| `/t/:id/notes/:note` | One note of a creator's trip (`TripNoteScreen`), open to everybody |
| `/help` | Canned answers from saved trips, creators to ask, community placeholder |
| (sheet) Activity | `book_with.dart`: an open item shows its partners first (`bookAt` from the API). `openPartner` is the only way out to a partner: it asks `POST /bookings/redirect` for the address and opens it in the in-app browser. Prices are only on their sites. The commission note and "How partner links work" show when a link earns |
| `/me` | `lib/features/account/me_screen.dart`: photo and name (tap to edit), one next step (passport date, then home airport; gone once done), your things (calls and messages, `/account/bought`, saved), how you travel (all saved in place), help. Changing the passport also changes your own row in Travellers and drops its old expiry date |
| `/account/bought` | Creators' trips the person bought or had made for them, from `GET /me/bought-trips` |
| `/account` | Titled Settings, one step behind Me and Profile: email (hidden until tapped), `/account/settings` (password, hide, pause, delete), small print, sign out. `/account/edit` shows the photo (creators: over the cover) and name as others see them, then cards of plain fields; Save rises only when something changed, and a problem is said under its field. `/account/edit` and `/account/saved` share the look; `HueFormTheme` dresses the shared form fields |
| `/account/settings` | Password, hide profile (creators), pause, delete. Delete lists what goes, needs DELETE typed, and shows the server's reason when a paid order is unfinished |
| `/how` | How Travelhues works, in the app's own look. `/intro` is only the first-run tour |
| `/creator-account` | Titled Profile, from the person button on a creator's Home: edit card, one note (hidden page, or what the page lacks), see and share the page, services, call hours, passport |
| `/u/:username` | Public page: header card (`creator_profile_screen.dart`: face, social marks beside it, name, "From India", words, "How Nila explores" with an icon for each interest), then `creator_travels.dart`: "Been to 6 countries", a flag each side by side, those with a trip first. A tap on one shows the trips there, our page about the country and "Plan a trip". Then `CreatorShelves` in the creator's order: the featured trip as one large picture, "Trips by Nila" as a row of cards with "See all", services and the rest; then stories. Empty parts are left out, but on their own page a creator can fill them in there (`travel_picks.dart`; the countries of their trips are ticked for them to confirm). Same page for the creator's own Shop tab |
| `/login`, `/login/*`, `/signup`, `/join` | The sign-in pages sit in the middle of the screen under the logo (`CenteredPage`). `/login` is for travellers and creators alike; `/login/user` and `/login/tcc` are old addresses that lead to it. The team signs in on the admin website, or at `/login/admin`, which nothing links to. The rest: `HuePage`, or `OnboardingFrame` for the step by step ones. Travellers and creators get Google first, and Facebook as soon as it is on in Supabase (`social_sign_in.dart` asks `/auth/v1/settings`). Instagram has no sign-in for people any more: they use the Facebook account behind it. Without the ticked box, one sheet asks for the Terms. Creator invites open from the link in the email, not here; someone signed in accepts one on the account they have, without a password |

## Several countries, going back, nights on the way

- **Where** (`where_picker.dart`): more than one country, and a place can be added again. Order, nights, "Overnight" and day trips are set in `route_list.dart`, the same list as "Places and nights" in a trip (`trip_route.dart` holds the rules). The first place always has a night. The tags of the places only say what is chosen: a tick, and "Seoul, twice" for a place they come back to. No numbers there; the order is only in "Your route" below, where it can be changed.
- **Getting there** has "I travel overnight". Day 1 is then the evening they leave home and reads "Home" everywhere, also in day pickers.
- Nights said in a sentence make the number of days when none was said.
- **In a trip** (`on_the_way.dart`): `NightOnTheWay` in place of tonight's stay, `MorningArrivals` on the next day, and `NudgeCard` on the overview for a question from the API (`nudges`).
- **Before you go** is grouped by country after the lines for the whole trip.
- A country without a place keeps its nights; Niya picks the town. A place named like its country shows once.
- The map names a place once, also when the trip comes back to it.

## The itinerary parts

`day_strip.dart` (Overview and day chips) and `day_parts.dart` (day head, numbered stop, tonight, next day) are shared by the itinerary, the plan and creators' trips. `plan_map.dart` gives the points: day 0 is the places of the trip, named and numbered by the day you get there; a day is its pinned items, numbered as in the list. `RouteMap` draws the way in red by road and as a blue curve by train, ferry, flight or on foot (`byRoad`). The map is flat: the app's Google map has no 3D like the website's.

## Explore India and where someone is

`lib/features/india/`: Home has a row of state cards (`ExploreIndia`), each with the outline of the state filled with a photo of its culture. The outlines are in `assets/india/states.json` (OpenStreetMap, credited on `/india`; see the README there). Not an official map of India, and the screen says so.

`lib/shared/where.dart` is the only place that asks for the location, always after a tap on something that needs it: "See what is near you", "Use my location" where a trip starts, or the switch in account settings. It asks for the rough location while the app is open. The position stays in memory on the phone and is compared there with the outlines, 92 towns and the places of all states; it never goes to our server. A refusal changes nothing else. After a yes, their state comes first, "Trips from Kochi" shows places within 500 km (straight line, and says so), and a trip starts from their town. In tests, replace `locatorProvider`, and `indiaMapProvider` because reading the asset twice stalls a test.

## Notifications (`lib/features/notifications/`)

The bell on Home (signed in) and in the studio opens `/notifications`: what others did on shared trips, orders, found bookings, reels and dates that come close, by day. Events and routes: `travelhues-api/wiki/concepts/notifications.md`.

- `inboxProvider` looks again when the app comes back and every two minutes while it is open.
- `Seen(topic: 'trip:<id>')` in `router.dart` reads what the inbox says about a page when that page opens. A shared trip or a reel that is open keeps doing it (`seen(…, live: true)`).
- A line opens only pages listed in `_pages` (`notifications.dart`). Add a path there when the server starts to use it.
- In the studio the bell is for notifications; people who wait are counted on the Inbox tab.

## Creator screens (`lib/features/creator_studio/`)

| Path | Screen |
|------|--------|
| `/creator/setup` | Guided setup, every step can be skipped and saves on its own: photo, bio, countries and interests, services, call hours (only with calls on), promo item, first trip, go live. `?step=` opens one step |
| `/storefront` | "Needs you": up to three people who wait, the closest deadline on top. Then what was earned (opens `/creator/earn`), views, own drafts and group trips, and the page itself. The setup card is first only while the page is not live |
| `/creator/services`, `/creator/hours` | Prices, reply times and the "Take bookings" switch; weekly hours and time off |
| `/creator/inbox` | `studio_inbox.dart`: everyone who booked, in one list with All, DMs, Calls and Plans (`?tab=Requests` still opens Plans). `OrderSections` puts who needs an answer first. A row opens `/orders/:id` |
| `/creator/trips`, `/creator/trips/:id` | Itineraries and group trips; trip detail with price, links, publish |
| `/creator/build`, `/creator/build/ai` | The travellers' questions and Niya's draft (`NewTripScreen` and `AiPlanScreen` with `forCreator`): where, how long, who it is for, style. No dates, no way from home. Then the planner, `/trips/plan/:id` |
| `/creator/trips/:id/publish` | `publish_trip_screen.dart`: cover from the trip's own pictures, name, price, free days, who it is for, mood, the trip's videos and notes |
| `/creator/trips/:id/note` | `trip_notes.dart`: write or change a note (`?id=`). Asks before it loses what was written |
| `/creator/promo` | `promo_group_screen.dart`: one group of products, each with name, description, link and photos. `?group=` opens a group, `?item=` puts a single product in one |
| `/creator/group`, `/creator/groups/:id` | Group trip form; manage seats, money and people |
| `/creator/videos` | `studio_videos.dart`: own trip videos with plays and trip opens, whether each is on Home and why not. Add one by uploading (shrunk on the phone to about 540 by 960 and its first minute, `VideoPrep`) or with a public YouTube or Instagram link. `?trip=` picks the trip, `?add=1` opens the form |
| `/creator/shop` | Storefront section order, featured trip, reel links; promo items (add, edit, hide), sample brand offers. Boost shows only when payments are open |
| `/creator/earn` | `studio_earn.dart`: all time, what is on the way, ready and paid out for bookings, then sources with the biggest first and the ones without money apart |

`PlanView.building` is true for a plan a creator builds to publish. The planner then leaves out everything about taking a trip (bookings, checklist, packing, dates, sharing, nudges, "Book now") and has Publish in the bottom bar, "Your reel" and "Things you use" under Add. A new part of the planner has to decide what it does here.

## Bookings (`lib/features/orders/`)

What creators add to a trip: on a place or a stay, `PlaceExtras` has their photos (`PhotoStrip`) and their own booking link; the pencil beside a day names it (`nameDay`). Travellers see it through `creator_extras.dart`: `CreatorPhotos`, `CreatorLinkButton` ("Book on Klook", "Affiliate link: Nila may earn when you book", never our own disclosure) and `TripNotes`, on the trip page and on a plan made from it. A creator's picture goes before Google's on every card (`PlaceAsk.own`), with "Photo by". `test/creator_extras_test.dart` covers it.

A call, a custom plan or a plan review waits for the creator's yes; both sides see how long there is to answer. Priority DMs start at once.

### Live messages

- `orderLiveProvider` (`order_live.dart`) holds one open connection (`GET /me/orders/live`) while a page with orders is open and the app is on screen; the creator side always watches it for the number on Inbox. Events are put into the providers that are there; nothing is asked again.
- A lost line is opened again after 1, 2, 4 ... 30 seconds, and pages are asked again meanwhile. So an older server only means slower messages.
- `orderOutboxProvider` shows a message at once, sends one after the other, and keeps the same id for a retry, so it never arrives twice. A failed one stays with "Not sent. Tap to try again."
- "Seen" and "Writing..." come from `ReadsOrder` and `orderTypingProvider`. Text not sent yet stays while the app runs.

`/orders` lists a traveler's calls and DMs. Its "Ask a creator" opens `/orders/ask`: creators who take a Priority DM (`GET /creators?ask=dm`), with price and answer time, and a button that opens the DM right there. A search also finds the others and says they take no questions; so does a creator's page without services.

A paid Priority DM is a chat (`chat.dart`, `_chat` in `order_screen.dart`): who it is with, a strip with the time left, the messages, and the field. Details, declining and help are behind the three dots. Everything else at `/orders/:id` is one page for both sides (question or time, thread, meeting link, deliver, decline and refund, mark done). Travelers book from the shelves on `/u/:username` (`CreatorShelves`). In a Priority DM the creator can **ask for files** (`order_files.dart`): what they need, in a sheet that says it is not the answer and that the deadline stays. The traveller then gets a card with "Choose files": 5 PDFs or pictures for each ask, 10 MB each, sent one by one as they are (`POST /orders/:id/files`, not base64) with a progress bar. Each file is a message; a tap opens it, and the traveller can remove it. When the API says `paymentsOpen: false` the pay button is off and reads "Booking opens soon"; when open it is a test payment.

## Before you go

`before_you_go.dart`. The list counts only what is needed; money, eSIM and the like sit under "Good to have". The circle ticks a line in place with Undo; the row opens `showCheck`: ways to settle it, partners, "I booked it" for flights and the first stay, what to keep with it, then how to do it. "Mark as done" stays at the bottom. A line that is done because of the trip (`auto`) has nothing to untick, and a passport that runs out too soon cannot be ticked away.

`attachments.dart` is the one place for files and links, used by bookings (`items/ID`) and the list (`checks/KEY`). Only https links.

`travelers.dart`: `/account/travelers`, from Me. Name, passport country, expiry date, and the visas they hold (`visas.dart`; also straight from the visa line of a trip, `TripVisaList`). Never ask for a passport or visa number. `showHueFarDate` has wheels for dates years away.

Rules come from the API ([entry-rules.md](../../../travelhues-api/wiki/concepts/entry-rules.md)); the app shows the date they were checked and links only to official sites. Written rules: `entryCountries`.

Apps for the country have a section of their own (`apps_to_download.dart`), only those in this phone's store. "Get visa support" stands at the top while a visa is still to get.

## Adding to a day

`add_to_day.dart` is the one way in from a card: `addToDay` asks "Which day?" (days in that place first; not asked on a one-day trip), `addStay` asks "Which nights?" and offers only nights without a booked stay; one nobody booked is replaced. 

**The add sheet** (`_addSheet`, first page `add_home.dart`) is the one way to add to a day: the red button, the + of a day and "More" open the same sheet. Which day at the top, then search, six tiles (things to do, food, saved, ideas, get around, note), the stay of that day, and a booking. The arrow in a part goes back to all of them.

**The stay in a day** (`stay_day.dart`; `start`, `end` and `checkOut` come from the server): a day opens with "Start from <stay>" and the way to the first place, or with "Check out of <stay>" on the day they leave for good (after things with an earlier time). The stay itself says "Check-in" and its time. At the end, "Return to <stay>" with the way; Add puts a ride on the plan (`details.back`) whose words follow the hotel, so nobody edits it. The read view shows the same without the buttons.

`between_items.dart` is the row between two stops: the way opens "Getting there" (taxi, tuk tuk, drive, train, bus, walk, as the server sends them; under a taxi or tuk tuk "About ₹60 to ₹75", or what to do where there is no fare, and once below whose fares they are). A ride added to a day keeps its cost in the line under it, and its icon says how they go (`PlanItem.mark`). The + asks first what goes there (`add_between.dart`): a place, a way to get there, a note, back to the stay, or something else. Each opens its own page and adds at that spot.

**Things to do and Food** have a search of their own (`PlaceSearchPanel` with `want`). Ideas show until something is typed. Things to do: the words on GetYourGuide, Klook and Viator (`BookWith`, `compact`), "Put … on day n" to book later, then places from Google. Food: food places from Google only.

**Out, back, out again.** Below a way back to the stay, "Add a place" adds at the end of the day, and the next way starts at the stay. On the last day they can go back for their bags; "Check out" then moves below that (`checkOutAt`).

**One more day.** After the last day, "Add a day" offers one more day there (a night more) or "Travel home overnight" (`setHomeNight`), which adds a day with `homeward`: "Back home". That day has no stay and is never asked about or closed; `plan.lastDay` is the last day of the trip itself, so use it and not `days.length`.

**Leaving after midnight.** `PlanDay.leaves` is a flight, train or night bus before 05:00 on the next day. `LeavesTonight` (`on_the_way.dart`) ends that day in the trip, the itinerary and Today: when it leaves, when to be at the airport, and that no hotel is needed. A hotel they kept shows above it. On a last day with nothing else the day is called "Back home". The ride to the airport goes on the evening before when `dayBefore` is true, and the reminder goes by the clock of the place they leave.

**Names.** A tap on the trip's title or "Rename trip" in its menu (`nameTrip`), and the pencil on every day (`nameDay`).

## Saved for later

`lib/features/reels/wishlist.dart` holds the one list (`keptPlacesProvider`) and the heart (`SaveHeart`). A heart fills at once and empties again if saving fails. Signed out, it opens sign-in and saves after it.

- Hearts are on: stay, activity, food and tour cards (`NearbyRail`, `DealRail`), things to do on Home, the places and trending list of a month guide, stops of creators' trips, and the top of every place page. Not on dishes: a dish is not a place. A new card of a place gets one too.
- `showHueSheet(mark:)` puts it beside Close.
- Trips have a heart too (`saved_trips.dart`: `savedTripsProvider`, `SaveTripHeart`): on `TripListCard` and on the page of a trip.
- Saved (`/account/saved`, `saved_screen.dart`) is a square card for each country, the fullest first, with how many places, reels and itineraries it has. Reels still being read, or that name no country, are listed above the cards. `savedByCountryProvider` joins the four lists (places, reels, trips, marks on stories). Regions count for their country, as the server says it: `homeCountry`, `homeCountries`.
- The cover of a card is our drawing of that country, else the cover of a saved trip there, else a plain card. Never a drawing of another place.
- A country (`/account/saved/in?country=`) starts with the person's trips there, or "Plan a trip to X" when there is none. Then Places (by kind, by town), Reels and Itineraries.
- In a trip, Add has "From your saved" (`saved_for_trip.dart`): the day's town first, then the rest of the trip, then others when asked for. The list stays open and says which day a place is on. A stay asks for the nights.
- "Add to a trip" (`showAddToTrip`, from Saved and from a reel) lists the trips that go to that country, on the one and the day that go to the town. "Show my other trips" and "New trip to X instead" are under it. Without a trip there it offers the new trip.
- `places_waiting.dart`: the places wait while that new trip is planned; its page then opens with the same sheet. Once, and only when the trip goes to that country. They stay under Saved either way.

## Partner cards

`BookWith` puts the first `affiliate` link on a large card with one button; the others follow as rows under "Or look on". The disclosure stays under them. Today only GetYourGuide earns. No price or rating is written on it: those come only from the partner's own card (`PriceCard`).

`nearby_rail.dart` shows real places to book around what is on screen (`POST /planner/nearby`): Google photo, rating and distance. A card opens its own sheet with the partners, "Add to a day" or "Add as my stay", and Google Maps; nothing opens a partner from the card itself.

`deal_cards.dart` adds prices, and only a partner's own. `DealRail` sits above every "things to do" row when `POST /planner/deals` has tours: photo, discount, "From ₹2,100". `PriceCard` is GetYourGuide's card in a web view inside `BookWith`, for links with a `card`; it takes no room until loaded, and a tap in it goes through `openPartner` so it is counted.

| Where | Cards | Click name |
|-------|-------|------------|
| Item sheet, Book sheet | Stay not booked: similar stays. Then more to do nearby. Other items: also stays while that night has no bed | `item-nearby-*`, `bookings-nearby-*` |
| Stay sheet for empty nights | Popular stays | `find-stay-nearby` |
| Bookings tab | Stays for the first nights without a bed | `bookings-stay` |
| Overview ("Worth booking") | Things to do, one chip per stop | `overview-do` |
| Add to day, Activities | Popular in that place | `add-to-day-nearby` |
| Activity sheet on Home | More to do, stays | `home-do`, `home-stay` |
| Ready-made trip | Both, one chip per place | `ready-made-*` |

Never show other hotels to someone who has booked one. The rail hides itself when there is nothing. Keep "Google Maps" and the photographer's name: Google requires both.

## Honest labels

`FindFlights` and `FindStays` in `travel_booking.dart` show partners with the route, dates and people filled in, then "I booked it". There are no sample fares, stays or quotes. The money line in "Before you go" has `SpendingGuide`, a rough amount the traveler can change. Brand offers, unlock payments and boosts are still samples. Legal, creator and story links use `AppEnv.webBaseUrl`, the live website.

## Saving a trip for offline

`trip_save.dart`: "Save for offline" in the trip menu keeps the plan, its checklist, packing list and ticket files on the phone (`savedTripsProvider`), sealed like the rest. A saved trip refreshes at most once an hour when the app comes to the front and is not cleared after 60 days. Google photos, ratings and maps are not in it: their terms allow only a place id. A saved ticket opens inside the app (`TicketScreen`); PDF pages are drawn on Android only, an iPhone offers another app.

## Inside a trip

`trip_menu.dart` is the round button at the top right, for everyone on the trip: itinerary, people, packing list, save for offline, places and nights, dates, journal, ask someone who has been, help, delete. Rows someone may not use are left out. A trip that is over has the journal in place of the packing list, and no help, creators to ask or saving for offline.

`experts.dart` shows creators who planned trips to that country and sell calls, answers or itineraries (`GET /planner/experts?country=`): at the end of the overview and in the menu. Only what the server knows: no invented ratings or reply times.

`trip_nav.dart` is the bar inside a trip (`PlanScreen`), in place of the app's own: Plan, Bookings, the red Add button, Checklist ("Before you go") and Ask Niya. Numbers are what is still open. "Plan" once more goes back to the overview. Someone who may only look gets the three pages, without Add and Niya. It is the same `PillNav` as the app's bar, with other icons, so it feels known.

`trip_weather.dart` shows the weather of each day (`GET /plans/:id/weather`): in the day strip under the date, as a line under the day's name, in "Day by day", and a sheet with all days. A trip without dates has none. Always say if it is a forecast or what the month is usually like, and keep `WeatherCredits` on every page with the numbers: Google and NASA ask for it. No answer means no weather, never an error.

## Tests

`test/notifications_test.dart` covers the bell and the inbox. `test/orders_test.dart`, `test/live_line_test.dart` and `test/creator_home_test.dart` cover chats, the live line and the creator pages. `test/storefront_test.dart` covers a creator's page. `test/reels_reviews_test.dart` covers shared reels, Saved, reviews, languages and the creator card. `test/wishlist_test.dart` and `test/saved_test.dart` cover saving for later, `test/leaving_test.dart` the splash, the question before leaving and a forgotten password. `test/writing_page_test.dart` covers the page shown while Niya writes. `test/new_trip_test.dart` covers the questions, the AI plan and planning it yourself. `test/planner_screens_test.dart` renders the plan workspace, the Before you go checklist with steps and the item sheet with a ticket, template detail, studio home, a creator's build and shop with fake repositories. `test/before_you_go_test.dart` covers the list, attachments and travellers. `test/packing_test.dart` covers the packing list. `test/promo_groups_test.dart` covers groups of promo items, `test/publish_trip_test.dart` the publish page. `test/month_guide_test.dart` covers the best places of the month and their guide. `test/place_pages_test.dart` covers the pages of places and countries. `test/trip_videos_test.dart` covers season cards, the video row with a stand-in player, and the creator's videos. `test/home_and_profile_test.dart` covers Home and the profile pages. `test/watch_test.dart` covers the viewer with its ads, creators' trips while planning, and Pro. `test/trip_save_test.dart` covers saving a trip and its tickets. `test/discover_test.dart` covers Discover. `test/creator_setup_test.dart` covers setup, hours, answering a DM and the public shelves.

## Home follows the next trip

With a trip ahead, `home_screen.dart` turns to its country: videos of trips there ("Watch before Thailand"), `TripThings` (its places first, without what is on the plan already), "Say it in" and creators' trips there first. Within 30 days of leaving, things to do come right under the quick actions. Without a trip there are no things to do and no phrases: they would be for a country nobody chose. `HuePage.gap` is the room between sections: 30 here, 28 on Discover.

## Watching full screen

`watch_screen.dart`, `/watch?country=&start=`: one video at a time, swipe up for the next, with its creator and its itinerary. After every three videos comes one ad (`watchFeed`): paid ads from `/ads/hues` first, then a tour from a partner that pays us, then Pro. An ad always says "Ad" and shows the disclosure; its link opens only by a tap, through `openPartner`. Pro (`noAds`) has none. The feed is made once, so nothing moves while somebody watches. YouTube keeps its own player with nothing over it.

`creator_picks.dart`: in a new trip, once the dates or the month are picked, creators' trips to that country come up as video cards. A tap opens the viewer, back shows the cards again, "Plan my own" goes on. By itself once for each country while the app is open; `CreatorPicksRow` opens it again. Nothing comes up where no creator has a trip, or when the answer takes over 2 seconds.

`WatchBlock` is the same videos at the top of Discover: a tall one that plays silently and two stills.

Search on Discover (`discover_screen.dart`, `_Found`): names we already have come at once under "Places". `smartSearchProvider` (`smart_search.dart`) asks `GET /planner/guide/search` once they stop typing, from three letters on, and adds "Places that fit" ("Also fits" when a name matched too) and trips; nothing is shown twice. When it fails, the names are still there.

## Travelhues Pro

`pro.dart`: `proProvider` (`GET /me/pro`) is the only check in the app, and the server decides. `/pro` and `showProSheet` list only what works today. It is not on sale: "Tell me when it opens" puts them on the list (`POST /me/pro/wait`). It is offered when Niya's questions for the day are used up, in the ad slot, in Me, and after saving a plan by Niya (`offerPro`: at most once in 7 days, never to who has it or waits for it). Creators' services and itineraries are never part of Pro.

## Trip videos on Home

`TripReels` plays one video at a time, silent until the sound is turned on, then slides to the next and starts over after the last. Rules to keep:

- Only the middle one plays, and only while the row is on the screen, its page is in front and the app is open. Players listen to one `live` switch: out of sight they are not laid out, so rebuilding them from the row does nothing.
- YouTube plays in its own player (`youtube_stage.dart`) with **nothing laid over it**, as its terms ask. The strip under the video opens the trip.
- Instagram: a card shows the trip's picture and "Watch the reel"; `/watch` plays it in Instagram's own embed (`instagram_stage.dart`), which starts with a tap. Nothing goes over it and no plays are counted: Meta forbids reading anything out of an embed. When it does not load, "Watch on Instagram" opens it there.
- Photos, booking links, day names, notes and videos are all optional for a creator.
- With less motion set on the phone nothing plays or moves until asked. With a screen reader the row does not move by itself.
- A tap on a video opens it full screen; the strip under it opens the trip.
- Clips made by us say "Sample".

## The bar at the bottom

`PillNav` (`lib/shared/widgets/pill_nav.dart`): four named tabs and a red button in the middle. The icons are our own thin lines (`nav_icons.dart`, one 1.5 stroke on a 24 square); the open page's is lightly filled and red. No boxes, shadow or raised button. Travelers: Home, Discover, **Plan**, Trips, Me. Plan opens `showStartSheet`: new trip, add a booking (`/trips/plan/:id?tab=bookings&add=1`), ask the assistant, help from a creator. Help is a page (`/help?tab=Creator`), not a tab. Creators: Home, Trips, **Create**, Shop, Earn; Create is their page. Sheets open over the bar.

## Dates and times

Flexible dates ask two things: how many days (usual lengths, or the counter from 2 to 31) and which month. A month does not close the question; "Go for 7 days in March 2027" does.

Use `lib/shared/hue/hue_pickers.dart`, not Flutter's own dialogs: `HueDayPicker` for a day of a trip, `showHueDates` and `showHueDate` for the calendar, `TimeField` or `showHueTime` for `HH:MM` (empty means the time was removed). Only the date of birth still uses Flutter's, for its year list. With `earlier`, the calendar still opens on this month with the days before today off; a quiet line (`earlierLabel`) opens them, with a chip for each year.

## About a place

`PlaceAbout` comes first wherever a place is opened: item sheet (tab About, then My booking or Day and notes), search results, nearby cards, things to do on Home and the activity list (`showThingSheet`), and the info button beside each AI idea, with adding pinned at the bottom. General food ideas without a partner stay plain: they are not a place. Google's part is loaded each time and never saved; our guide is saved with the item and its `brief` shows on the plan. Opened from Bookings, an item starts on the booking. Keep the authors, the note on the order of reviews and the links to Google Maps: their terms ask for them. Crowds are our estimate and must say so.

## Referring a creator

`showReferSheet`, from Me and Help › Creator.

## Moving things between days

`day_drag.dart`. Hold an item anywhere, or pull its grip, and let go in any day: a red line shows the spot, the card says the day, and the page scrolls near its edges. A tap on the grip picks the day from a list instead. Screen readers get "Move up" and "Move down". It saves with `PUT /planner/plans/:id/days/:n/order`; if that fails the item goes back.

## Reels shared into the app (`lib/features/reels/`)

`lib/app.dart` sends a shared Instagram, YouTube, TikTok or X video link to `/account/reels/add?url=`; everything else still goes to the older share screens. A long text is a booking email, never a reel. `reel_screen.dart` keeps the reel first (`POST /me/reels`), then shows its places: ticked when clear, "Which one is it?" when not. Save them, or put them on a day of a trip. A reel nothing could be read from is still kept, with "Try again". Saved takes a pasted link too.

## Creator cards and reviews

`CreatorCard` is the one card for a creator (Home, `/creators`, Help). Trips, countries, the average and the Instagram name come from the server; what is not known is left out, and there is no follower number until Instagram is connected. `trip_reviews.dart` shows reviews on a creator's trip page. Only someone who planned with the trip can write one.

## Say it in

`say_it.dart`: six phrases in 19 languages. It starts with the language of the trip's country (Sinhala for Sri Lanka; people pick Tamil for the north and east); a language picked by hand is kept for that country. Native speakers have not checked the words yet. **Listen** on a card says it with the phone's own voice (`lib/shared/mouth.dart`, `flutter_tts`; Google's voices on Android when they are there), and turns the card to read along. A phone without that voice says how to add one.

## Motion

Short and soft, all from `lib/shared/hue/hue_motion.dart`:

- Android pages fade in with a small step from the side (300 ms). iPhone keeps its own slide.
- `HuePage` fades in what was loading, and any child with a `ValueKey` that comes later. Give late sections a key. Nothing replays when scrolling back.
- A `HuePage` with a `HueSegment` passes `tab`; the parts under the segment fade when it changes. Leave `tab` out when the segment is a form field.
- `HueSwap` fades in a new child, `HueTick` is the round tick, `HuePress` is the small shrink while held.
- `HueFold`: a part that opens and closes, such as an answer on Plan a trip. `HueRows`: a row that is taken out folds away where it was, and a new one folds open (every row needs a key). The buttons at the bottom of a `HuePage` rise in when there is something to do.
- Room: 14 between the round buttons and the title of a page, 18 between its parts, 12 between answers, 2 to 4 between a name and the line under it. A sideways row inside a card runs to the edge of the card (`Clip.none`).
- With less motion set on the phone everything is there at once.

- `HueArrive.order`: with a page that opens, its first parts settle one after the other. `HueDrift`: a cover moves a little slower than its page. `HuePop`: a number that changes. `HueGrowRoute`: a page grows out of the card it came from.

## The globe and the map camera

`lib/shared/widgets/globe.dart` (the ball, drawn by us) and `route_map.dart` (Google's map under it).

- The first time a trip or a place shows its map while the app is open (`RouteMap.globe` says which), a globe turns to it and comes down, about 2.4 seconds. Further down a page it waits until most of the map can be seen. A tap skips it. With less motion set on the phone there is none.
- It ends as large as Google's map is at that zoom (`globeRadius`), so one runs into the other. Its colours, light and dark, end on those of `map_style.dart`: change them together.
- Tiles that are still loading: Google draws them white unless the map itself is dark. `paintMaps` tells it, through `MainActivity.kt` (Android only; not checked on an iPhone). `mapGround` covers a new map until it has drawn.
- Google lays a heavy grey over towns around zoom 13.5 and 15.5 in the light look, whatever colour they are given. `mapStyleAt` hides that layer (`landscape.man_made`) below zoom 16.5; the 3D houses belong to it. Do not change the style as a flight starts: Google loads the map again and it is blank for a while. The tour circles each stop slowly, which also makes the houses rise.
- The land is in `assets/globe` (Natural Earth, public domain): coastlines only. Do not add borders.
- Routes draw themselves from the first stop to the last.
- The full map (`openPlanMap`) has "Fly through", which visits every stop low and at an angle, and a button back to the globe. A touch on the map or "Stop" ends the tour. `MapPilot` steers it.
- `GLOBE_SHOTS=<folder> flutter test test/globe_test.dart` writes pictures of the flight.

## Map colours

Trip maps use `mapStyle` (`lib/shared/widgets/map_style.dart`), the same colours as the web app, with a red route. The creator's pin picker keeps Google's own map, because landmarks help to place a pin. `google_maps_flutter` has no 3D map.

## The ride to the airport

`airport_ride.dart`. In the plan the airports are stops of the day: "Leave home" on the first one, the way, the airport with when to be there (`airportBefore`), the flight, and the airport it lands at (`airportAfter`) with the way on. Changing planes shows one airport, not two. The itinerary and the flight's own sheet show `AirportRideRow`: when to be at the airport. A tap opens `showAirportRide`: directions, partners to book a ride with, add it to the plan, or say it is booked. After a booking with a new flight is saved, the sheet opens on its own.

## Niya and speaking

The AI trip assistant is called **Niya** everywhere. Say that it is an AI where people meet it first (tour, new trip, Help, the head of the sheet), and "Google's AI" where a booking is read, because that is who gets the text.

`lib/shared/voice.dart`: `VoiceButton` is the microphone in a text box, `Ear` the phone's own speech to text (`speech_to_text`). It writes in the phone's language after what is there already, and never sends: people read it first. We get words, never sound. Used on Home, in a new trip, in Niya's sheet and wherever Niya is told what to change. Android asks for the microphone only, not Bluetooth.

## Photos of stops

`stop_photo.dart`. `TripStop` and `DayRow` are cards. A stop to see, do or eat, and a stay that is booked, shows its Google photo with the photographer's name on it (Google's rule). No photo: the card has none, it never shows a drawing in place of a real spot. A day in the overview shows the first photo of its places, or our drawing of the town, and the names stand in one line under the days.

## Bookings from forwarded emails

`found_bookings.dart` and `found_booking_screen.dart`. People forward a confirmation to our address; the API reads it (`travelhues-api/wiki/concepts/booking-emails.md`) and it waits until they check it. **Nothing is added by itself.** All of it hides while the API has no address (404 or no `address`).

| Where | What |
|---|---|
| Home, Trips, a trip's Bookings tab | `FoundBookingsCard`: "We found 2 bookings". On a trip only what may belong there. Looks again when the app comes back and every 6 seconds while an email is being read. Errors show nothing |
| `/found` | Every email that waits |
| `/found/:id?plan=` | Check one: trip, day, time, nights, code. States: one trip, several fit, no trip (starts one, then comes back here), on the trip already, changed (replaces the old one), cancelled (asks before removing), not readable (upload or type it) |
| Bookings tab, `/found` | `ForwardCard`: the address with a copy button; a tap explains it and shows the code to send the first time, from an address we do not know |

- Changing the trip asks the API for the days again; what was typed stays.
- `foundWaitingProvider` remembers the email while a new trip is made (`/trips/new?found=`); opening a new trip any other way clears it.
- Undo takes the bookings off and puts the email back (the API allows it for an hour).
- `BookingCard` (`booking_card.dart`) is the same card as in the Add a booking sheet.
- A flight, train or ferry can go on the day after the trip (`daysFor`). The card says what that does before they save: no hotel that night, or the trip gets one day longer (`afterTripWords`, the same 05:00 as the API).
- Tickets of a trip that is over work the same. When that trip is not in the app, the button says "Add your past Vietnam trip" and opens `/trips/new?past=1`; an old ticket shows its year.

## During the trip

`trip_mode.dart` (where the trip is, start, the cards), `today_screen.dart`, `close_day_screen.dart`. API: `travelhues-api/wiki/concepts/trip-planner.md`, "During the trip". Everything goes by the phone's clock (`clockProvider`; tests set their own), because it follows the traveller.

| Where | What |
|---|---|
| Home | `StartTripCard` from the day before; `TripNowCard` once started. A trip that is going on comes before the next one and stays on Home until it is over (`PlanSummary.isCurrent`) |
| A trip's Plan tab | `TripModeBar`: Start trip, or what is next |
| `/trips/plan/:id/today` | Next up (time, how to get there, code and tickets, Directions, Visited, Skip, Another day), the rest of today, tonight, Niya, close the day, the days so far |
| `/trips/plan/:id/close/:day` | What they saw, what goes to another day or is skipped, one line (typed or spoken), tomorrow. Nothing has to be filled in. The last day finishes the trip |

- A trip never starts by itself, and a day never closes by itself. Yesterday is asked about once, in one card; older open days are in the list below.
- "Next up" is the first thing not ticked. Something with a time still counts as going on for 90 minutes; what a later time has passed is left behind.
- A tick shows at once and goes back when it does not save. Without a connection it waits in line (see Without a connection).
- People who only look see today without buttons, and not the lines.
- **Niya on the way**: under Ask Niya are four things people say in the middle of a day (`onTheWayQuestions`); a tap asks right away. On a day of a started trip the app sends the clock (`now`) with each question, never the place of the phone, which `lib/shared/where.dart` promises to keep. What to do with it is up to the API.
- **Help** (`help_screen.dart`, `/trips/plan/:id/help`, the ring on Today and "I need help" in Niya's sheet): emergency numbers of the country they are in today, where they sleep with its address, Indian missions with the nearest first, what to do about a lost passport, their insurance. All of it comes with the plan (`help`), so it is in the copy on the phone and works without a connection. Nothing on it is from the AI. A tap opens the dialler and never calls by itself. No checked numbers: it says so.

## Trips that already happened

A trip whose last day is over (`PlanSummary.isOver`, `Answers.isPast` before it is saved) is a completed trip, planned here or added afterwards. Up to 10 years back (`Answers.yearsBack`, the same in the API).

- **Adding one:** "Add a past trip" on Trips, "Already been? Add a past trip" in the calendar, or a sentence like "we went to Krabi last March" (`TripWish.past`). `/trips/new` then asks only Where, When and Who: no flexible dates, way there, style or creators' trips. The dates decide: pick days to come and it is a trip to plan again. "Which date is Day 1?" of a saved trip goes back too.
- **With Niya:** she writes down what they said. The page asks "Is this how it went?", offers no changes of its own, and says to take out what they did not do. Without her the days are empty.
- **In the trip:** the overview has the days, route and map; `TripNav` has no checklist. Bookings is always there: how they travelled, where they stayed, tickets, and "Not written down yet" from `PlanView.missing`, asked as questions (`missingTitle`). An answer goes to the form for something booked, or `askHowItWas` for a bus, taxi or car. No partners, prices or progress. The packing list is in the menu. `JournalBar` leads to the journal, where every day takes photos and a line without the trip being started. `CloseDayScreen` then only saves: nothing is closed or moved to another day.
- **Elsewhere:** never the next trip on Home, never the trip that Help and the Plan sheet talk about, no reminders.
- `PlanView.bookable` has every flight, train, ferry and stay of a trip that is over, booked or not, and other things only with a booking. `PlanView.gaps` is `missing` for a trip that is over and `todo` for one to come: use it wherever a night without a stay matters.
- **Used again** (`past_trip.dart`, `MoreFromTrip` on the overview): plan it again, or use it for your own trip when you only look (`planAgain`, also in the menu); let someone plan from it (the share sheet, looking only by default); and for creators, sell it (`showSellTrip`: story on or off, up to 5 of their own photos). It opens the draft in the planner. Creators also start there from Your trips, "Start from a trip you took".

Tests: `test/past_trip_test.dart`.

## The journal

`trip_photos.dart` (photos, adding, the viewer), `journal_screen.dart`, `recap_screen.dart`. API: `travelhues-api/wiki/concepts/trip-planner.md`, "The journal".

| Where | What |
|---|---|
| Today, Close the day | `DayPhotos`: add from the phone or the camera, and the photos of that day |
| `/trips/plan/:id/journal` | Cover, then each day so far: line, photo wall, visited places. From Today, the finished card, the plan's menu and `JournalBar` on a trip that has begun, also one that was never started |
| `/trips/plan/:id/journal/write` | `journal_writer_screen.dart`, once the trip is over and a day has no words: what they remember, by typing or talking; then Niya's line for each day to change or leave out. Only what they keep is saved |
| `/trips/plan/:id/recap` | Pictures to share: cover, up to 8 days, what they saw. Story (1080 x 1920) or post (1080 x 1350), made on the phone |

- Photos go up one by one in `photoQueueProvider`, also when people leave the page. What fails is kept with "Try again".
- They are made smaller on the phone (2400 pixels at most), large enough to print. The server takes out where they were taken.
- "Keep it out of sharing" (the lock) leaves a photo out of the shared page and the recap. Only the owner makes the link; the sheet says what others see, and warns while the trip is still on.
- Links to pictures change every few hours; `photoImageProvider` keeps them on the phone under the photo's id. Tests put a `MemoryImage` there.
- No Google photos in a journal or a recap: their terms do not allow it.
- The recap's file names go in `fileNameOverrides`. A name given to `XFile.fromData` is dropped on phones (only the web keeps it), and then nothing can be saved or shared.
- People who only look do not see the journal.

## Without a connection

`core/private_box.dart` (sealed files), `trip_offline.dart` (what waits, sending it, the note on screen), `_kept` in `planner_repository.dart` (the copies).

- `/me/plans`, `/plans/:id` and its journal are kept on the phone each time they load. A page waits 4 seconds for the server, then shows the copy. 403 or 404 removes the copy.
- The list only loads when Home or Trips shows it. So a trip that was just made, opened, changed or deleted also goes into the copy of the list (`_listed`), or it would be missing when the connection goes first. An open list loads again by itself once the connection is back.
- Starting a trip, ticks, closing and reopening a day show at once and wait in `tripOutboxProvider`, in order. `TripChangeLater.applyTo` shows them on the copy the way the API will: change both together.
- Photos wait in `photoQueueProvider`, the picture in the box. The id is made on the phone, so a photo sent twice is kept once.
- It tries again every 20 seconds while offline, when the app comes to the front, and at start. There is no background sending: the app has to be open.
- When a day has changed for somebody else (a 4xx), closing it is sent again as the ticks that fit and the line. Anything else refused is counted in `refusedProvider` and said on Today.
- Everything else (adding stops, bookings, captions, sharing) still needs a connection. Booking codes are kept with the trip; ticket files only once somebody saves the trip (next section).
- Files are sealed with AES-GCM; the key is in the phone's key store. Signing out deletes them, and warns when something was not sent yet. Copies not refreshed for 60 days go. On the web it is memory only.

## Reminders

`trip_reminders.dart`, with `flutter_local_notifications`. The phone keeps them, so they need no server and no connection. No Firebase.

- For a trip that is started: 07:30 with the day ahead, before what is booked (a flight 5 hours or two hours more than the airport asks, a ride 2.5 hours, the rest 2 hours), and 20:30 to close the day (22:00 after a late plan). What is not booked gets none of its own.
- Asked once on Today ("Shall we remind you?"), then under More. Never codes or notes in the text: it shows on a locked phone.
- Set again with every change of the trip (`PlanController.listenSelf`). Closed days, ticked and skipped things drop out.
- Times are those of the country (`_zones`), also when set at home. Countries with several time zones go by the phone, and are right once the app is opened there.
- Android may show them up to an hour late (seen on Android 14), so they are set that much early. Exact alarms need a permission people have to find in their settings; Google Play keeps the automatic one for alarm and calendar apps.

## Light and dark

`shared/hue/hue_looks.dart` (the choice, and drawing again), `Hue` in `hue_kit.dart` (the colours), `core/theme.dart` (Flutter's own parts and the older screens). Me has a moon or a sun beside Settings (`LooksButton`): one tap switches, without a message. Settings, Appearance has all three: Auto (as the phone is set), Light or Dark. The choice stays on the phone, also after signing out.

- `Hue.*` and `ThColors.*` change with the look, so they cannot be `const`. `HueLooks` draws every open page again; nothing is lost.
- Words (`ink`, `muted`, `green`, `link` and so on) turn light in the dark. Never use them as a ground for white words: take `panel`, `leaf`, `brick`, `amber`, `earth`, `terracotta` or `slate`.
- `Hue.white` is a card or a field, and is dark in the dark. White words are `Colors.white`.
- Shades over photos stay dark in both. The partner's price card keeps its own white page.
- A painter that uses these colours has to compare the look in `shouldRepaint`.
- `test/looks_test.dart` checks that words and grounds keep a contrast of 4.5.

## Shared parts

`shared/hue/hue_parts.dart`, exported by `hue_kit.dart`. Use these before drawing a new one.

| Part | For |
|---|---|
| `HueTicket`, `JourneyPass` (`journey_pass.dart`) | A booked flight, train or ferry in Bookings, when both ends are known (from the booking, or a title like "BLR to HAN"). No travel time: the two clocks can be in different time zones |
| `HueStats` | Two or three numbers side by side. Only what the plan knows |
| `HueEmpty` | An empty page: our drawing, what belongs here, one button |
| `HueHoldButton` | What cannot be undone. A screen reader's double tap does it at once, so always ask in a sheet first |
| `HueRoll` | A number that changes, as in `HueCounter` |
| `HueLoading` | Below 150 high it draws a row, above it a card with a picture |

Everything stands still when the phone asks for less motion, except how long to hold.

## Countries visited

`interests` (`onboarding_kit.dart`) is the one list of interests, with their icons, for travellers and creators. `showCountrySheet` (`onboarding_kit.dart`) is the one sheet for countries: welcome, profile, visas and the creator form. With several to pick, the search empties after each pick and what was chosen stays above the list as chips.

## Home city

`shared/home_picker.dart`, on `/welcome` and under Me. "Use my location" asks the phone, finds the town and picks its airport; or any town is typed (new and old names, or an airport code). `shared/towns.dart` looks it up in `assets/towns/towns.json` (GeoNames and airport-data-js, CC BY 4.0, credited in the picker), so the location never leaves the phone: only the name of the town and the airport code are saved. A large airport somewhat further away comes before a small one next door; up to four within 300 km are offered. `homeTown` starts new trips from the city.

## What Niya understood

For travellers with Pro a draft can carry `inspiredBy`: creators whose trips Niya learned from. They are thanked under the wishes, and a tap opens `/u/:username`.

A draft can carry `wishes` (what they asked for, and `met`: yes, partly or no), one `question` with answers to tap, the `way` to each place, and `unsure` for a place Google does not know. A tapped answer goes out as a normal change. A change from Niya in a saved trip can have `way` and `unsure` too.

## Opening and leaving the app

- **Splash** (`lib/features/splash/splash.dart`): the phone's own start screen (Android `launch_background.xml`, `values-v31`; iOS `LaunchScreen`) is the brand red with the white mark, 132 wide. `Splash` draws the same, lets the dots hop and adds the name and the tagline. `SplashGate` in `main.dart` keeps it while the app gets ready, at least 1.5 seconds, 0.7 with less motion. Change the size or the colour in all places together.
- **Back** (`lib/core/leave_app.dart`): sheets and pages close first, then any page goes to Home, and Home asks "Leaving already?". Signed out it asks on the page they are on. `app.dart` tells Android that the app answers every Back; without that, newer Androids close it on the gesture.

## A forgotten password

"Forgot password?" is on both sign-in pages and in Account settings. `/new-password` (`new_password_screen.dart`): the email, then the 6-digit code with the new password, which also signs them in (`POST /auth/password/forgot`, `/reset`). The page never says whether an address has an account. The email they typed goes along as `extra`, not in the address.
