# Authentication and dark-mode interaction fixes

Implemented in `/Users/swilam/Documents/Codex/dishcrave_flutter` on November 14, 2026. Firebase authentication, Firestore, Node media storage, and the Tailscale URL configuration remain in place. No project source was fetched from GitHub and no GitHub changes were pushed.

## Causes found and corrections

### Signup email focus

The registration email field called `_showKeyboard(mode)` on tap. For `register`, that helper selected `nameFocus`, explicitly redirecting the first email tap back to Name. Field gestures now own their focus, with no mode-based tap override and no manual `TextInput.show` channel calls. The helper is used only to select an initial field after changing the email form mode.

Controllers and FocusNodes remain owned by the screen State. Explicit Next/Done actions, email keyboard/autofill, an AutofillGroup, and a shared field tap region keep focus and values stable. Returning between forms no longer clears the password. Outside taps dismiss focus without treating Submit or the password control as outside the form.

### Comments in dark mode

Two application-side problems were present:

- `BrandIcon` replaced most explicit or inherited foregrounds with brand teal. On filled controls this could replace the contrasting foreground with a color too close to the button background.
- The input's `onTapOutside` dismissed focus on pointer down on Send. A keyboard-triggered layout change between down and up could interfere with the button gesture.

The shared icon honors explicit colors and keeps standard glyphs original teal even inside neutral Material icon themes. `BrandIcon.foreground` inherits a filled or disabled control's foreground so its contrast and state remain correct. Input and Send share a TextFieldTapRegion. Send uses a 48×48 target, a centered 24px icon, teal background, contrasting cream foreground, a neutral disabled state, and an explicit contrasting loading indicator. Button availability listens to the input value and rejects whitespace-only content.

The existing Firestore transaction and stable retry ID are retained. Sending guards against duplicates, captures the reply parent before awaiting the backend, disables conflicting reply controls while sending, preserves text on failure, and clears it only after success. Errors use the existing localized send-failure message. The sheet consumes keyboard insets once and lets parent constraints limit its height.

These are confirmed source-level faults and tested corrections. The exact original failure on the user's iPhone was not independently reproduced before editing.

### Explore categories

The selected category requested `colorScheme.surface` over a teal circle, and BrandIcon overrode that request with the same teal as the circle. Selection now uses `onPrimary`, which remains contrasting in both themes. Unselected dark-mode icons and labels use readable neutral foregrounds; the selected surface retains original #055052. Outlined authentication labels use a contrasting semantic text color on charcoal. Phone back/picker icons, navigation icons, settings icons and standard post actions keep original teal. Filled-button icons retain contrasting foregrounds and selected likes retain their existing accent. Category ordering and media-grid direction are unchanged. Category accessibility labels are localized.

## Phone verification

- The header is top-aligned inside SafeArea with an 8px content inset, 44px back target, and the real 145px-wide proportional brand logo. Content is constrained to 520px and scrolls when the keyboard or large text requires it.
- Create an Account, Log In, Phone sign-in and the subsequent code page use actual Navigator routes, with CupertinoPageRoute on iOS and MaterialPageRoute elsewhere. Native edge gestures handle back navigation; there is no custom full-screen horizontal recognizer.
- Back arrow and route pop return to the preceding authentication page. The parent retains email, name and password drafts in memory when either email form is dismissed and reopened. A phone draft retains the number and selected country when the phone route is reopened. No draft password is written to disk.
- A shared PhoneNumberInput places the country selector and number in one row with 2:4 flexible widths and a 10px gap. Both reserve the same scaled text-line height and use matching field padding. A compact flag/code opens a localized, safe-area-aware country sheet. Opening the sheet releases phone focus deliberately.
- The existing six countries remain supported. National numbers, trunk prefixes, pasted international prefixes, and Arabic/Persian digits are normalized without stripping valid national digits or duplicating a dialing code. Firebase still performs authoritative phone validation.
- International phone digits stay LTR in English and Arabic. OTP digits accept Arabic/Persian numerals and are normalized to ASCII before Firebase submission. OTP autofill and Done are supported.
- The SMS/test-number policy is unchanged. New country names, OTP copy and common auth errors use generated English/Arabic ARB localizations. No new SMS service or backend policy was introduced.

## Exact files modified or added

Application:

- [lib/auth.dart](/Users/swilam/Documents/Codex/dishcrave_flutter/lib/auth.dart)
- [lib/app_preferences.dart](/Users/swilam/Documents/Codex/dishcrave_flutter/lib/app_preferences.dart)
- [lib/phone_number_input.dart](/Users/swilam/Documents/Codex/dishcrave_flutter/lib/phone_number_input.dart) (new)
- [lib/brand_icons.dart](/Users/swilam/Documents/Codex/dishcrave_flutter/lib/brand_icons.dart)
- [lib/widgets.dart](/Users/swilam/Documents/Codex/dishcrave_flutter/lib/widgets.dart)
- [lib/threaded_comments.dart](/Users/swilam/Documents/Codex/dishcrave_flutter/lib/threaded_comments.dart)
- [lib/social_screens.dart](/Users/swilam/Documents/Codex/dishcrave_flutter/lib/social_screens.dart)
- [lib/post_widgets.dart](/Users/swilam/Documents/Codex/dishcrave_flutter/lib/post_widgets.dart)
- [lib/business.dart](/Users/swilam/Documents/Codex/dishcrave_flutter/lib/business.dart) (filled-button icon foreground only)
- [lib/discovery.dart](/Users/swilam/Documents/Codex/dishcrave_flutter/lib/discovery.dart) (filled-button icon foreground only)
- [lib/menu_scanner.dart](/Users/swilam/Documents/Codex/dishcrave_flutter/lib/menu_scanner.dart) (filled-button icon foregrounds only)
- [lib/l10n/app_en.arb](/Users/swilam/Documents/Codex/dishcrave_flutter/lib/l10n/app_en.arb)
- [lib/l10n/app_ar.arb](/Users/swilam/Documents/Codex/dishcrave_flutter/lib/l10n/app_ar.arb)
- [lib/l10n/app_localizations.dart](/Users/swilam/Documents/Codex/dishcrave_flutter/lib/l10n/app_localizations.dart) (generated)
- [lib/l10n/app_localizations_en.dart](/Users/swilam/Documents/Codex/dishcrave_flutter/lib/l10n/app_localizations_en.dart) (generated)
- [lib/l10n/app_localizations_ar.dart](/Users/swilam/Documents/Codex/dishcrave_flutter/lib/l10n/app_localizations_ar.dart) (generated)

