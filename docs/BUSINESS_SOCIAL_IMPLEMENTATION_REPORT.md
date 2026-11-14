# Dishcrave business and cloud social implementation

Local project: `/Users/swilam/Documents/Codex/dishcrave_flutter`.

This implementation uses the current local Flutter app, Firebase Authentication, Cloud Firestore and the existing MacBook Node media server. No repository fetch, branch switch, reset or push was performed. Existing unrelated local changes were preserved.

## Implemented experience

### Business signup and verification

The existing Business Owner profile onboarding now enters the Dashboard tab. A dedicated restaurant application prefills the details and branding already collected by onboarding. It collects restaurant name, category, description, business contacts, applicant, address/location, opening hours, ownership-evidence details, logo, cover and optional menu images.

A saved private draft also has a Dashboard summary with the actual name/logo, completion progress and a continue-setup action. Users can save an incomplete private draft, review their information, upload branding through the authenticated media service, and submit. Drafts do not appear in restaurant discovery. Submission persists the application and a pending restaurant together. The completion screen uses the uploaded logo and actual name, shows verification pending, and returns to Dashboard. Duplicate pending/approved submissions are rejected. Rejected/changes-requested applications can be revised and resubmitted.

Verification states are separate from the personal account kind. Only a trusted `admin: true` Firebase custom claim can approve, reject or request changes. Decisions store the administrator UID, decision, note and timestamp in an audit subcollection. Clients cannot write membership or verification fields. Approval updates the restaurant and creates a private owner Activity notification. Only approved restaurants show the verified badge.

Administrator configured at the user's request: `abdoswilam79@gmail.com`, resolved to Firebase UID `L1TlN7hY2lTCP7HiGtKMdomGbmx1`. The app refreshes the token when entering Settings; its Business verification menu is visible only to an administrator. Backend authorization is checked again for every decision.

### Approval emails

A durable, private Firestore outbox entry is created atomically with each successful submission. The existing Node server runs a bounded email worker with a lease, retries and a stable provider idempotency key. A job is marked sent only after a successful provider response containing a message ID.

The configured recipient in code is the requested `aboswilam400@gmail.com`. No actual email was sent during testing. The supplied Gmail address identifies the administrator; it does not configure an outgoing email service.

Remaining configuration: a Resend API key, a verified sending domain/address, and a secure hosted/deep-link review URL. See `backend/.env.media.example`. The in-app approval interface already works through Settings → Business verification. An external email review-link destination is not yet hosted or registered by this change; it must be connected before enabling delivery.

### Dashboard and restaurant profiles

Reviewer navigation remains Home / Explore / Create / Activity / Profile. Business navigation uses Home / Dashboard / Create / Activity / Profile with the storefront icon. Home stays the community feed; its discovery action still opens Explore for business users.

The Dashboard reads genuine restaurant data and has:

- Uploaded logo, restaurant name, status and location.
- Completion progress based on logo, cover, description, address, hours, menu and contact completion.
- Last 7 / 30 / 90 days filters.
- Profile views, restaurant saves, tagged posts and directions metrics.
- Recent mentions, top recent mentions, customer feedback and follower count/list.
- Restaurant profile editing, menu-image replacement and restaurant-photo management.

Views, saves and directions are authenticated, deduplicated visitor events (one event per user/type/UTC day). Manager events are excluded. These counters start from implementation; historical events are not invented or backfilled. Tagged-post totals use Firestore count queries. Analytics are manager-only.

Public restaurant profiles display cover, logo, name, server-controlled verified badge, category, address, description, hours, menus/photos, mentions, reviews, followers and visitor follow/save actions. Directions open Apple Maps. Restaurant reviews persist on the server; owners cannot review themselves. Managers cannot edit or delete another author's post.

The post composer now has a separate stable `businessRestaurantId` tag, alongside the existing numeric sample-restaurant ID. These references survive publication and post editing. Feed restaurant tags open the business profile. No restaurant is inferred by matching a display name.

Recent/top mentions are bounded to the latest 50 tagged posts, filtered to the selected period. Recent shows up to 20, top shows up to 5. Top ranking uses actual Firestore like/comment aggregates, cached for one minute with bounded concurrency. These are top *recent* mentions, not an all-history ranking. Mention rows include author navigation, thumbnail, caption, timestamp, likes/comments and post navigation.

### Cloud following

Firestore is authoritative for authenticated real accounts:

- `users/{uid}/following/{targetUid}` and `users/{targetUid}/followers/{uid}`.
- `users/{uid}/followingRestaurants/{restaurantId}` and `restaurants/{restaurantId}/followers/{uid}`.
- Trusted counts in `publicProfiles/{uid}` and `restaurants/{restaurantId}`.

A server transaction validates the target, creates/deletes both edges, updates counts and creates any new notification. Following a restaurant and following its owner are separate. Self-following and following one's managed restaurant are rejected. Duplicate requests do not inflate counts. Real user targets are checked against Firebase Authentication.

