# Dishcrave social transformation

## Project analysis and reuse
The original app was 1,469 lines in lib/main.dart plus static lib/data.dart. It used StatefulWidget, Navigator, shared_preferences for savedRestaurants, and share_plus. No network backend, database, authentication provider, push service, or API configuration exists. All restaurant/menu/review data was illustrative.

Reuse: real logo and launcher icon, all five brand colors (#055052, #FAF7ED, #CC5933, #5E6B4A, #08242B), restaurant IDs/data, food categories and icon-only hit targets, native sharing, and savedRestaurants key.
Replace: delivery hero, price/menu/basket UI, static profile and decorative map. Keep the existing Flutter project and platform configurations. Original main.dart backed up to /tmp/dishcrave-main-before-social.dart during implementation.

## Design
Image-first food journal: wordmark header, creator row, large photography, restrained social controls, captions and restaurant tags. Explore uses an asymmetric two-column photo grid. Teal and cream remain the primary palette; rust and olive remain accents. System sans typography for UI; a restrained serif only for expressive onboarding headings. Responsive content width 640px; compact bottom navigation and scrollable forms.

## Structure and phases
1. Analysis (this document).
2. main.dart startup gate; entry.dart native splash and four PageView onboarding screens.
3. auth.dart injectable authentication contract and welcome/login/register/recovery forms. No backend means clear service-unavailable states and explicitly labeled local preview entry. Credentials are never persisted locally.
4. social_models.dart, social_store.dart (ChangeNotifier + existing SharedPreferences); widgets.dart; social_screens.dart; composer.dart.
5. Restaurant discovery, community recommendations, ratings and saved places reuse existing IDs; local reviews stored separately.
6. Widget/state tests, analyzer, simulator build and visual verification.

## Scope boundary
Preview data is fictional and labeled. Local preview persists its session, profile, posts, likes, saves, follows, comments, reviews and interests on this installation. This is not server authentication. New posts are visible only here. There are no fabricated inbound notifications; local publishing/activity confirmations are recorded, with empty states for incoming interactions.

## Backend work required before public release
Implement AuthRepository with chosen provider (email verification, secure session restore/refresh, registration, login, password recovery, revocation). Replace local social persistence with authenticated API/database access, per-user authorization, pagination and server counts. Add media storage/upload progress, transcoding/thumbnails, limits, moderation/reporting, account blocking/deletion, restaurant identity and geodata, search, recommendation ranking, realtime notifications and APNs/FCM. Establish content licensing and replace fictional seed profiles/reviews with actual community data. Local preference storage is a preview persistence adapter, not an account database.

## Media packages
Official Flutter packages: https://pub.dev/packages/image_picker and https://pub.dev/packages/video_player. Picked files are copied into application documents before posts persist. Video playback is user-initiated, disposed when leaving its route and paused in background. This iteration targets the existing iOS/Android application; web file storage needs a separate adapter.

## Verification results
- Flutter analyzer: no issues.
- Eight automated tests: local persistence/migration, first-launch swipe/skip, four-page compact onboarding, unauthenticated validation/unavailable service, authenticated registration/restore through an injected test adapter, feed actions/comments/saves, all destinations at 320×568 and 834×1194, and composer preview/publish/reload using an injected media selection.
- iOS simulator build succeeded and installed on iPhone 18 Pro. Onboarding, welcome and Explore visually checked from the running app.
- Native photo picker and video playback require a manual device pass: the Device Hub automation connection timed out repeatedly. The composer widget flow is tested with a controlled media selection; it is not proof of the OS picker. No Android runtime was available for device verification.

## Multi-media posts
Posts support 1–6 photos/videos in any combination. The native library picker receives the remaining slot count and the composer also enforces the limit. A shared carousel supports preview, removal, published feed/detail navigation and per-item video playback. Inactive video pages are disposed. Photos retain the current brand palette around them. Each video retains the existing 60-second/100-MB limits. JSON storage reads both legacy single-media posts and the new ordered attachments list.

Validation: all 13 tests passed after the multi-media change; the five focused media tests and analyzer passed again after adjusting carousel controls around video progress. Native picker selection uses the installed image_picker 1.2.4 pickMultipleMedia API; UI tests inject media selection and do not replace a native-device acceptance pass.

## Discovery and usability update
- Google and Apple buttons open explicitly labeled demo sessions; Continue as guest uses the same persistent local preview. No OAuth tokens or remote accounts are created.
- Explore > Map displays an illustrative neighborhood with the existing restaurant IDs, category/search filtering and pins that open their restaurant.
- Restaurant menus display sample USD prices. Reviews select a menu meal and optional actual amount paid; restaurant ownership is validated and IDs/prices persist together.
- Home refresh combines recent local posts and trending seed stories without duplicates. Pull down from the top or swipe up past the end to refresh the ordering. No synthetic new posts are generated.
- Bottom bar reduced from 74 to 58 logical pixels; wordmark/header spacing reduced. Post action icons use equal spacing in a left-aligned row, with counts on their own line.
- Replaced all-tab IndexedStack layout with retained PageView pages, reducing hidden page layout during keyboard resizing while preserving drafts. Image decode width capped at 1000 pixels. This is a source-level performance improvement; physical-device keyboard latency has not been profiled.
- Validation: 17 tests passed and analyzer reported no issues, including new checks for demo login, map navigation, feed mixing, and restaurant/meal/price persistence.
