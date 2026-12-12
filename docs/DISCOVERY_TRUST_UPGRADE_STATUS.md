# Discovery, trust and production-readiness implementation status

- Reviewed through 1 December 2026.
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
- Restaurant correction submissions enter the secured moderation queue. Independent administrators can apply a verified branch pin, opening-hours text or operating status from the case screen. The form requires a public evidence link, date checked, source type, confidence and branch attestation. The backend validates the listing version and writes the canonical change, customer projection and audit receipt in one transaction. A review-only approval records the decision without changing the listing.

### Reviews and social attribution

- Review detail validation covers taste, value, service, atmosphere, portion and optional recommendation.
- The signed-in restaurant and menu-item summaries calculate customer-only ratings using indexed Firestore counts and sums at one read snapshot. The total includes legacy customer documents with no author-type field. The business-attributed subset is subtracted before computing the result. The menu-item page labels business-authored reviews separately.
- An older backend can fall back to a complete direct server read of up to 100 reviews. An incomplete or offline result does not publish a score. Existing per-item writing and moderation counters still support their management workflows.
- Managers can submit reports about customer-authored reviews. The server independently prevents a manager from deciding a case about their own restaurant, and retains its restrictions on reports against the manager's own content.
- Guest discovery returns only personal/customer-authored reviews and includes review dates.

### Profile pagination, telemetry and reliability

- The personal profile post query classifies authorship before applying the visible page limit, preventing business-authored posts from consuming a personal page.
- Restaurant profiles page customer mentions and restaurant-authored stories independently using the exact Firestore timestamp and document ID. Customer feedback and mentions precede restaurant-authored stories. A page displays up to six posts and skips ineligible records within a bounded scan. The visible posts update on server edits or deletion.
- Analytics and crash diagnostics use the existing Firebase integration with consent/collection controls and privacy-conscious event parameters. No retention baseline or conversion improvement is claimed without production cohort data.
- The existing publishing reliability fixes remain in the tree: expired attachment recovery, cleanup claim/race handling, upload session revalidation and authenticated publication regression coverage.

### Saved places, recommendations, and Activity

- Signed-in users can create, rename and delete private restaurant collections, customize membership, and reopen their saved places. The original saved restaurant list remains available. Collection edits preserve ordering and reject stale revisions. Each account has a private change counter so another device can refresh its list after a write.
- The For You shelf ranks discoverable restaurants using explicit cuisine preferences, related saved places and followed restaurants, plus location or verified data where relevant. Suggestions explain their ranking when evidence is available. A new account gets a directory-based selection with branch diversity.
- Existing Activity delivery respects account preferences for personal and restaurant follows, reviews, and restaurant mentions. Disabled preferences stop new alerts for those categories. They preserve prior Activity records and allow the associated follow, review, or story to complete. Push delivery remains disabled in settings until FCM and APNs are configured.

### Signed-in restaurant privacy

- The signed-in catalog, restaurant profiles, product details and restaurant picker read an allowlisted `publicRestaurants/{id}` projection. Restaurant ownership, evidence submissions, manager IDs and raw menu extraction data stay in restricted records. The underlying review, follower and saved-place paths preserve their existing authorization.
- The projection change trigger re-reads canonical state in a transaction, replaces fields removed from the projection, and deletes the projected record when the listing becomes ineligible. The separate guest API continues to enforce editorial selection and stricter public field limits.
- The reconciliation command defaults to a dry run and checks canonical and projected records in pages of 80. It detects missing, stale and orphaned projections. The repair mode compares both records in a transaction and writes only projections that differ.

## Implementation files by workflow

