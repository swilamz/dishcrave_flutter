# Avatar interaction and UI polish — 13 November 2026

## Implemented
- Shared ClickableAvatar: 0.96 press scale, 130 ms easing, clipped circular teal feedback, minimum 44-point target, button semantics, optional native selection haptic, reduced-motion support, and an in-flight tap guard.
- Shared Avatar/UserAvatar integration in feed headers, comments/replies, creator lists, following lists and supported restaurant-review identities. Usernames retain stable UID navigation.
- Own UID opens the existing editable ProfileScreen, with posts, saved items, interests and Edit profile. No duplicated public-profile editor and no broken sign-out action on the nested profile route.
- Other UIDs use PublicUserProfile. Known fictional creators and all demo-prefixed IDs use safe local demo profiles, never Firebase profile lookups. A UID route guard rejects duplicate rapid navigation.
- BrandIcon centralizes app-owned glyphs at original teal #055052. Pale circular contrast surfaces are used in dark mode and on filled teal controls; destructive red remains an exception. Native back/close/drawer icons use the same theme builders.
- Navigation surface extends through the iPhone bottom safe area with the same neutral colour.
- Feed header/body margins and inter-post spacing tightened.
- Explore/Profile PhotoGrid uses equal two-column tiles, 12-point gutters, predictable aspect ratios and authenticated video thumbnails. Media order stays left-to-right across locales; each label retains the locale's reading direction.
- Explore heading localized and spaced consistently; settings use a shared compact icon slot and text gap.

## Exact files for this task
New: lib/clickable_avatar.dart, lib/brand_icons.dart, test/avatar_polish_test.dart.
Modified: lib/widgets.dart, public_profile.dart, profile.dart, post_widgets.dart, threaded_comments.dart, social_screens.dart, discovery.dart, app_preferences.dart; icon migration in auth.dart, entry.dart, profile_setup.dart, composer.dart, media_carousel.dart, menu_scanner.dart, permissions_intro.dart, demo_map.dart, post_management.dart and remote_media_image.dart. lib/l10n/app_en.arb, app_ar.arb and generated localization classes include the Explore heading.

## Checks
- Flutter analysis: no issues.
- Flutter tests: 61 passed, including press scale, circular feedback, repeated activation, reduced motion, own-profile routing, safe demo routing, equal grid sizes/order under RTL, consistent teal and contrast backing, existing post action alignment and language/theme persistence.
- Connected device identified with flutter devices: Bodda, iPhone 14 Pro, iOS 27.2.
- Latest profile build created and installed using the existing local-media configuration. Local media health endpoint checked successfully.
- No backend code changed in this task; backend tests were not rerun.

## Physical observations
- English/Dark: feed action alignment, unified navigation safe area, own feed-avatar navigation, editable profile route, return-to-feed preservation, comment-avatar navigation, Explore grid and safe demo comment-profile navigation.
- English/Light: settings teal glyphs and compact grouping.
- Arabic/Light: settings reading direction/grouping, Explore heading and media order matching English. This check found a selected-icon contrast issue, corrected centrally and covered by a new test.
- Arabic/Dark: settings alignment, teal glyph contrast and neutral surfaces.
- Vertical feed drag worked with avatar controls present.

## Verification limits
Native haptic feedback is invoked, but tactile strength cannot be felt through remote control. Press state/scale and duplicate navigation were exercised in widget tests; physical avatar taps and their destinations were inspected. The profile bio received input focus/caret, but the software keyboard panel was not visible in Device Hub during that check, so full physical keyboard behaviour is not claimed. No other real author's post was available in the inspected feed; own and fictional profile routes were inspected physically, while real-user public profile routing remains the existing UID-based implementation. No production comments or posts were created for these tests.

Final installation: the newest profile build was installed and launched on Bodda. The selected All-category glyph and Create glyph were visibly confirmed in English/Light after the contrast fix. English/Dark was restored and the app was left on the Home Feed. The final native back/close icon theme is included. Settings were inspected in all four locale/theme combinations; Explore was inspected in English/Dark, Arabic/Light and English/Light. Exact screenshot frames were displayed through Device Hub during the checks. No tactile haptic-strength claim or full real-second-account device test is made.
