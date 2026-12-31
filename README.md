# Dishcrave

Dishcrave is a Flutter food community. People share stories, follow creators and restaurants, review dishes, and get suggestions through Taste Match and DishPick.

## Architecture

- Firebase Authentication identifies the signed-in account. Firestore stores profiles, follows, posts, feedback and notifications. Local preferences and drafts are device-specific.
- The [Node media service](docs/MEDIA_SERVER.md) runs on the VPS behind Cloudflare Tunnel. It stores uploads and verifies Firebase tokens. It serves shared lists through `POST /v1/community/read` and live NDJSON through `POST /v1/community/watch`. Personal blocks work in both directions. A restaurant keeps its public identity when its manager is blocked.
- Verified restaurant managers can update details immediately. A proposed name stays private until an independent administrator approves it in Business verification → Name changes.
- Authors can edit posts and comments for ten minutes. They can delete them later. The server enforces the deadline.

## Development

Install Flutter 3.47.9, Node 24, Java 21, FFmpeg and Firebase CLI 15.35.0. Install dependencies from the repository root.

```sh
flutter pub get --enforce-lockfile
npm --prefix backend ci
npm --prefix backend/waitlist-worker ci
```

For a configured environment, supply the authenticated media service URL at build time.
Use HTTPS for release builds. Never include service-account keys in the Flutter app.
The default entry point uses the Firebase configuration bundled for the platform.
Changing the media URL alone does **not** switch Firebase projects.

```sh
flutter run --dart-define=MEDIA_SERVER_BASE_URL="$MEDIA_SERVER_BASE_URL"
```

Guest discovery is optional and requires an explicit public discovery endpoint.
A restored account needs a confirmed profile read. Retry or sign out if loading fails.

## Local checks

Use isolated demo emulators. Do not supply live credentials. The backend suite uses
temporary local databases. Run test files serially to avoid collisions.

```sh
flutter analyze --no-pub
flutter test --no-pub --concurrency=2
(
  cd backend
  firebase emulators:exec --project demo-dishcrave --only firestore,auth \
    --config ../firebase.emulators.json 'node --test --test-concurrency=1 test/*.test.js'
)
npm --prefix backend/waitlist-worker test
```

The app workflow runs on pull requests, pushes to main and manual dispatch.
See the [review report](docs/PROFILE_INTEGRITY_REVIEW.md), [username audit and rollout](docs/PROFILE_HANDLES.md),
[business identity guide](docs/BUSINESS_IDENTITY.md) and [photo credits](assets/food/SOURCES.md).

## Release order

Stage the API and indexes first. Check proxy support for streaming responses and keep
the previous rules only during preparation. Ship compatible clients and require an
upgrade before enforcing the new rules. Older clients query shared collections directly.
Once enforcement is enabled those queries are denied. Do not restore broad reads as a
fallback. Follow the separate username cutover checklist before enabling claims.
No hosted rollout is part of these local changes.

## Android device testing

Use the Android SDK with platform 36, build tools 36.0.0, NDK 28.2.13676358,
and JDK 21. Check that the HTTPS media server (`https://media.dishcrave.online/health`)
responds on the phone.

Run `scripts/build-android-test.sh` from the repository root. It uses the local
`.team/media-url.json` or an explicit `MEDIA_SERVER_BASE_URL` HTTPS override.
Install the resulting APK on a connected test device with
`adb install -r build/app/outputs/flutter-apk/app-profile.apk`.

This profile APK uses the local debug certificate and the real Dishcrave Firebase
project. Use a test account. For Google sign-in, register the certificate's SHA-1
and SHA-256 against `com.dishcrave.dishcrave_flutter` in Firebase project settings.
Check the certificate with `apksigner verify --print-certs <apk>`. Refresh
`android/app/google-services.json` after OAuth changes and rebuild. Use the same
signing key for updates. Keep test APKs private.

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
