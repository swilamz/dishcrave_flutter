# Language, appearance and post edit verification

Implemented in the existing local workspace on 13 November 2026.

## Changes
- Flutter-generated English/Arabic ARB resources, Flutter localization delegates and locale-driven RTL.
- Offline language and appearance preferences using existing SharedPreferences. Choices: English/Arabic and Light/Dark/System.
- Semantic ColorScheme throughout the existing splash, auth, feed, composer, comments, profile, discovery, sheets, menus and media controls. Food media pixels remain unchanged. Demo-map painter responds to the theme; the current workspace uses a demo map, so no Google Maps SDK styling is claimed.
- Localized main navigation, onboarding, category controls, creation labels, settings and many form labels/empty states. Arabic relative time uses ICU plural rules and localized older dates.
- Language and theme changes keep the MaterialApp/Navigator identity, controller state and session.
- Settings include functional Language, Appearance and Edit profile entries alongside existing notifications/permissions.
- iOS overlay brightness follows the selected theme.
- Post edits include expectedRevision. The trusted Firestore transaction rejects stale versions as well as unauthorized or expired edits. Creation time remains unchanged.

## Validation
- flutter analyze: no issues.
- flutter test: 52 passed.
- Node media/post permission tests: 5 passed.
- Live isolated Firebase test: foreign-author edit rejected, first edit accepted, repeated stale edit rejected; comments/replies and avatar integration also passed. Temporary identities and data cleaned up.
- New widget tests verify offline persistence, Arabic settings at 320-point width, RTL direction, dark theme and preservation of typed profile text during switching.

## Files for this continuation
- pubspec.yaml, pubspec.lock, l10n.yaml
- lib/app_preferences.dart, lib/interface_labels.dart
- lib/l10n/app_en.arb, lib/l10n/app_ar.arb and generated localization classes
- lib/main.dart, relative_time.dart, entry.dart, auth.dart, profile.dart, profile_setup.dart
- lib/social_screens.dart, post_widgets.dart, composer.dart, threaded_comments.dart
- lib/widgets.dart, remote_media_image.dart, media_carousel.dart, discovery.dart, demo_map.dart
- lib/menu_scanner.dart, permissions_intro.dart, public_profile.dart, post_management.dart
- lib/social_models.dart, firestore_posts.dart
- backend/src/media/app.js, firebase.js
- backend/test/post_permissions.test.js, backend/scripts/smoke-social.mjs
- test/preferences_test.dart; isolated widget test harnesses now include the application's localization delegates.

## Limits still requiring work
The Arabic coverage is not yet exhaustive: some business onboarding descriptions, computed social labels, validation/backend messages and legacy permission copy remain English. User content, names and restaurant records are deliberately unchanged. Complete Arabic copy review and remaining RTL/large-text screen checks are still required before calling localization complete.

Public profile recent-post pagination and comprehensive multi-device deletion/failure-recovery testing remain outstanding from the previous block. Physical verification is recorded separately after the explicit profile binary is installed; a successful build alone is not a device test.

## Physical device observations — Bodda, iPhone 14 Pro
The explicit profile build was installed with Apple's device tool to avoid the stale app copy used by the first run. Verified on screen:
- Clean feed with post options and timestamp below the caption.
- Dark feed, profile, settings and action sheets, with media imagery preserved.
- Language selection immediately switches Settings to Arabic and mirrors its layout.
- Arabic Appearance sheet offers System, Light and Dark.
- Choosing Light immediately restores the cream palette and dark status-bar text.
- Returning to English and System appearance works; those original preferences were restored.

The device review identified missed English labels and dark video-overlay contrast. These were corrected in source, analysis remained clean, and all 52 tests passed again. A final profile build is being installed for those last corrections. Comprehensive Arabic business-onboarding copy and validation messages remain outstanding; this report does not describe localization as exhaustive.

Final installation completed successfully. The newest profile build was launched on Bodda and its feed was visibly confirmed, including the corrected white video control and singular “1 like” label. English and System appearance persisted across this reinstall/launch without signing the user out. The configured media service remains running.