Regression checks:

- [test/auth_controls_regression_test.dart](/Users/swilam/Documents/Codex/dishcrave_flutter/test/auth_controls_regression_test.dart) (new)
- [test/auth_ux_matrix_test.dart](/Users/swilam/Documents/Codex/dishcrave_flutter/test/auth_ux_matrix_test.dart) (new)
- [test/phone_layout_regression_test.dart](/Users/swilam/Documents/Codex/dishcrave_flutter/test/phone_layout_regression_test.dart) (new)
- [test/comment_controls_regression_test.dart](/Users/swilam/Documents/Codex/dishcrave_flutter/test/comment_controls_regression_test.dart) (new)

Earlier networking follow-up preserved and checked here:

- [lib/remote_media_image.dart](/Users/swilam/Documents/Codex/dishcrave_flutter/lib/remote_media_image.dart): brace-style correction only; existing resume recovery retained.
- [test/media_recovery_test.dart](/Users/swilam/Documents/Codex/dishcrave_flutter/test/media_recovery_test.dart): synchronous local fixture read prevents a FakeAsync file-I/O stall.

Documentation:

- [docs/AUTH_UX_IMPLEMENTATION_REPORT.md](/Users/swilam/Documents/Codex/dishcrave_flutter/docs/AUTH_UX_IMPLEMENTATION_REPORT.md) (this report)

## Automated validation

- `flutter analyze`: no issues in the final analysis run.
- `flutter test`: all 120 tests passed.
- Focused phone/comment/auth suite: all 22 tests passed after resolving the scaled field-height mismatch.
- Coverage includes repeated single taps on email padding, native iOS route/edge-swipe behavior, back-arrow navigation, country changes and draft retention, normalized phone/OTP digits, English/Arabic, both themes, 320/390/430px viewports, enlarged text, keyboard insets, comment enabled/disabled states, contrast, one submission, failure preservation and retry.
- `git diff --check`: clean.
- No backend source changed for this task. Widget tests use test repositories/local social stores; they do not prove live Firebase comment or SMS delivery.

## Physical-device verification

Bodda was discovered wirelessly by `flutter devices` with its current identifier. The first profile attempt stopped before compilation because Flutter received no Xcode build settings. A direct Xcode settings query succeeded, and the retry compiled successfully (88.2 seconds), installed and launched (50.7 seconds) using the unchanged private media configuration. Device Hub showed the Home Feed, uploaded media, and the current user avatar after launch. The wireless VM-service attachment subsequently returned connection-refused errors; successful installation is distinct from a working debugger connection.

Device Hub displayed Bodda, but did not forward the tested Profile-tab taps, including a deliberate 150ms press; one earlier control request timed out. Home/system menu controls did respond. The user left the device untouched for the final attempt. No successful physical keyboard, comment submission, category selection, country selection, or swipe-back verification is claimed. These remain to be checked with working touch forwarding or direct user interaction.

After the final error-localization mapping, analysis was clean again and the 20-test authentication matrix also passed. The full 120-test run was repeated after the final contrast, swipe-back and teal-icon updates and passed. No production account, post, comment or SMS message was created for these UI regression checks.

Final device build: `flutter build ios --profile --no-pub --dart-define-from-file=.team/media-url.json` succeeded after the final swipe-back and teal-icon updates (93.3 seconds). The resulting Runner.app was installed on Bodda using Apple devicectl, which confirmed the correct bundle identifier. It was launched independently of the wireless VM attachment. Installation was performed in place without uninstalling or clearing app data. The final device view was the Welcome/authentication screen, so sign-in is needed for authenticated manual checks; session persistence was not verified on this device run.

## Follow-up requests

The user reported the earlier fixes working on the iPhone. At their request, signup and login now have the same native edge-swipe behavior as phone sign-in. Regression checks cover edge swipe, visible Back, and restoring the typed email when reopening each page. Standard dark-mode navigation and action glyphs also retain teal instead of inheriting neutral Material colors. Explicit selected-category and filled-control foregrounds remain contrasting.

## Main integration — 17 November 2026

These previously local authentication, keyboard, phone-input, localization and
icon-contrast changes were reviewed together with the current business and
scanner implementation. Fresh `flutter analyze` reported no issues and the full
local `flutter test` suite passed 218 tests. They are now included in the main
consolidation; the historical physical-device limitations above are not being
reclassified as new device tests. Provider secrets and generated local outputs
are excluded from the commit.
