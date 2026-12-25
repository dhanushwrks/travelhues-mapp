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
| **Trip setup** | Guided create flow (`/plans/new`): destination, a purchased or free itinerary or a blank plan, dates and days, getting there, then friends. Saved as a draft after the dates step; a trip with `setupStep` other than `done` resumes at Finish setting up. |
| **Getting there** | The outbound commute (and an optional return) on a trip: bus, train, flight, or drive (self or rental). Status is booked, to book, or skipped. Train and flight PNR lookup is simulated until `TRANSPORT_LOOKUP` is a real provider; sample rows are labelled for the traveller to verify. |
| **Travellers** | Up to 2 friends on a personal trip as editor or viewer (`lib/features/trips`). Add by @username, or share `https://<public>/trip-invite/<token>`. A friend without the app opens that page, installs, creates a traveller account, and returns to the same invite to join. |
| **Reservations** | Bookings on a trip: flight, bus, train, drive, stay, event, or other, with status, direction, and attached files. Suggested rows come from a cloned itinerary and stay editable. |
| **Trip inbox** | Links, reels, and posts shared into a trip. The server stores an Open Graph title and image. A traveller can add an item to a day or turn it into a find. Android and the iOS share sheet can send a link into the app; paste a link works in the app as well. |
| **Trip vault** | Trip-level documents (IDs, vouchers, tickets) stored with the same attachment rules as reservation files, without a reservation. |
| **Trip chat** | One room per trip for members. Text is written through the API. Members can read rows in realtime when their Supabase session is present; the screen also polls. This install registers an install token; message delivery waits until a Firebase token is registered. |
| **Trip expenses** | Shared costs with payer and split by equal, quantity, percent or amount; balances and settle-up. A booking with a cost can start an expense. |
| **Listing** | Affiliate stay or activity from `GET /listings/nearby`, shown as "Similar stays nearby" / "Things to do nearby" cards at the bottom of the spot sheet (`lib/features/listings`). Taps open `GET /r/listings/:id/book` externally. Marked "Partner" with a commission note. |
| **Promo item** | Something a creator uses, linked with their own affiliate link; always shown with "Affiliate link". Can be in a named **group**. API: studio `products`. |
| **Priority DM** | A paid question the creator answers before a deadline, or the traveler is refunded in full. |
| **Go live** | The creator's switch for taking bookings (`status: live`). |
| **TCC** | Travel creator console role. |
