# Discovery measurement

Dishcrave uses Firebase Analytics for feature events and Firebase Crashlytics for diagnostics on Android and iOS. Both options start off. The intro and Profile Settings offer independent, device-wide controls. Usage events carry a fixed name without event parameters or an account ID. Revisit detection uses up to 50 canonical restaurant IDs locally for a rolling 30-day window and clears that history when analytics is turned off.

The app sends only a fixed diagnostic category and filtered stack frames for Dart errors. Native crash reports still carry SDK diagnostic data such as app version, operating system and stack frames. Review the SDK data disclosures, Analytics retention settings, ad integrations, and store privacy labels before enabling measurement for a release.

## Baseline definitions

Use the Analytics app installation identifier as the unit of measurement. Set the property time zone before comparing cohorts, and state the opt-in share and supported app versions with each result. Keep development traffic out of public cohorts. Native `first_open` describes the SDK's first measured open, and `measurement_started` identifies Dishcrave's consent boundary. Events before that boundary are unavailable.

| Metric | Definition |
| --- | --- |
| Weekly meaningful discovery users | Distinct installations with at least one `restaurant_saved`, `restaurant_directions_opened`, `restaurant_review_published` or `restaurant_followed` in the reporting week |
| D1, D7 and D30 discovery retention | Share of installations first measured on cohort day 0 that complete another meaningful discovery action on the corresponding later property date. Report ordinary session return separately. |
| Weekly returning discovery users | Distinct installations with a meaningful discovery action both this week and in an earlier reporting week |
| Search coverage and success | Start with debounced `restaurant_search` actions. Count `restaurant_search_results` and `restaurant_search_empty` for the first determinate list outcome. Report searches with neither result separately, including abandoned, incomplete, and map-only searches. |
| Save and directions conversion | Share of installations that open a restaurant and later save or open directions in the same session. Map directions can start directly from a pin, so include those separately. |
| First session activation | Share of first measured sessions with a meaningful discovery action |
| Repeat discovery | Share of measured active installations with `restaurant_returned`. The event represents revisiting the same branch on another UTC day within the local retention window. |
| Crash-free sessions | Use Crashlytics crash-free sessions for opted-in installations by app version and platform. Evaluate tracked nonfatal errors separately. |
| Listing corrections | Count distinct moderation cases with a correction reason by status. Device events count accepted submissions and may also include retries. |

The remaining feature events identify authentication, onboarding, Explore opens, profile and menu views, restaurant unsaves, map pin selection, opening a review composer, and session restore errors. Interpret restaurant interactions as discovery intent. Baseline counts require real opted-in traffic and remain unmeasured.

## Release verification

1. In the approved Firebase environment, confirm the mobile apps are registered and linked to the intended Analytics property. Use a test build and test device for DebugView and Crashlytics checks.
2. Build iOS with `FIREBASE_ANALYTICS_WITHOUT_ADID=true` so FlutterFire's Swift package selects `FirebaseAnalyticsCore`. Run the Android build with the configured Crashlytics Gradle plugin. Verify symbol and mapping upload in the approved build pipeline.
3. Verify that neither collector uploads when both options are off. Enable usage only and confirm the feature event names in DebugView. Turn it off, relaunch, and confirm no new measured events. Test the diagnostic toggle independently and verify a sanitized test failure in Crashlytics. Use only a test Firebase app when generating deliberate crashes.
4. Start the first baseline after consent, deployment and provider verification. Review the first complete week before comparing retention or changing the event definitions.

[Firebase Analytics for Flutter](https://firebase.google.com/docs/analytics/flutter/get-started) · [Firebase Crashlytics for Flutter](https://firebase.google.com/docs/crashlytics/flutter/get-started)
