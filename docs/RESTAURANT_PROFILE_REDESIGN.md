# Restaurant profile redesign — 2026-11-15

Implemented directly in the existing local Flutter workspace. No repository fetch, branch switch, database migration, dependency addition, or security-rule relaxation was needed.

## Interface and behavior

- Replaced the disconnected vertical list with a compact 2.15:1 cover, integrated logo/name/verified badge, category, stored address, optional opening hours, expandable description, and localized follower count.
- Verification remains `verificationStatus == approved`. Owner controls require the authenticated UID in the server-managed `managerUids` list. Verification is announced once for accessibility.
- Follow/Following, Save/Saved and Directions use balanced controls with at least 48 logical pixels of height. Controls wrap for narrow widths and enlarged text. Writes have pending/duplicate guards and localized error feedback.
- Following still uses `SocialStore.followCloud` and its existing optimistic rollback and Firestore listeners. Saved status still comes from `users/{uid}/savedRestaurants/{restaurantId}`. Writes still use the authenticated existing Node API with `expectedUid`.
- Directions opens the actual stored address through an HTTPS Maps directions URL. A failed analytics request cannot block Maps. Missing addresses and platform launch failures have distinct messages.
- Owners get Edit profile, Dashboard and media-management routes. Detailed metrics remain in the existing Dashboard, including its 7/30/90-day filters. The Dashboard accepts an explicit restaurant ID for authorized managers and checks server membership before displaying its management content. Existing backend ownership checks and private-metrics rules remain authoritative.
- Community contains one customer-feedback heading, a separate Write a review action for eligible visitors, real reviews/ratings/timestamps/avatars, and real restaurant-tagged posts with the existing post viewer and engagement component. Owners cannot follow or review their own restaurant through this screen.
- Reviews and mentions have distinct loading, error/retry and empty states. Queries start at five records, grow on request and remain bounded at 100; mention rows are lazily built. This is bounded progressive loading, not unlimited historical cursor pagination.
- Photos and Menu have lazy grids. Their physical ordering remains left-to-right independently of Arabic interface direction, so page sequence is not reversed. Media references remain stable server IDs.
- Photos/menu open a shared authenticated viewer with complete-image fitting, pinch zoom up to 5×, page swiping, counters and Close. Swiping is disabled while zoomed in. Controllers are disposed on exit. Thumbnails are downsampled; open viewer pages use source resolution. Source image quality cannot exceed the uploaded original.
- Light/charcoal-dark themes reuse existing semantic tokens and original teal. Text actions and outlined-button labels have explicit readable dark foregrounds, independently of earlier workspace theme edits. Food/brand image pixels are not recolored.
- New app-owned strings use generated English/Arabic ARB localization. RTL applies to identity/actions, follower labels have localized plurals, user-entered business content remains unchanged, and bio expansion respects reduced motion.

## Files in this change

- `lib/business.dart` — existing profile route integration; manager-targeted Dashboard route.
- `lib/restaurant_profile_repository.dart` — typed public metadata and existing Firestore/API adapters.
- `lib/restaurant_profile_screen.dart` — responsive profile, actions and content sections.
- `lib/restaurant_media_viewer.dart` — authenticated gallery image presentation and swipe/zoom viewer.
- `lib/remote_media_image.dart` — configurable decode size and custom fetch/decode-error retry presentation, preserving existing defaults.
- `lib/l10n/app_en.arb`, `lib/l10n/app_ar.arb` — restaurant strings only.
- `lib/l10n/app_localizations.dart`, `lib/l10n/app_localizations_en.dart`, `lib/l10n/app_localizations_ar.dart` — generated restaurant translations.
- `test/restaurant_profile_test.dart` — 19 focused model/widget tests.
- `docs/RESTAURANT_PROFILE_REDESIGN.md` — this report.

Earlier authentication, phone-input, icon and theme modifications remain in the local working tree and are excluded from this commit. Shared ARBs and generated translations were staged with only the restaurant additions. The exact staged code snapshot was exported and tested independently.

## Verification

- Current local workspace: `flutter analyze` clean; `flutter test` **154 passed**.
- Exact staged code snapshot: `flutter analyze` clean; `flutter test` **110 passed**. The difference is the earlier uncommitted authentication suites intentionally outside this change.
- Focused profile suite: **19 passed**. Covers English/Arabic, light/dark, 320/430 widths, large Arabic text, badge/membership logic, Follow/Unfollow, duplicate guards, live follower counts, saved state/error recovery, Maps success without media-server metrics, unavailable/error/retry states, real review timestamps, tagged-post navigation, photos, multi-page menu order/swiping and zoom-state gesture locking. Readable action-label contrast is checked in both themes.
- Existing backend: `npm --prefix backend run media:test` **4 passed**, including authenticated media, video ranges, persistence and restaurant-branding ownership protections.
- `git diff --cached --check` clean; unrelated tracked source files compared byte-for-byte against the pre-task snapshot.
- `flutter devices` detected the **iPhone 18 Pro iOS 27.2 simulator**, macOS and Chrome. **No physical iPhone was available.**
- Installed/launched the latest local debug build with the existing private media configuration. Visually inspected the actual Firestore-backed Starbucks profile in English/light and Arabic/dark. The real cover and logo loaded; the real menu opened complete and uncropped; navigation back/Close worked; the real empty photo gallery rendered correctly. Dark-action contrast was refined after visual inspection.

## Limits and remaining verification

- No physical-device, new cross-account, or remote-network test was performed for this redesign.
- No production follow/save/review/application data was deliberately mutated for QA. Follow/save failure and success paths, owner routing and multi-page/zoom behavior were exercised with test doubles; existing protected backend tests were run. Live review submission and platform Maps handoff were not performed in the simulator.
- The live restaurant had one menu image and no dedicated photo-gallery records. Multi-photo and multi-menu sequences were verified by widget tests. Physical pinch-gesture feel still needs device review; zoom state/controller behavior is tested.
- No backend deployment is required by these source changes. Existing Firebase authentication, required Firestore indexes, the configured media server and Tailscale access must remain available. This work does not make MacBook media publicly hosted.