The store uses live listeners, optimistic feedback with rollback, pending-operation guards, listener disposal and account cleanup. Following feed queries are made against followed author IDs and business restaurant IDs in bounded Firestore query groups, rather than only filtering the latest community page. Followers/following lists load in 30-record increments. Own Following has separate people and restaurant views; restaurant follower lists use the same clickable user rows.

Valid legacy UID relationships are migrated through the authenticated server. Unresolved/offline migration entries remain in an account-scoped retry queue. Demo names and fictional IDs are not converted into real Firebase relationships. SharedPreferences is not the source of truth for real cloud follows.

### Activity and notification preferences

Follow notifications identify the follower by Firebase UID, display name and username, resolve the current avatar through the existing avatar component, show a relative timestamp, and open the correct profile. Restaurant follow notifications name the restaurant and are routed to its trusted managers.

Notifications are persisted at `users/{recipientUid}/notifications/{notificationId}` and listened to in the existing Activity screen, newest first. The initial page has 30 entries; historical pages are explicitly loaded. Notifications are private to their recipient. Actor, target and timestamps are server-controlled. Stable IDs and a 24-hour refollow cooldown prevent repeated follow/unfollow notification spam.

Read state and the unread counter update atomically through the authenticated server. `users/{uid}/socialCounters/notifications` provides the badge total independently of the loaded notification page. Mark all read processes bounded pages; duplicate read requests do not decrement twice. Unfollowing does not create an additional notification.

Verification, restaurant-mention and review Activity records share this infrastructure. Notification preferences persist privately in Firestore for social and business categories. In-app history remains available independently of push delivery.

### Push status

FCM/APNs delivery is not configured in the current app. No push permission request, token registration or live push delivery is claimed. The settings screen states that phone push is unavailable while Activity notifications remain available. Optional push delivery still requires Firebase Messaging/APNs setup, token handling and tested server sending that respects the stored preferences.

### Brand and localization

The dark-mode correction is included: neutral dark-gray surfaces, original deep teal `#055052` shared with light mode, and no added circular icon backplates. Filled controls retain contrasting symbols. Existing avatar press feedback and navigation guards remain in use.

Submission forms validate email, phone and minimum required detail locally, then the server validates again. New business/social copy is generated from English/Arabic ARB resources. Restaurant/user names, captions, evidence and reviews remain user content. The new settings screens were physically inspected in English/Arabic and light/dark appearance. Arabic uses the existing RTL infrastructure.

## Verification

The initial phone draft retry showed an error; the updated build subsequently saved the private draft successfully. The original error was not reproducible on that successful retry. No real business application was submitted or approved during the phone test.

- `flutter analyze`: clean.
- Flutter tests: 68 passed; final result recorded in `/tmp/business-tests-final.log`.
- Firestore emulator social/security tests: 10 passed, including follow persistence, counts, duplicate protection, self-follow rejection, separate restaurant follows, private notifications, protected preferences, approval authorization, private incomplete drafts, read-state idempotency and unread totals beyond a single page.
- Media/backend tests: 4 passed, including real processing, authorization, restart persistence, avatar protection and restaurant-branding persistence/ownership.
- Live authenticated two-account test: follow/unfollow persistence, duplicate prevention, self-follow rejection, recipient notification privacy, real-time recipient listener and read state/counter passed. Disposable accounts and records were removed.
- Live business integration test: private partial draft, logo/cover upload, pending persistence, queued email, duplicate rejection, denied owner self-approval, authorized administrator approval, owner verification notification and logo retrieval passed. The disposable business, email queue, audit history, images and account were removed. No external email was sent.
- Firestore rules and indexes were compiled and deployed to `dishcrave-app`.
- Bodda was detected through `flutter devices`. The real business account was opened by the user; its Dashboard routing, retained session, form text input and successful private draft save were tested on the phone. The final installed build was left on its actual private-draft Dashboard, showing the uploaded logo, name and 14% completion. A profile build was installed and opened. Home/Profile navigation, dark icon treatment, administrator Settings access, approval-queue access, and notification-preference persistence were inspected. English/Arabic and light/dark settings were checked; original preferences were restored.

Physical limitations: a complete business submission/approval sequence was not entered through the phone UI because the real application still lacks required business details, cover and ownership evidence. Its private draft save was verified on the phone. That workflow was tested through authenticated live clients and backend/emulator checks. No second physical iPhone or push delivery was tested. Business-form focus, forwarded text entry, clearing the temporary test text and keyboard traversal were verified. The on-screen software-keyboard animation and full Arabic typing were not exhaustively tested. Tactile haptic strength cannot be judged remotely.

I've set up prototype Security Rules to keep the data in Firestore safe. They are designed to be secure for authenticated private notifications, owner-scoped preferences, manager-only analytics, server-controlled follow mutations and administrator-only verification. However, you should review and verify them before broadly sharing your app. If you'd like, I can help you harden these rules.

## Additional sign-in correction

