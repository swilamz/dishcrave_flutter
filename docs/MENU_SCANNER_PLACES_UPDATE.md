# Menu scanning, food glyph and real Places cards

Implemented and verified locally on 16 November 2026. The existing Flutter,
Firebase and MacBook media-server architecture is retained.

## Changes

- Added a reusable fork-and-plate glyph for decorative food/empty states. AI
  menu scanning retains its sparkle icon. Rating stars and stored profile-option
  identifiers are unchanged; decorative translated display copy uses a plate.
- Replaced the scanner's simulated results with real on-device Apple Vision
  text recognition, followed by conservative dish/EGP-price parsing and explicit
  owner review. No external AI provider or new secret is required.
- Connected both owner-profile scan links and restaurant management actions to
  the restaurant's stable ID. Removed the scanner link from unrelated demo
  restaurant pages.
- Added menu management with existing items, manual entry/editing, selected-item
  review, clear-all confirmation and localized EGP prices. Failed saves retain
  the draft; saving is guarded against duplicate taps.
- Menu items persist in `restaurants/{restaurantId}.menuItems`, with a revision
  counter and server timestamp. Restaurant profiles show the structured menu
  alongside existing menu-image uploads.
- Added real Firestore restaurants to Explore > Places before the existing demo
  places. Starbucks is resolved from its existing cloud record, not hardcoded.
  Cards show actual cover/logo, approval-controlled badge, category and address;
  they open the existing restaurant profile and support persistent saves.
- Real-place queries are bounded, support category/search filtering, and provide
  loading, retry, empty and show-more states. The old compact directory row is
  hidden in Places to avoid showing the same business twice.

## Authorization and consistency

`PUT /v1/business/restaurants/:id/menu` uses the existing Firebase-token
middleware. The server checks membership in the restaurant's server-controlled
`managerUids`, validates up to 100 unique menu items and integer EGP minor units,
and commits the update in a Firestore transaction. Clients cannot update these
fields directly under the existing Firestore rules.

`expectedRevision` rejects stale overwrites. A request ID and payload hash make
retries idempotent. Reusing a request ID with different items is rejected. Menu
saves do not change restaurant verification or overwrite media fields. The
scanner also checks business role/manager membership before enabling tools.

## Verification performed

| Check | Result |
| --- | --- |
| Workspace `flutter analyze` | No issues |
| Workspace full `flutter test` | 193 passed |
| Exact staged-source export `flutter analyze` | No issues |
| Exact staged-source export full `flutter test` | 149 passed |
| Focused scanner, Places, access and phone tests | 20 passed |
| `npm --prefix backend run media:test` | 5 passed |
| `npm --prefix backend run verification:test` | 38 passed, Firestore emulator |
| Native OCR XCTest on physical Bodda | 1 passed, 0 failures |

The staged-source export excludes older unrelated, uncommitted authentication
changes and their tests, explaining the different full-suite totals.

The native test generated a temporary English menu image containing Coffee/65
EGP and Tea/40 EGP, invoked the real Vision implementation and checked text and
coordinates. It passed on Bodda in 0.521 seconds and removed its fixture.

The normal app was then relaunched in **debug mode** on physical Bodda. Explore
> Places displayed the real Starbucks cover, logo, verified badge and address
above Pasta Lab. The existing private Tailscale media endpoint loaded the images.
The existing MacBook service was restarted, with local and private HTTPS health
checks succeeding. No network policy, public exposure or credential change was
made.

## Limits and remaining checks

- The active phone account was a reviewer. No production restaurant menu was
  modified merely for testing. A real owner's camera/gallery-to-publish journey
  still needs a suitable owner-session check; save/ownership/concurrency behavior
  was exercised in widget, HTTP and Firestore-emulator tests.
- Arabic UI and Arabic/Persian digit parsing are covered by automated tests.
  Recognition of a real Arabic menu photograph has not been physically verified;
  native language availability depends on the installed iOS Vision revision.
- Automatic OCR is implemented for iOS. Other platforms retain manual menu
  editing and receive a recognition-unavailable error rather than fake results.
- Ambiguous multi-size/price rows and foreign currencies are intentionally left
  for manual review. Owners must verify extracted dishes and prices.
- Simulator OCR testing was interrupted when the simulator stopped responding;
  the successful native result above came from physical Bodda instead.
- The MacBook backend must remain running and reachable for menu writes and
  private media. Existing startup remains `npm --prefix backend run media:start`
  or the established team-server script. Cloud Firestore remains authoritative
  for menu records and the social feed.

## Files in this update

```
backend/src/media/app.js
backend/src/media/social.js
backend/test/media.test.js
backend/test/social.test.js
docs/MENU_SCANNER_PLACES_UPDATE.md
ios/Runner/AppDelegate.swift
ios/RunnerTests/RunnerTests.swift
lib/business.dart
lib/business_menu.dart
lib/business_menu_widgets.dart
lib/business_place_card.dart
lib/discovery.dart
lib/dish_plate_icon.dart
lib/l10n/app_ar.arb
lib/l10n/app_en.arb
lib/l10n/app_localizations.dart
lib/l10n/app_localizations_ar.dart
lib/l10n/app_localizations_en.dart
lib/menu_recognition.dart
lib/menu_scanner.dart
lib/profile.dart
lib/restaurant_profile_screen.dart
lib/social_screens.dart
lib/widgets.dart
test/business_places_menu_test.dart
test/menu_owner_integration_test.dart
test/menu_recognition_test.dart
test/menu_scanner_and_phone_auth_test.dart
test/support/menu_fakes.dart
```

Earlier unrelated local edits are preserved outside this update's staged patch.
