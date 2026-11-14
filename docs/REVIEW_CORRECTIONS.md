# Review corrections — 13 November 2026

- Neutral charcoal dark palette: background #18191A, elevated surfaces #242526, input/card surfaces #303134, readable neutral text and borders. Navigation uses a neutral surface; teal remains an accent.
- Expanded generated Arabic resources for comment/reply inputs, feed tabs, profile menus, onboarding, business forms, dietary/cuisine options, pricing, scanner copy, and validation labels. Persisted option values and user-generated captions/names/bios are unchanged.
- Comment avatar/name links use gesture handling without Material splash/highlight, retaining UID-based profile navigation.
- AI scanner is shown only for business accounts in the profile and menu. The scanner screen independently rejects reviewer access, including direct navigation.
- Self-follow is rejected by the shared store; the own-profile Follow control is hidden. Existing self-follow entries are removed during restoration and account setup.

Validation: flutter analyze clean; all 54 Flutter tests passed. New tests cover self-follow rejection/legacy cleanup and direct scanner access rejection for reviewers. Existing owner-scanner coverage retained.

Observed on Bodda: neutral charcoal settings/comments/profile; translated Arabic comment placeholder and settings; reviewer profile/menu without scanner; zero following after legacy self-follow cleanup. Final feed-tab and authentication copy corrections included in the final profile build.

Files: lib/app_preferences.dart, social_screens.dart, threaded_comments.dart, social_store.dart, public_profile.dart, profile.dart, menu_scanner.dart, profile_setup.dart, auth.dart, discovery.dart, demo_map.dart, widgets.dart, option_labels.dart, lib/l10n/app_en.arb and app_ar.arb/generated classes; test/access_controls_test.dart, menu_scanner_and_phone_auth_test.dart, production_frontend_test.dart.
