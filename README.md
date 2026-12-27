# Dishcrave

A Flutter food social platform built in the existing Dishcrave project. The original teal/cream palette, logo, restaurant identities, native sharing, and saved restaurants are preserved. The app now centers on food stories, creators, community discovery, and saved inspiration.

## Run

Open this folder in VS Code, choose an iOS simulator or Android device, and press F5, or run:

```sh
flutter pub get
flutter run
```

Every cold launch shows the animated brand reveal, then a one-time permissions introduction, then onboarding and sign-in. Guest mode is not available. A restored Firebase session loads the profile from the API. Profile settings can sign out or replay the introduction.

## Working in this build

- Home: cursor-paginated photography and Following feeds, follow/unfollow, like/double-tap, comments, native sharing, saved posts, and restaurant tags. See [feed pagination and profiling](docs/FEED_PERFORMANCE.md).
- Explore: food/category/hashtag/place/creator search, trending by sample engagement, asymmetric photo discovery, creator profiles, restaurant pages.
- Create: native multi-select photo/video library (up to six mixed items per post), swipeable previews, item removal, durable media copies, captions, hashtags, category, optional restaurant/location, preview and publish to this installation.
- Activity: actual local publishing updates, read state, incoming interaction categories with honest empty states.
- Profile: reviewers have their personal profile and preferences. Business context opens the live restaurant profile with approved management controls and private account settings. See [business identity and ownership](docs/BUSINESS_IDENTITY.md).
- Restaurant discovery: community stories, locally written reviews/ratings, recommendations, saved places. No cart, checkout or delivery prices.

## Backend status

The configured app uses Firebase Authentication for login and recovery, Firestore for profile, restaurant, and social records, and the authenticated Node.js service for media and trusted mutations. Reviewer and business actions share the same login. The selected restaurant supplies the public identity for business actions.

All local preview data is stored on this device using the existing SharedPreferences stack. Media is copied to application documents. Android picker recovery is handled; iOS photo usage is configured. Video plays on tap and pauses in background/when leaving Create. Mobile file storage currently targets iOS/Android; web needs a separate storage adapter.

## Validation

```sh
flutter analyze
flutter test
flutter build ios --simulator --no-pub
```

Tests cover onboarding completion/skip, session routing, forms, social interactions and persistence, legacy restaurant saves, and compact phone/tablet layouts. Photography sources are recorded in `assets/food/SOURCES.md`.

## Android release signing

Debug runs need no upload credentials. Release tasks require an upload keystore and
`android/key.properties`. Android already ignores this file and keystores under
`android/`. Keep the keystore outside the repository. Never commit either file.

1. For an existing Play listing, use its registered upload key. For a new listing,
   create an upload key yourself with a JDK. Store its backup and passwords securely.
   The command prompts for secrets.
   ```sh
   keytool -genkeypair -v -keystore "$HOME/dishcrave-upload.jks" -storetype JKS -alias upload -keyalg RSA -keysize 2048 -validity 10000
   ```
2. Create `android/key.properties` privately. Replace each example value. Use an
   absolute path or one relative to `android/`. Shell variables and ~ are not expanded.
   ```properties
   storeFile=/absolute/path/to/dishcrave-upload.jks
   storePassword=replace-locally
   keyAlias=upload
   keyPassword=replace-locally
   ```
3. Run `git check-ignore android/key.properties` before building. On macOS or Linux
   use `chmod 600 android/key.properties`. Install the Android SDK and validate with
   `flutter doctor -v`. Run `flutter build appbundle --release` with the intended
   HTTPS media configuration. Check the bundle certificate using
   `keytool -printcert -jarfile build/app/outputs/bundle/release/app-release.aab`
   against the Play Console upload certificate before distribution.
