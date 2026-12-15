# Victory GT for iPhone

A native SwiftUI app for the Victory Ganei Tikva price list. It talks to the same API routes as the website (`https://www.avivo.dev/victory-gt`), so prices, promos, favourites and the shared household shopping list are the same data you see on the web.

## What's in it

- **מחירון (Prices):** search by name, barcode or manufacturer, filter by category, sort, infinite scroll. Product page with promos, other items in each promo and a price-history chart.
- **מבצעים (Promos):** all active promos, with the products in each one.
- **מועדפים (Favourites):** yours and your household's.
- **רשימת קניות (Shopping list):** the shared household list, grouped by category, with check-off, quantities, notes, total and invite-code sharing.
- **Barcode scanner** (camera, VisionKit) and **Recipe Finder** (link or free text → matching products).
- Hebrew, right-to-left throughout, light and dark mode, with haptics and animated cards. Requires iOS 17.

## Sign-in

Google sign-in reuses the website's NextAuth setup, so no new Google OAuth client is needed:

1. The app opens `/victory-gt/api/mobile/session` in Safari's sign-in sheet (`ASWebAuthenticationSession`).
2. If you aren't signed in, that route sends you to `/victory-gt/mobile-auth`, which runs the normal Google sign-in and comes back.
3. The route redirects to `victorygt://auth?...` with the session token. The app stores it in the Keychain and sends it as the session cookie, so all existing API routes work unchanged.

Those two web files are part of this change and need to be deployed before sign-in works in the app. Browsing prices and promos works without them.

## Run it on your iPhone

Needs Xcode 16 or newer.

1. Open `ios/VictoryGT.xcodeproj`.
2. Select the **VictoryGT** target → **Signing & Capabilities** → pick your team. Signing is automatic. If the bundle ID `dev.avivo.victorygt` is taken, change it to something unique.
3. Plug in your iPhone (first time: turn on **Developer Mode** in Settings → Privacy & Security), choose it as the run destination and press **Run** (⌘R).

## TestFlight

With a paid Apple Developer Program membership:

1. In [App Store Connect](https://appstoreconnect.apple.com) → **Apps** → **+** → **New App**: iOS, any name (e.g. "ויקטורי גני תקווה"), Hebrew as the primary language, bundle ID `dev.avivo.victorygt` (or yours), any SKU.
2. In Xcode choose **Any iOS Device (arm64)** as the destination, then **Product → Archive**.
3. In the Organizer window: **Distribute App → App Store Connect → Upload**, keeping the defaults.
4. After processing (usually 5 to 30 minutes) the build shows in App Store Connect → your app → **TestFlight**. Add yourself under **Internal Testing**.
5. Install the **TestFlight** app on the iPhone, sign in with the same Apple ID, and install Victory from there.

For each new version, raise the build number (target → General → Build) before archiving. The app already declares that it uses no non-exempt encryption, so uploads skip the export-compliance question.

## Project notes

- The Xcode project uses a synchronized folder: any file added under `ios/VictoryGT/` is part of the app automatically.
- `Core/Config.swift` holds the base URL and the brand color.
- `Core/APIClient.swift` mirrors the web API routes; `Core/AppModel.swift` holds favourites, cart and household state.
