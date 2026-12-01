# Discovery, trust and production-readiness implementation status

- Reviewed on 30 November 2026.
- Project `swilamz/dishcrave_flutter` on `feature/alexandria-live-restaurants`, baseline `be7d6e6`.
- The first catalog rollout is live on `dishcrave-app` with 11 verified projections and an authenticated read rule. The closed billing account blocks automatic refresh.

This report distinguishes code that exists and was tested from features that remain gated, incomplete or dependent on a migration. The working tree also contains earlier waitlist website, promotional, Firebase and publishing-reliability work; those changes were preserved and were not treated as part of this discovery-only scope.

## Implemented in the current working tree

### Restaurant catalog, search and map

- The restaurant catalog reads bounded Firestore pages (32 rows per page), uses document-ID cursors, deduplicates rows and reports partial/cached/error states instead of presenting an early empty result as final.
- Search supports English and Arabic normalization, published menu names and fuzzy matching. Explore, guest discovery and the restaurant picker now search up to four additional pages automatically when a search or filter becomes active. Subsequent keystrokes reuse the loaded pages. The user can continue from the same cursor when more pages remain.
- The claim picker uses the indexed `claimable` field with ascending document IDs. A read-only live query verified that both the first and subsequent cursor requests work with the deployed index configuration.
- The map uses the same canonical catalog as search. Pins are withheld unless branch coordinates match complete `locationEvidence`: canonical address, WGS84 latitude/longitude, HTTPS source, allowed source type, high/medium confidence, method, reviewer and a non-future checked date.
- Google Place IDs are used for directions only when `placeIdEvidence` matches the current branch address and ID and has the same evidence quality. Otherwise directions fall back to verified coordinates or the encoded address.
- `planRestaurantLocations` and `planRestaurantPlaceIds` create review-only before/after proposals. They do not write Firestore. No coordinate or Place ID was invented or applied to production.
- Release map tiles require an explicitly configured `MAP_TILE_URL`; the public OSM tile service is not silently selected as a commercial production provider.

### Guest discovery

- A separate read-only `PublicDiscoveryClient` has no Firebase token source and accepts only HTTPS in release builds.
- The backend guest API is gated by `PUBLIC_DISCOVERY_ENABLED=true` and only returns explicitly selected `publicDiscovery` restaurants with active and approved/unclaimed status.
- Public fields are allowlisted. Location source URLs and menu/research/evidence URLs have query strings and fragments removed. Reviewer names and internal verification methods are not exposed.
- Guest reviews are separately editorially approved, limited to personal/customer-authored reviews, sorted newest first and returned with their date. Business-authored reviews are not presented as independent customer endorsements.
- Safe menu freshness/coverage, hours, schedules, availability and evidenced dining/dietary options are projected when valid source/check metadata exists.
- Guest save/review actions preserve the restaurant context through the sign-in prompt.
- **Activation blocker:** no public discovery host or release `PUBLIC_DISCOVERY_BASE_URL` was configured, and the server flag was not enabled or deployed. The current `.team/media-url.json` contains only `MEDIA_SERVER_BASE_URL`; it has no `PUBLIC_DISCOVERY_BASE_URL` or `MAP_TILE_URL`. Guest entry therefore remains unavailable in the ordinary device build until an approved staging/production host is configured.

### Data quality and correction workflow

- Restaurant profiles can expose separate business-owner verification, branch-location evidence, menu provenance and listing freshness rather than treating one verification flag as proof of every field.
- Future-dated verification timestamps are rejected. Menu freshness becomes unconfirmed if the menu was updated after its last check.
- Budget filtering uses the lowest published EGP menu-item price and explains that this is not an average meal cost.
- Availability, dining and dietary filters require matching evidence; open-now requires a checked local schedule. Unknown hours/status are not inferred.
- Restaurant correction submissions enter the secured moderation queue; decisions are administrator-authorized and audited. **Approval records the accepted suggestion but does not automatically overwrite canonical restaurant fields.** A trusted catalog operator still needs to apply the approved change through the controlled catalog process.

### Reviews and social attribution

- Review detail validation covers taste, value, service, atmosphere, portion and optional recommendation.
- The signed-in restaurant review list keeps business-authored reviews distinguishable from personal reviews. The customer-rating summary excludes business-authored rows and reads at most 101 documents; if more than 100 exist, it suppresses the summary rather than publishing a partial or mixed score.
- Managers can submit reports about customer-authored reviews. The server independently prevents a manager from deciding a case about their own restaurant, and retains its restrictions on reports against the manager's own content.
- Guest discovery returns only personal/customer-authored reviews and includes review dates.
- Menu-item review counters still use the existing shared aggregate model; historical business-authored item reviews may be included in those counters. A verified customer-only item-rating aggregate requires a controlled backfill/recalculation and is not claimed complete.

### Profile pagination, telemetry and reliability

