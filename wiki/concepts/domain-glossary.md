# Domain glossary (mapp)

Aligned with **travelhues-app** / **travelhues-api**.

| Term | Meaning |
|------|---------|
| **Story** | Creator travel narrative keyed by slug; spots, itineraries, blogs. |
| **Spot** | Typed place with geo, cost, images. |
| **Itinerary** | Multi-day plan with blocks. |
| **Hue** | Short-form video (`GET /glimpses`). |
| **Studio** | Creator workspace (TCC). |
| **Storefront** | Creator commerce / home shell. |
| **Trip / plans** | Traveler planning desk under `/plans`. |
| **Travellers** | Up to 2 friends on a personal trip as editor or viewer (`lib/features/trips`); owner adds by @username. |
| **Reservations** | Flight, stay and event bookings with attached files, per trip. |
| **Trip expenses** | Shared costs with payer and split by equal, quantity, percent or amount; balances and settle-up. |
| **Listing** | Affiliate stay or activity from `GET /listings/nearby`, shown as "Similar stays nearby" / "Things to do nearby" cards at the bottom of the spot sheet (`lib/features/listings`). Taps open `GET /r/listings/:id/book` externally. Marked "Partner" with a commission note. |
| **TCC** | Travel creator console role. |