The final physical check exposed a pre-existing Google browser-callback failure (missing initial state). Mobile Google sign-in now uses the official native `google_sign_in` SDK and exchanges its ID token for a Firebase credential. Initialization is shared, cancellation is handled separately, anonymous linking preserves identity, and a stale non-anonymous account is not silently linked. Web keeps Firebase popup authentication. The existing iOS OAuth callback scheme is preserved and its native client ID is configured from the project's existing Firebase configuration.

Three added tests cover credential sign-in, anonymous identity retention and cancellation. Native SDK completion on the phone remains to be verified without discarding the current business session. References: [Firebase's Flutter authentication guidance](https://firebase.google.com/docs/auth/flutter/federated-auth) and [the official iOS plugin setup](https://pub.dev/packages/google_sign_in_ios).

## Server and build instructions

The existing media server is also the trusted social/business API; no second server was introduced.

```sh
cd /Users/swilam/Documents/Codex/dishcrave_flutter/backend
npm run media:start
```

It uses the existing private `.env` and Firebase Admin credentials. Persistent media remains under `/Users/swilam/DishcraveMedia`, outside the project. Health: `http://127.0.0.1:8080/health`. The iPhone build uses the current LAN address `http://192.168.100.39:8080`. The current server session writes status to `/Users/swilam/DishcraveMedia/logs/server.log` and errors to `/Users/swilam/DishcraveMedia/logs/server-error.log`. The MacBook must remain reachable on the same network. This is development hosting; it is not a publicly available cloud service.

```sh
cd /Users/swilam/Documents/Codex/dishcrave_flutter
/Users/swilam/Documents/flutter/bin/flutter run --profile -d 00008120-0011754421F0201E --dart-define=MEDIA_SERVER_BASE_URL=http://192.168.100.39:8080
```

For rule tests, Java 21 and the Firebase emulator tooling were installed locally. From `backend`, run the social suite under a Firestore emulator using the demo project `demo-dishcrave`. `npm run social:test` alone expects `FIRESTORE_EMULATOR_HOST` to already be set.

## Exact local files changed for this work

Flutter/UI:

- `lib/firebase_auth_repository.dart` (native Google sign-in correction)
- `lib/auth.dart` (localized Google failure message)
- `ios/Runner/Info.plist`, `ios/Runner/Info-Debug.plist` (Google native client configuration)
- `lib/app_preferences.dart`
- `lib/brand_icons.dart`
- `lib/business.dart` (new)
- `lib/cloud_social.dart` (new)
- `lib/social_connections.dart` (new)
- `lib/post_engagement.dart` (new)
- `lib/composer.dart`
- `lib/firestore_posts.dart`
- `lib/local_media_client.dart`
- `lib/post_management.dart`
- `lib/post_widgets.dart`
- `lib/profile.dart`
- `lib/profile_setup.dart`
- `lib/public_profile.dart`
- `lib/social_models.dart`
- `lib/social_screens.dart`
- `lib/social_store.dart`
- `lib/l10n/app_en.arb`
- `lib/l10n/app_ar.arb`
- `lib/l10n/app_localizations.dart` (generated)
- `lib/l10n/app_localizations_en.dart` (generated)
- `lib/l10n/app_localizations_ar.dart` (generated)
- `pubspec.yaml`, `pubspec.lock` (maps launching dependency)

Backend/security:

- `backend/.env.media.example`
- `backend/package.json`, `backend/package-lock.json` (emulator test tooling)
- `backend/src/media/app.js`
- `backend/src/media/firebase.js`
- `backend/src/media/server.js`
- `backend/src/media/social.js` (new)
- `firestore.rules`
- `firestore.indexes.json`

Tests/reports:

- `test/google_auth_flow_test.dart` (new)
- `test/avatar_polish_test.dart` (dark icon expectation)
- `test/business_features_test.dart` (new)
- `test/local_media_client_test.dart` (account-switch request protection)
- `test/profile_setup_test.dart` (business Dashboard routing)
- `backend/test/media.test.js`
- `backend/test/social.test.js` (new)
- `backend/tools/live-social-smoke.mjs` (new, explicit opt-in)
- `backend/tools/live-business-smoke.mjs` (new, explicit opt-in)
- `docs/BUSINESS_SOCIAL_IMPLEMENTATION_REPORT.md` (this report)

The pre-existing local `ios/Runner/Base.lproj/Main.storyboard` change was preserved; it is not part of this implementation.

## Remaining scope and configuration

1. Connect an email provider, verified sender and secure external review URL. Actual email delivery has not been tested.
2. Configure and implement optional FCM/APNs push; actual push delivery has not been tested.
3. Complete a dedicated physical-phone business onboarding/upload/approval acceptance pass with a business test account.
4. The current model supports one primary restaurant per owner. Server-controlled `managerUids` leaves room for future manager/branch management; no manager-invitation interface is exposed.
5. Explore currently browses a bounded restaurant page (30) and the composer offers up to 50 restaurant tags. Larger directories will need cursor pagination and indexed search. Existing numeric demonstration restaurants remain separate from real business records.
6. Top mentions are bounded recent rankings with a short count cache, as described above. Historical analytics start at instrumentation time.
