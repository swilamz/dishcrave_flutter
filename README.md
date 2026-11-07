# Dishcrave

A Flutter food social platform built in the existing Dishcrave project. The original teal/cream palette, logo, restaurant identities, native sharing, and saved restaurants are preserved. The app now centers on food stories, creators, community discovery, and saved inspiration.

## Run

Open this folder in VS Code, choose an iOS simulator or Android device, and press F5, or run:

```sh
flutter pub get
flutter run
```

Every cold launch shows the animated brand reveal. First launch continues through four swipeable onboarding pages, then welcome. Skip also persists completion. Use **Explore local preview** to enter the functional local app. Later launches restore the preview session. Profile settings can sign out or replay onboarding.

## Working in this build

- Home: interest-ranked photography feed, following feed, follow/unfollow, like/double-tap, comments, native sharing, save posts, restaurant tags.
- Explore: food/category/hashtag/place/creator search, trending by sample engagement, asymmetric photo discovery, creator profiles, restaurant pages.
- Create: native multi-select photo/video library (up to six mixed items per post), swipeable previews, item removal, durable media copies, captions, hashtags, category, optional restaurant/location, preview and publish to this installation.
- Activity: actual local publishing updates, read state, incoming interaction categories with honest empty states.
- Profile: post count/grid, following list, editable avatar/name/username/bio, interests, saved posts and restaurants.
- Restaurant discovery: community stories, locally written reviews/ratings, recommendations, saved places. No cart, checkout or delivery prices.

## Backend status

The original project had **no backend or authentication service**. This build does not invent remote users or claim local data has been uploaded. Login, registration and recovery forms validate input and expose an injectable `AuthRepository`; the default implementation explains that accounts are not connected. Passwords are not stored. Successful login/registration and restored-session navigation are covered using a test repository.

To go live, implement the authentication adapter and secure per-user data APIs, media uploads/storage/transcoding, pagination, real restaurant data, search/recommendations, moderation and push/realtime notifications. See [the architecture and backend plan](docs/SOCIAL_TRANSFORMATION.md).

All local preview data is stored on this device using the existing SharedPreferences stack. Media is copied to application documents. Android picker recovery is handled; iOS photo usage is configured. Video plays on tap and pauses in background/when leaving Create. Mobile file storage currently targets iOS/Android; web needs a separate storage adapter.

## Validation

```sh
flutter analyze
flutter test
flutter build ios --simulator --no-pub
```

Tests cover onboarding completion/skip, session routing, forms, social interactions and persistence, legacy restaurant saves, and compact phone/tablet layouts. Photography sources are recorded in `assets/food/SOURCES.md`.