- The personal profile post query classifies authorship before applying the visible page limit, preventing business-authored posts from consuming a personal page.
- Analytics and crash diagnostics use the existing Firebase integration with consent/collection controls and privacy-conscious event parameters. No retention baseline or conversion improvement is claimed without production cohort data.
- The existing publishing reliability fixes remain in the tree: expired attachment recovery, cleanup claim/race handling, upload session revalidation and authenticated publication regression coverage.

### Saved places, recommendations, and Activity

- Signed-in users can create, rename and delete private restaurant collections, customize membership, and reopen their saved places. The original saved restaurant list remains available. Collection edits preserve ordering and reject stale revisions. Each account has a private change counter so another device can refresh its list after a write.
- The For You shelf ranks discoverable restaurants using explicit cuisine preferences, related saved places and followed restaurants, plus location or verified data where relevant. Suggestions explain their ranking when evidence is available. A new account gets a directory-based selection with branch diversity.
- Existing Activity delivery respects account preferences for personal and restaurant follows, reviews, and restaurant mentions. Disabled preferences stop new alerts for those categories. They preserve prior Activity records and allow the associated follow, review, or story to complete. Push delivery remains disabled in settings until FCM and APNs are configured.

### Signed-in restaurant privacy

- The signed-in catalog, restaurant profiles, product details and restaurant picker read an allowlisted `publicRestaurants/{id}` projection. Restaurant ownership, evidence submissions, manager IDs and raw menu extraction data stay in restricted records. The underlying review, follower and saved-place paths preserve their existing authorization.
- The projection change trigger re-reads canonical state in a transaction, replaces fields removed from the projection, and deletes the projected record when the listing becomes ineligible. The separate guest API continues to enforce editorial selection and stricter public field limits.
- The local backfill command reads at most 80 canonical documents per page and defaults to a dry run. It requires a loopback Firestore emulator and an explicit demo project.

## Implementation files by workflow

| Workflow | Main files |
|---|---|
| Search, Places and Map | `lib/restaurant_catalog.dart`, `lib/restaurant_picker.dart`, `lib/restaurant_map.dart`, `lib/restaurant_map_data.dart`, `lib/social_screens.dart`, `lib/business_place_card.dart` |
| Evidence, reviews and corrections | `lib/restaurant_profile_repository.dart`, `lib/restaurant_profile_screen.dart`, `lib/restaurant_menu_provenance.dart`, `lib/restaurant_review_details.dart`, `lib/menu_item_detail.dart`, `lib/safety_report.dart`, `lib/moderation_console.dart`, `backend/src/media/moderation_reports.js`, `backend/src/media/moderation_cases.js`, `backend/scripts/plan-restaurant-locations.mjs` |
| Filters and recommendations | `lib/restaurant_discovery_filters.dart`, `lib/restaurant_filters_sheet.dart`, `lib/restaurant_opening_schedule.dart`, `lib/restaurant_recommendations.dart`, `lib/restaurant_recommendation_shelf.dart` |
| Saved collections and Activity | `lib/restaurant_collections_repository.dart`, `lib/restaurant_collections_screen.dart`, `lib/business.dart`, `lib/social_connections.dart`, `backend/src/media/restaurant_collections.js`, `backend/src/media/blocks.js`, `backend/src/media/social.js` |
| Public projections and guest entry | `firestore.rules`, `backend/src/media/restaurant_projection.js`, `backend/src/restaurant_projection_function.js`, `backend/src/verification_functions.js`, `backend/scripts/backfill-restaurant-projections.mjs`, `backend/src/media/public_discovery.js`, `backend/src/media/app.js`, `backend/src/media/firebase.js`, `lib/guest_discovery.dart`, `lib/public_discovery_client.dart`, `lib/auth.dart`, `lib/entry.dart` |
| Profile pagination and opt-in telemetry | `lib/firestore_posts.dart`, `lib/profile_post_grid.dart`, `lib/product_telemetry.dart`, `lib/telemetry_settings.dart`, `lib/main.dart`, `pubspec.yaml`, `ios/Runner/Info.plist`, `android/app/src/main/AndroidManifest.xml`, `docs/DISCOVERY_MEASUREMENT.md` |
| Translations and tests | `lib/l10n/app_en.arb`, `lib/l10n/app_ar.arb` and generated Flutter localizations, plus the corresponding tests in `test/` and `backend/test/` |

## Confirmed remaining gaps and release blockers

### P0 — projection rollout

The first phase used the released Firestore rules as its baseline and added a single read-only `publicRestaurants/{id}` rule for signed-in accounts with no active closure. The released canonical restaurant rule remains compatible with older clients. The tighter canonical rules in the workspace belong to a later phase.