| Workflow | Main files |
|---|---|
| Search, Places and Map | `lib/restaurant_catalog.dart`, `lib/restaurant_picker.dart`, `lib/restaurant_map.dart`, `lib/restaurant_map_data.dart`, `lib/social_screens.dart`, `lib/business_place_card.dart` |
| Evidence, reviews and corrections | `lib/restaurant_profile_repository.dart`, `lib/restaurant_profile_screen.dart`, `lib/restaurant_menu_provenance.dart`, `lib/restaurant_review_details.dart`, `lib/menu_item_detail.dart`, `lib/safety_report.dart`, `lib/moderation_console.dart`, `backend/src/media/review_summary.js`, `backend/src/media/moderation_reports.js`, `backend/src/media/moderation_cases.js`, `backend/scripts/plan-restaurant-locations.mjs`, `firestore.indexes.json` |
| Filters and recommendations | `lib/restaurant_discovery_filters.dart`, `lib/restaurant_filters_sheet.dart`, `lib/restaurant_opening_schedule.dart`, `lib/restaurant_recommendations.dart`, `lib/restaurant_recommendation_shelf.dart` |
| Saved collections and Activity | `lib/restaurant_collections_repository.dart`, `lib/restaurant_collections_screen.dart`, `lib/business.dart`, `lib/social_connections.dart`, `backend/src/media/restaurant_collections.js`, `backend/src/media/blocks.js`, `backend/src/media/social.js` |
| Public projections and guest entry | `firestore.rules`, `backend/src/media/restaurant_projection.js`, `backend/src/restaurant_projection_function.js`, `backend/src/verification_functions.js`, `backend/scripts/backfill-restaurant-projections.mjs`, `backend/src/media/public_discovery.js`, `backend/src/media/app.js`, `backend/src/media/firebase.js`, `lib/guest_discovery.dart`, `lib/public_discovery_client.dart`, `lib/auth.dart`, `lib/entry.dart` |
| Profile pagination and opt-in telemetry | `lib/firestore_posts.dart`, `lib/profile_post_grid.dart`, `lib/restaurant_profile_repository.dart`, `lib/restaurant_profile_screen.dart`, `lib/product_telemetry.dart`, `lib/telemetry_settings.dart`, `lib/main.dart`, `pubspec.yaml`, `ios/Runner/Info.plist`, `android/app/src/main/AndroidManifest.xml`, `docs/DISCOVERY_MEASUREMENT.md` |
| Translations and tests | `lib/l10n/app_en.arb`, `lib/l10n/app_ar.arb` and generated Flutter localizations, plus the corresponding tests in `test/` and `backend/test/` |

## Confirmed remaining gaps and release blockers

### P0 — projection rollout

The first phase used the released Firestore rules as its baseline and added a single read-only `publicRestaurants/{id}` rule for signed-in accounts with no active closure. The released canonical restaurant rule remains compatible with older clients. The tighter canonical rules in the workspace belong to a later phase.

1. A production dry run found 11 canonical restaurants eligible for projection. The authorized backfill wrote and verified all 11 derived documents. Verification compared document IDs and allowlisted payloads with the current canonical data and checked for restricted fields. Canonical records were preserved.
2. The exact additive rule passed seven isolated emulator checks before deployment. A live anonymous Firestore request returned HTTP 403.
3. The isolated `refreshRestaurantProjection` deployment failed during Artifact Registry activation. The linked Cloud Billing account, Billing for Dishcrave, is closed. The catalog requires an operator refresh after canonical changes until the trigger is active. A read-only reconciliation on 1 December 2026 found all 11 projections current and zero orphans.
4. Once that account is open, deploy the refresh function, reconcile the projection against current canonical records, and verify propagation. Release the remaining media API changes separately so collections can use them.
5. Restrict canonical reads after affected clients have migrated and manager workflows have been verified. The version in this workspace includes those later restrictions as well as unrelated changes.

From `backend`, run the audit with the existing trusted Firebase credentials and `FIREBASE_PROJECT_ID=dishcrave-app` in the backend environment.

```sh
node scripts/backfill-restaurant-projections.mjs dishcrave-app
```

After reviewing and authorizing the live repair, run the command with `--apply`. Only derived `publicRestaurants` documents are eligible for writes. The `orphans` pass checks that a canonical document is still absent before removing the derived entry. Both modes also accept a `demo-dishcrave` project ID with a loopback Firestore emulator.

### P0 — search architecture and data ingestion

- Ranking and filtering remain client-side over fetched pages. The automatic search window covers up to 128 additional listings per activation, and the interface indicates partial coverage. A server-side text index would reduce candidate reads for a much larger directory.
- The code reads reviewed menu, schedule, hours, availability and dietary metadata, but there is not yet a complete trusted admin ingestion/review UI for every evidence type. Filters correctly remain unavailable when supporting evidence is missing.
- Verified correction editing is available locally for branch pins, hours text and operating status. Address, contact, menu, price, duplicate and branch-identity reports retain audited review-only decisions. A corrected hours note clears any old structured schedule. The open-now filter resumes for that listing when a checked structured schedule is available.
- The correction form and backend require a coordinated app and media API release. No live listing was edited to test the workflow.

### P1/P2 — remaining product work

- Named collections are private. Public sharing and collaboration would require user-controlled visibility and invitations.
- Recommendation relevance requires cohort validation. The shelf ranks candidates from loaded directory pages and uses the same category and verified discovery filters.
- FCM/APNs delivery, device-token registration, consent and suppression across clients need staging setup. New promotional or saved-menu alerts have not been enabled.
- The customer-rating endpoints and their three composite indexes are prepared locally. The MacBook media API needs the updated routes and the indexes must finish building in production before it can serve large summaries. The existing catalog projection fields still carry the older combined item counters for backward compatibility.

