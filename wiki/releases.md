---
title: Builds and what was checked
tags: [flutter, releases, testing]
updated: 2026-12-28
---

# Builds and what was checked

Android only, sent as an APK; not in a store. `pubspec.yaml` stays at 1.0.0+1, so the number is only in the file name. "Seen" means somebody looked at it working on the owner's phone. Everything else has tests only.

| Build | Date | Pull requests | What came | Seen on a phone |
|---|---|---|---|---|
| v17 | 24 Dec | [38](https://github.com/dhanushwrks/travelhues-mapp/pull/38) | Says when the day's AI requests are used up | The message and its button |
| v18 | 25 Dec | [39](https://github.com/dhanushwrks/travelhues-mapp/pull/39) | More room on pages, softer changes | Plan a trip, a plan by Niya |
| v19 | 25 Dec | [40](https://github.com/dhanushwrks/travelhues-mapp/pull/40) | Sign-in first, Discover, full-screen videos with ads, Pro page, offline trips, trip menu, one Add sheet, the stay in a day, days and month | Sign-in pages, Home, Discover, videos and their ad, Pro page, flexible dates, country search |
| v20 | 25 Dec | [41](https://github.com/dhanushwrks/travelhues-mapp/pull/41) | The next video no longer shows under the one before | Yes |
| v21 | 26 Dec | [42](https://github.com/dhanushwrks/travelhues-mapp/pull/42) | Search by meaning, promo groups, creators build in the planner | Building a private trip and saving a draft; the promo form, without saving |
| v22 | 26 Dec | [43](https://github.com/dhanushwrks/travelhues-mapp/pull/43) | Creators accept first; photos, booking links, day names, videos, notes | It starts |
| v23 | 26 Dec | [44](https://github.com/dhanushwrks/travelhues-mapp/pull/44) | Explore a place from a trip, Instagram reels | It starts |
| v24 | 26 Dec | [45](https://github.com/dhanushwrks/travelhues-mapp/pull/45) | Simpler planning page | Yes, with a Bali trip. Two faults found |
| v25 | 26 Dec | [46](https://github.com/dhanushwrks/travelhues-mapp/pull/46) | Both faults fixed | Yes |
| v26 | 26 Dec | [47](https://github.com/dhanushwrks/travelhues-mapp/pull/47) | What Niya understood, her question, creators she learned from | What you asked for, the way to places, places not on the map |
| v27 | 27 Dec | [48](https://github.com/dhanushwrks/travelhues-mapp/pull/48) | Playful lines while Niya plans | Yes |
| v28 | 27 Dec | [50](https://github.com/dhanushwrks/travelhues-mapp/pull/50) | Moving pictures for any trip while Niya plans | Four of the fifteen pictures |
| v29 | 27 Dec | [51](https://github.com/dhanushwrks/travelhues-mapp/pull/51) | Ask a creator: who takes a Priority DM, and sending one from Calls and DMs | The list, the sheet and a search; nothing was sent |
| v30 | 27 Dec | [52](https://github.com/dhanushwrks/travelhues-mapp/pull/52) | Asking for and sending files in a Priority DM | Home, Calls and DMs, Ask a creator; no file was sent |
| v31 | 27 Dec | [53](https://github.com/dhanushwrks/travelhues-mapp/pull/53) | No grey shadow at the bottom of pages without a button there | 28 Dec: Calls and DMs, Ask a creator, the Pro page |
| v32-test | 28 Dec | not merged | Test build of the `one-account` branch (switching between traveller and creator) with an earlier copy of v33's work | Not recorded here |
| v33 | 28 Dec | [55](https://github.com/dhanushwrks/travelhues-mapp/pull/55) | Test build. Saved by country with itineraries, splash screen, asking before leaving, password reset, new top of Home, light and dark from Me | 28 Dec: splash, new Home, asking before leaving, theme icon, Saved with three reels; not password reset, saving an itinerary or adding saved places to a trip |
| v34-test | 28 Dec | not merged | Test build of main with the `one-account` and `four-countries` branches. The new countries came from a server on the Mac | 28 Dec: the four country pages, Beijing and Tbilisi, the visa rules of China, Georgia and Azerbaijan; not planning a trip there or switching between traveller and creator |
| v35 | 28 Dec | [56](https://github.com/dhanushwrks/travelhues-mapp/pull/56) | New creator storefront, and the button of a message stays beside its words. v34-test is a build of other work, not merged then | 28 Dec: a creator's page, swiping trips and the full list; not the countries or interests |
| v36 | 28 Dec | [57](https://github.com/dhanushwrks/travelhues-mapp/pull/57) | China, Georgia, Armenia and Azerbaijan. Also as a small file for 64-bit phones | 28 Dec: Home, the pages of China and Armenia, Armenia's visa rules |
| v37 | 28 Dec | [54](https://github.com/dhanushwrks/travelhues-mapp/pull/54) | One account for travelling and creating | Not recorded here |
| v38 | 28 Dec | [58](https://github.com/dhanushwrks/travelhues-mapp/pull/58) | Sri Lanka, trips already made, email invites, three passport tags, ticks on places; on the day page airports, back to the stay, a night home, names, what goes at a +, searches for things to do and food. Also as a small file for 64-bit phones | 28 Dec: a Sri Lanka trip from start to end, a renamed trip, a flight with its airports, a hotel, back to it and out again, the night home, both searches, what goes at a +, the invite sheet and a past trip; not an invite email really sent, nor the three passport tags |
| v39 | 28 Dec | [59](https://github.com/dhanushwrks/travelhues-mapp/pull/59) | Past trips keep bookings and notes, Niya writes the journal, plan it again or let others, creators sell a trip they took; "Getting there" with tuk tuk, drive, trains and what rides cost. Needs [API pull request 62](https://github.com/dhanushwrks/travelhues-api/pull/62) | 28 Dec: a past trip with places added, "Getting there" in Krabi (tips) and Mangaluru (costs), a tuk tuk kept with its cost, Niya's lines read and saved, the sheet of "Plan it again"; not a copy really made, a trip somebody else shared, nor selling one (needs a creator) |
| v40 | 28 Dec | [60](https://github.com/dhanushwrks/travelhues-mapp/pull/60) | Priority DM is a live chat for both sides; new Home, Inbox, Create, Trips, Shop and Earnings for creators. Needs [API pull request 63](https://github.com/dhanushwrks/travelhues-api/pull/63). Also as a small file for 64-bit phones | 28 Dec: Calls and DMs, an answered DM with a file, its options, and the live line staying open; not a message arriving live, nor any creator page |
| v41 | 28 Dec | [61](https://github.com/dhanushwrks/travelhues-mapp/pull/61) | A flight home after midnight needs no hotel and fits on the day after the trip; tickets of past trips; the pictures under "Where to next?" change by themselves. Needs [API pull request 64](https://github.com/dhanushwrks/travelhues-api/pull/64). Also as a small file for 64-bit phones | 28 Dec: the pictures changing; on a trip of 10 to 15 January a shared ticket for 02:00 on the 16th read and saved, five nights to book, the ride on the 15th, the last evening and "Back home"; not a forwarded email, a past trip from a ticket, nor a flight later that day |

## Never seen on a phone

- Save for offline, the trip menu and ticket files without a connection
- An Instagram reel playing in the app
- What creators add to a trip, as a traveller sees it
- Publishing a trip, saving a promo group with photos, Niya's draft for a creator
- A question from Niya, and "Inspired by" (needs Pro)
- Selling a past trip, and planning again from one
- Reminders of a started trip, and everything on an iPhone
- A message arriving live, and the creator pages of v40
- A trip that is over started from a forwarded ticket

## Server it needs

The live server has everything up to v41, deployed on 28 December; v29 needs `dm` on `GET /creators` ([API pull request 45](https://github.com/dhanushwrks/travelhues-api/pull/45)), v30 the files of an order ([API pull request 47](https://github.com/dhanushwrks/travelhues-api/pull/47)). Since 27 December it has `MOCK_PAYMENTS=on`: everybody can send and buy without paying, and creators see earnings that are not real. Take the line out of the server's `.env` and restart before real users come.

Add a row for every build, and move a line out of the list above once it was seen.