1. A production dry run found 11 canonical restaurants eligible for projection. The authorized backfill wrote and verified all 11 derived documents. Verification compared document IDs and allowlisted payloads with the current canonical data and checked for restricted fields. Canonical records were preserved.
2. The exact additive rule passed seven isolated emulator checks before deployment. A live anonymous Firestore request returned HTTP 403.
3. The isolated `refreshRestaurantProjection` deployment failed during Artifact Registry activation. The linked Cloud Billing account, Billing for Dishcrave, is closed. The catalog is a snapshot and requires a controlled refresh after canonical changes until the trigger is active.
4. Once that account is open, deploy the refresh function, reconcile the projection against current canonical records, and verify propagation. Release the remaining media API changes separately so collections can use them.
5. Restrict canonical reads after affected clients have migrated and manager workflows have been verified. The version in this workspace includes those later restrictions as well as unrelated changes.

### P0 — search architecture and data ingestion

- Ranking and filtering remain client-side over fetched pages. The automatic search window covers up to 128 additional listings per activation, and the interface indicates partial coverage. A server-side text index would reduce candidate reads for a much larger directory.
- The code reads reviewed menu, schedule, hours, availability and dietary metadata, but there is not yet a complete trusted admin ingestion/review UI for every evidence type. Filters correctly remain unavailable when supporting evidence is missing.
- Correction approval is an audited moderation decision, not an automatic canonical-data update.

### P1/P2 — remaining product work

- Named collections are private. Public sharing and collaboration would require user-controlled visibility and invitations.
- Recommendation relevance requires cohort validation. The shelf ranks candidates from loaded directory pages and uses the same category and verified discovery filters.
- FCM/APNs delivery, device-token registration, consent and suppression across clients need staging setup. New promotional or saved-menu alerts have not been enabled.
- Restaurant-profile authored-story/mention views still have bounded limits and client-side filtering; a fully cursor-based profile-content paginator remains future work.
- Menu-item review aggregates need a customer-only historical recalculation if they are to be marketed as customer ratings.

### Release infrastructure

- Guest discovery requires a hosted HTTPS API, configured base URL and explicit server flag; none was deployed.
- Production map tiles require a licensed provider and compliant attribution/usage limits; no paid provider was enabled.
- Local SQLite-backed media is a development service, not a durable cloud-media deployment. Cloud object storage migration, backup/restore drills and operational monitoring remain separate release work.
- Analytics/crash reporting configuration and symbolication should be verified in a signed release build before relying on production diagnostics.

## Validation

- `flutter pub get` and `flutter gen-l10n` completed. `flutter analyze --no-pub` reported no issues.
- `flutter test --no-pub --concurrency=2 --reporter expanded` passed all **391 tests**, including Arabic search for a match on the fifth page and cancellation of queued reads when the search is cleared.
- `node --test --test-concurrency=1 test/*.test.js` ran under isolated Firebase Auth and Firestore emulators for `demo-dishcrave`. All **195 tests** in the staged discovery tree passed. The earlier full workspace run passed **198 tests**, including three waitlist tests outside this change.
- The full backend suite includes authenticated publishing, upload expiry and retry, private collections, projection isolation, moderation, notification preferences and storage backup integrity.
- `npm --prefix backend run functions:build`, the isolated refresh function build and `git diff --check` completed. The function manifest specifies the default database, `restaurants/{restaurantId}`, and `europe-west1`.
- The packaged refresh handler passed create, update, repeated-event and withdrawal checks against the Firestore emulator.
- Production rollout-specific checks covered authenticated fixture reads, legacy reads, rejected anonymous and closing-account reads, rejected ordinary and administrator client writes, the derived catalog comparison, and live anonymous denial.
- The feed regression fixture returned 13 documents for its initial request instead of the earlier 50. The discovery catalog reads 32 documents per requested page. These are query sizes. No production performance or retention improvement has been measured.

## Device verification

The physical target was `bodda`, iPhone 14 Pro on iOS 27.2, UDID `00008120-0011754421F0201E`.

- The latest signed profile build completed in **110.8 seconds** with the workspace's media configuration. An unsigned release compilation passed before the latest search changes.
- `devicectl` installed bundle `com.dishcrave.dishcraveFlutter` in place. The first and second foreground launches matched the installed bundle and produced sustained processes `77190` and `77194`.
- Both captures from the latest build showed the signed-in Home Feed with a loaded photo, avatar and restaurant tag. An earlier rollout build also showed the existing Create draft after relaunch.
- Before rollout, a Device Hub capture showed Places reporting a catalog load failure. After the additive rule went live, the user confirmed that retrying Places returned results. The next device capture showed Home with loaded media.
- Search, filters, directional navigation, creating a bookmark, collection synchronization and the complete signed-in discovery flow remain unverified on the physical device. Automated tests use fixtures. Device checks preserved live posts and draft data.

## Change-management constraints

- Production changes were limited to the authorized catalog projection backfill and the additive Firestore read rule. Canonical restaurant documents and older-client rules were preserved.
- The Functions deployment stopped on the Google Cloud billing guard before function creation. Billing accounts and payment settings were preserved.
- Existing branch history was preserved. The waitlist and promotional work are outside the discovery changes.
- Waitlist website, promotional assets, Firebase configuration and unrelated uncommitted work were preserved.
- Inspect the worktree and use an exact scope when staging any future waitlist or Firebase deployment changes.