### Release infrastructure

- Guest discovery requires a hosted HTTPS API, configured base URL and explicit server flag; none was deployed.
- Production map tiles require a licensed provider and compliant attribution/usage limits; no paid provider was enabled.
- Local SQLite-backed media is a development service, not a durable cloud-media deployment. Cloud object storage migration, backup/restore drills and operational monitoring remain separate release work.
- Analytics/crash reporting configuration and symbolication should be verified in a signed release build before relying on production diagnostics.

## Validation

- `flutter pub get` and `flutter gen-l10n` completed. `flutter analyze --no-pub` reported no issues.
- `flutter test --no-pub --concurrency=1 --reporter expanded` passed all **401 tests**, including Arabic search past the first page, authenticated rating responses, verified restaurant corrections, story pagination and account-switch safety.
- `node --test --test-concurrency=1 test/*.test.js` ran under isolated Firebase Auth and Firestore emulators for `demo-dishcrave`. All **195 tests** in the staged discovery tree passed. The earlier full workspace run passed **198 tests**, including three waitlist tests outside this change.
- The customer-rating follow-up passed all **201 backend tests** after correcting the rapid-edit fixture to use the saved review timestamp. The regression exercises the five-second boundary and confirms that an accepted edit preserves the review count.
- The full backend suite includes authenticated publishing, upload expiry and retry, private collections, projection isolation, moderation, notification preferences and storage backup integrity.
- `npm --prefix backend run functions:build`, the isolated refresh function build and `git diff --check` completed. The function manifest specifies the default database, `restaurants/{restaurantId}`, and `europe-west1`.
- The packaged refresh handler passed create, update, repeated-event and withdrawal checks against the Firestore emulator.
- The reconciliation follow-up passed five unit tests and 48 Firestore integration tests. A separate CLI rehearsal used 81 canonical fixtures and verified the page cursor, dry-run behavior, repair, orphan removal and a second run with zero writes.
- Production rollout-specific checks covered authenticated fixture reads, legacy reads, rejected anonymous and closing-account reads, rejected ordinary and administrator client writes, the derived catalog comparison, and live anonymous denial.
- The feed regression fixture returned 13 documents for its initial request instead of the earlier 50. The discovery catalog reads 32 documents per requested page. These are query sizes. No production performance or retention improvement has been measured.
- The restaurant story update passed 50 focused Flutter tests and 22 isolated Firestore emulator tests. Fixtures cover tied timestamps, paging back past a deleted cursor, live removal of a visible post, and separate customer and restaurant content. The live index configuration includes both sort directions for each restaurant post query.
- The verified-correction workflow passed 14 focused Flutter tests and 20 Firestore emulator tests in a serial rerun. The Arabic 320-pixel layout test submits localized coordinates, preserves a rejected draft and reads the applied value from the audit trail. Backend tests cover conflicts of interest, stale listings, unsafe evidence, exact retries, and competing decisions. Earlier concurrent suite runs encountered emulator transaction lock timeouts under memory pressure.

## Device verification

The physical target was `bodda`, iPhone 14 Pro on iOS 27.2, UDID `00008120-0011754421F0201E`.

- The signed profile build with restaurant story pagination completed in **101.9 seconds** with the workspace's media configuration and passed signature verification. An unsigned release compilation passed before the latest search and rating changes.
- `devicectl` installed bundle `com.dishcrave.dishcraveFlutter` in place. Two foreground launches matched the installed bundle and produced sustained processes `82358` and `82363`. Both Home captures showed the loaded Pizza Minouche photo, author avatar and restaurant tag.
- The preceding signed build opened the real Margherita Small pizza review page on Bodda and displayed the new customer-specific empty state. Larger numeric summaries passed emulator tests and require the API and index rollout before live verification.
- Before rollout, a Device Hub capture showed Places reporting a catalog load failure. After the additive rule went live, the user confirmed that retrying Places returned results. The next device capture showed Home with loaded media.
- Restaurant story pagination, search, filters, directions, bookmarking, collection synchronization and the complete signed-in discovery flow remain unverified on the physical device. Automated tests use fixtures. Device checks preserved live posts and draft data.

## Change-management constraints

- Production changes were limited to the authorized catalog projection backfill and the additive Firestore read rule. Canonical restaurant documents and older-client rules were preserved.
- The Functions deployment stopped on the Google Cloud billing guard before function creation. Billing accounts and payment settings were preserved.
- Existing branch history was preserved. The waitlist and promotional work are outside the discovery changes.
- Waitlist website, promotional assets, Firebase configuration and unrelated uncommitted work were preserved.
- Inspect the worktree and use an exact scope when staging any future waitlist or Firebase deployment changes.
