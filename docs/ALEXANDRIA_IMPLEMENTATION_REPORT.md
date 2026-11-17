# Alexandria live directory, item reviews and Create refinement

Implementation and verification: 17 November 2026. Local workspace only; no Git fetch, pull, reset, clone, or automatic merge.

## Implemented and deployed

- Added 10 unclaimed listings to the existing live `dishcrave-app` Firestore `restaurants` collection. There are now 11 restaurant records, including the original owner-managed Starbucks.
- Added 44 source-documented, partial menu entries using the existing structured menu schema. Twelve have source-listed EGP prices; 32 prices remain null. These are not ten complete, independently confirmed current branch menus.
- Implemented authenticated menu-item review creation, editing, deletion, real-time reads and trusted rating totals. Existing restaurant-level reviews remain separate.
- Replaced the duplicate Create restaurant selectors with one searchable live picker; added a searchable actual-menu picker and an item-review route. Caption/media-only posts remain supported.
- Removed normal customer routes to bundled fictional restaurants, menus, maps and critic posts. Explicit test fixtures remain available. No real customer content was deleted.
- Kept teal primary branding, cream and charcoal surfaces; used the existing orange family sparingly for food categories, review stars, restaurant tagging and original fallback covers.

## Research, provenance and missing data

All records were researched on 2026-11-17. Current public listings and menu availability are evidence of an operating presence; no business was called or visited. “Unclaimed” describes Dishcrave ownership status and does not imply affiliation, endorsement, an approved business account or owner verification.

| Listing | Category | Sourced Alexandria address | Items | Information / menu sources | Gaps and freshness |
| --- | --- | --- | ---: | --- | --- |
| Délices · Raml Station | Café · Coffee · Dessert · Bakery | 46 Saad Zaghloul Street, Raml Station, Alexandria, Egypt | 8 | [Official branch address and current service](https://delices1922.com/); [Official menu excerpt](https://delices1922.com/menu) | Official online excerpt checked 2026-11-17; prices exclude 12% service and 14% VAT, subject to change. Scope: branch. |
| Bruxie’s · Fouad Street | Café · Coffee · Burgers · Pasta · Pizza | 67 Fouad Street, beside Western Union, Alexandria, Egypt | 5 | [Official brand and Alexandria presence](https://bruxiesegypt.com/); [Branch address and dated menu](https://nearbygpt.app/fouad-street/bruxies-fouad-street); [Branch and menu corroboration](https://geteatnow.app/restaurant/bruxies) | Secondary branch menu dated 2026-05-10; prices omitted because current prices are unconfirmed. Scope: branch. |
| Trianon · Le Salon | Café · Coffee · Dessert · Bakery | 52 Saad Zaghloul Street, Raml Station, Alexandria, Egypt | 4 | [Official branch identity and address](https://www.trianon1905.com/locations); [Official location menu directory](https://www.trianon1905.com/menu); [Brand menu item corroboration](https://www.egmenus.com/restaurant/trianon) | Brand menu reported September 2026; branch availability and prices unconfirmed. Scope: brand; Le Salon availability requires confirmation. |
| Cilantro · Alex Library | Café · Coffee | Bibliotheca Alexandrina, El Shatby, Alexandria, Egypt | 5 | [Official drink names and branch-wide redemption terms](https://cilantro.cafe/pages/coffee-passes); [Current branch presence](https://restaurantguru.com/Cilantro-Alexandria-3); [Library branch address](https://yellowpages.com.eg/en/map-category/el-shatby-cafes-and-coffee-shops/3169) | Source checked; publication date unknown. Confirm availability with the restaurant. Scope: brand; branch availability requires confirmation. |
| Costa Coffee · San Stefano | Café · Coffee · Bakery | San Stefano Grand Plaza Mall, El Guish Road, ground-floor food court, Alexandria, Egypt | 6 | [Official branch address; older branch directory](https://www.costacoffee.eg/docs/Costa%20Egypt%20Branches%20Eng%20%26%20Arabic.pdf); [Current branch/menu corroboration](https://nearbygpt.app/san-stefano/costa-coffee); [Official Egyptian drinks menu](https://costacoffee.eg/menu/drinks) | Source checked; publication date unknown. Confirm availability with the restaurant. Scope: Egypt brand menu; products subject to availability. |
| Mohamed Ahmed · Raml Station | Egyptian · Breakfast | 17 Shakour Street, Raml Station, Alexandria, Egypt | 4 | [Institutional branch history and documented dishes](https://www.bibalex.org/alexmed/gastronomy/Eateries/Details.aspx?id=OKxzvPaoi5Qhezr%2FOBDucg%3D%3D); [Current branch presence](https://restaurantguru.com/mhmd-ahmd-Alexandria); [Recent dish and identity corroboration](https://thisis-egypt.com/fr/guides/authentic-restaurants-in-alexandria) | Documented dishes, not a current complete owner menu. Availability and prices require confirmation. Scope: branch. |
| Sea Gull · El Max | Seafood | Al Agami Road, El Max, Alexandria, Egypt | 4 | [Alexandria branch address and current listing](https://menuegypt.com/Sea-Gull/Alexandria); [Dated branch menu](https://nearbygpt.app/al-meks-el-max/sea-gull-restaurant) | Secondary branch menu dated 2026-10-19; listed EGP prices may change; tax/service treatment unconfirmed. Scope: branch. |
| Holmes Burgers · City Centre | Burgers · Fast Food | Carrefour, inside City Centre Mall, Moharram Beik, Alexandria, Egypt | 3 | [Branch address and dated menu](https://nearbygpt.app/moharram-beik/holmes); [Brand and Alexandria presence](https://hotlines.tel/en/sps/2121) | Secondary branch menu dated 2026-04-29; current prices unconfirmed and omitted. Scope: branch. |
| Pizza Minouche · San Stefano | Pizza · Pasta | San Stefano Grand Plaza Mall, San Stefano, Alexandria, Egypt | 3 | [Branch-specific address](https://www.elmenus.com/alexandria/pizza-minouche-vpm2); [Current brand menu item names](https://www.talabat.com/egypt/minouche); [Current San Stefano operation corroboration](https://restaurantguru.com/Minouche-Pizza-Alexandria) | Source checked; publication date unknown. Confirm availability with the restaurant. Scope: brand; San Stefano item availability requires confirmation. |
| Balbaa Village · Sidi Beshr | Egyptian · Grill · Seafood | 154 Malak Hefny Street, Sidi Beshr Qibly, Alexandria, Egypt | 2 | [Branch-specific address and menu listing](https://www.elmenus.com/alexandria/balbaa-village--gl64); [Branch dishes](https://skip.menu/at/20202-balbaa-restaurant-sidi-beshr); [Current branch operation](https://restaurantguru.com/qryh-blba-llmshwyat-sydy-bshr-Alexandria) | Secondary documented branch dishes; current complete menu and prices unconfirmed. Scope: branch. |

Every table row was imported successfully. Full source URLs, stable IDs, dates, source scope, nullable coordinates and asset-rights decisions are in [`data/alexandria_restaurants.json`](../data/alexandria_restaurants.json).

**Logos and covers:** no reusable photo/logo license was established for any of the ten researched listings. The app uses original name/category covers and native fallback glyphs, rather than copying or hotlinking business photography. Existing Starbucks owner-uploaded media was preserved. No downloaded third-party images or private media were committed.

**Locations:** all ten imported coordinate pairs are null. Map/route actions use their sourced addresses in Google Maps; no fake pins, distance estimates or GPS precision are presented. Independent pin verification remains outstanding.

**Menu limits:** Trianon, Cilantro, Costa and Minouche have brand-level excerpts; the app explicitly tells visitors to confirm availability with the branch. Mohamed Ahmed and Balbaa have documented signature dishes rather than confirmed current complete menus. Bruxie’s and Holmes secondary menu dates are older, so their prices were omitted. Délices online prices exclude 12% service and 14% VAT. Sea Gull prices are from its cited 2026-10-19 secondary menu. Availability and prices must still be checked with each business.

## Live inventory and import safeguards

The read-only inventory found one managed, approved restaurant and seven existing menu items before import. The original restaurant document was compared against its private pre-import backup after import: it was unchanged. The live database still has two posts, three user records, two post interactions and one business application.

The nested inventory contains 0 restaurant-level reviews, 0 restaurant follower edges, 1 user-following edge and 1 restaurant save. No existing post references a numeric legacy restaurant ID. These records were not migrated, redirected, removed or rewritten.

Importer safeguards:

- Strict manifest validation, unique stable IDs and branch identities, source links, nullable unknown values, menu-schema validation and a fixed Firebase project guard.
- Dry run by default. `--apply` requires an existing configured administrator UID with a trusted Firebase custom admin claim; an email address does not grant access.
- Exact ID/name/branch/source matching preserves existing records. Existing owner and manual data are never overwritten by this importer.
- Before a live write, restaurant documents are backed up outside Git under `~/DishcraveMedia/backups/`, in a file with mode 0600. The private backup used for this run is `restaurants-before-alexandria-1794929088202.json`.
- A Firestore transaction creates new documents and a deterministic `restaurantImportAudit/{manifestHash}` record. No ordinary client can write audit entries.
- The verified repeat-import plan creates zero records. No synthetic owner UID, manager membership, verified badge, score, customer review, coordinates, or media URL was added.
- Audit results containing public listing details and aggregate counts are in [`ALEXANDRIA_LIVE_IMPORT_CHECK.json`](ALEXANDRIA_LIVE_IMPORT_CHECK.json).

Run from the backend directory, using its existing private environment configuration:

```sh
cd backend
npm run restaurants:dry-run
npm run restaurants:import
```

The importer intentionally preserves existing documents on later runs; refreshed business data requires a separately reviewed update. Backups are an administrative recovery source, not an automated deletion command. Nested social records are untouched by the import.

## Authoritative data and reviews

Existing collection and menu fields remain authoritative:

```text
restaurants/{restaurantId}
  menuItems[]                 existing structured schema v2
  research, importHash        public provenance / import attribution
  menuItemReviews/{sha256(itemId:uid)}
    uid, restaurantId, itemId, name, rating, text
    createdAt, updatedAt, revision, requestId
  menuItemStats/{itemId}
    count, sum, average, updatedAt
  itemReviewCount, itemRatingSum, itemRatingAverage
restaurantImportAudit/{manifestHash}
```

Review writes use `PUT`/`DELETE /v1/business/restaurants/{rid}/items/{itemId}/review` on the existing Node media backend. The existing Firebase bearer-token middleware supplies the author UID; a client cannot choose another author or provide aggregate totals.

Each write verifies the restaurant and current item relationship, checks account/profile existence and manager/owner restrictions, validates 1–5 integer stars and optional text, checks the expected revision, and updates the review plus item/restaurant aggregates atomically. A request ID makes identical retries idempotent; changed-body retries and stale revisions are rejected. Rapid edits are throttled, in addition to existing API rate limits. The original creation timestamp is preserved on edit. Delete adjusts both sets of totals. Owners cannot review their own restaurant or manipulate customer reviews.

The public menu opens a real menu-item detail screen with names, categories, nullable prices, descriptions/options when present, provenance links, true aggregate counts, zero-review state, customer reviews and the review editor. The editor supports edit/delete, prevents duplicate sends, shows submission state, preserves text on failure and clears/closes only after confirmed success. Avatars use the existing live profile/avatar navigation component. Review lists load ten at a time with a current UI limit of 100; the underlying collection is not an embedded growing array.

Firestore client writes to item reviews, aggregates and import audit are denied. Authenticated reads use the existing access model. The itemId/createdAt query index and tested rules were deployed successfully to `dishcrave-app`. Existing signed-in permissions, private business ownership records and verification controls were not broadened.

**Social posts:** `businessRestaurantId` and the new nullable `businessMenuItemId` are preserved in Firestore, post serialization, edit submissions and saved drafts. The trusted publisher validates that the selected item belongs to the restaurant; edit validation does the same. Opening a tagged item routes to its actual item detail. Publishing an associated social post does not silently create a second structured review.

**Review/media boundary:** structured item reviews currently contain rating and optional text. Photos/videos remain supported through associated social posts, using the existing six-attachment upload system; review records do not duplicate those files. No verified-purchase claim is displayed. No fake review was published to test the live system.

## Create screen and overlap root cause

The old form rendered a Firestore business dropdown immediately followed by a second legacy numeric restaurant dropdown, without separation. Both represented restaurant tagging. This produced the duplicate, touching containers in the supplied screenshot.

Old order: media → story → hashtags → category → Firestore restaurant → legacy restaurant → location → preview.

New order: media → story → category → one real restaurant picker → optional searchable actual menu item → location → hashtags → preview.

Restaurant selection uses a keyboard-aware searchable sheet, bounded Firestore queries, menu-name search, real logo thumbnails when available, canonical IDs, selected feedback and a clear action. Menu-item selection is conditional on the chosen restaurant, supports search and clear, and never invents items for an empty menu. Changing the restaurant clears the prior item. A draft can open the separate item-review experience and return without being discarded.

The form retains six mixed photos/videos, previews, reordering, removal, upload progress, retry/error handling, draft persistence and general social publishing. The restaurant selector has a consistent rounded shape and generous separation from other controls. Preview retains bottom padding and was visibly checked above the bottom navigation in the simulator.

## Orange, themes and language

Primary teal remains `#055052`. Orange uses the existing `ColorScheme.tertiary` family: light `#CC5933`, dark `#FFAB88`; `onTertiary` is warm cream in light mode and charcoal in dark mode. Teal logos, primary actions and navigation remain intact.

Selected food-category icons, review stars, Create restaurant cues and original fallback cover accents use these shared tokens. Selected food-category glyph contrast is tested against the WCAG non-text control minimum of 3:1. Resolving the category scheme in the parent build fixes stale icon colors during theme changes. No filters are applied to user photos or videos.

New app-owned labels, errors and branch-scope notices use generated English/Arabic ARB localization. Business names, sourced menu names, addresses and user captions are not automatically translated. Search also matches researched Arabic business names. Layout uses directional spacing and does not reverse media order.

## Tests and observed results

| Verification | Result |
| --- | --- |
| `flutter analyze` | No issues |
| Full `flutter test` | 238 passed |
| Directory planner/manifest validation | 4 passed (also included in combined backend total) |
| Combined Firestore emulator social/email/item-review/import tests | 48 passed |
| Existing plus new HTTP/media tests | 6 passed |
| AI menu scanner regression tests | 9 passed |
| Live import | 10 created; 11 total restaurant documents; 44 sourced partial entries |
| Existing owner data preservation | Restaurant document exactly matches its private pre-import backup |
| Idempotency read check | Repeat plan creates zero records |
| Private HTTPS health | Healthy, existing Tailscale Serve endpoint |
| Live unauthenticated review request | HTTP 401; no review written |
| Physical Bodda test | Not performed: device unavailable; user selected simulator testing instead |

Widget coverage includes default demo-free feeds, post/item-reference round trips, all imported menu models, search by menu names, Create order at 320/430 widths in both languages/themes, review error recovery and large-text cover layouts. Existing auth/phone/keyboard, profile, social interaction, six-media, menu-scanner and onboarding suites remain green.

The combined backend tests exercised real Firestore emulator transactions/rules with separate test identities, review create/edit/delete, actual totals, duplicate retries, concurrent creation, stale revisions, invalid items/ratings, own-business rejection, forged write rejection and guest read rejection. HTTP tests verify that routing derives the author from the verified token. Tests did not create public test applications, posts or reviews.

Simulator observations on iPhone 18 Pro / iOS 27.2: the updated form shows one restaurant field; Hashtags is last; Preview clears the bottom bar. The live picker returned imported businesses, a search for Cappuccino matched actual menu entries, selecting Délices exposed only its stored menu, and the item detail loaded EGP95 with an honest zero-review state and a working review-form entry. The sheet was dismissed without saving. Temporary draft selections were removed. Explore’s filters remain near the top, Places shows real listings and original name/category covers, and bundled fictional restaurants are absent.

Visual interaction testing used English/light mode. Arabic/dark combinations and smaller viewports were covered by widget tests, not a physical-device claim. The first simulator launch was slow and briefly blank; the subsequent debug launch connected and rendered successfully.

## Existing server startup

From the workspace root:

```sh
node scripts/team-server.mjs start
node scripts/team-server.mjs status
node scripts/team-server.mjs stop
```

The same media service and private Tailscale Serve setup are reused. Firebase authentication remains mandatory. No Funnel, public hosting, router change, new database, new media server or teammate invitation was introduced. The running Flutter configuration remains `--dart-define-from-file=.team/media-url.json`; this private file and server credentials remain outside Git.

## Remaining limits / release checks

- Photos/logos need reuse authorization or owner uploads. Precise coordinates need independent verification. Original placeholders and address-based directions are deliberate.
- Menus are partial, some are documented brand excerpts/signature dishes, and many current branch prices remain unknown. The manifest/table identify each gap; no claim of ten complete current menus is made.
- Structured reviews have no separate media attachment workflow or purchase-verification system. Associated posts retain media support.
- Item-review history currently exposes the newest 100 reviews progressively. Broader historical pagination/moderation tooling can be added without changing the collection model.
- A real customer should submit a genuine review during acceptance testing. Automated writes were confined to the emulator; live checks were read-only except the authorized listing import and rule/index deployment.
- Physical iPhone keyboard behavior and a second remote client were not tested for this change. The MacBook media service remains a development dependency; existing retry/draft recovery is preserved and tested.

## Git delivery

Branch: `feature/alexandria-live-restaurants`. Commit message: `Add live Alexandria directory, menu-item reviews and a unified Create flow`.

The validated local changes are committed and pushed on this feature branch. The completion reply provides the verified commit SHA/link. `main` is not automatically merged, as requested in this brief. The pre-existing untracked `outputs/` files, private configuration, credentials, backups and media are excluded.

## Exact changed files

- `backend/package.json`
- `backend/scripts/import-alexandria.mjs`
- `backend/src/media/app.js`
- `backend/src/media/firebase.js`
- `backend/src/media/item_reviews.js`
- `backend/src/media/restaurant_import.js`
- `backend/test/item_reviews.test.js`
- `backend/test/media.test.js`
- `backend/test/restaurant_import.test.js`
- `data/alexandria_restaurants.json`
- `docs/ALEXANDRIA_IMPLEMENTATION_REPORT.md`
- `docs/ALEXANDRIA_LIVE_IMPORT_CHECK.json`
- `firestore.indexes.json`
- `firestore.rules`
- `lib/app_preferences.dart`
- `lib/business.dart`
- `lib/business_place_card.dart`
- `lib/composer.dart`
- `lib/firestore_posts.dart`
- `lib/l10n/app_ar.arb`
- `lib/l10n/app_en.arb`
- `lib/l10n/app_localizations.dart`
- `lib/l10n/app_localizations_ar.dart`
- `lib/l10n/app_localizations_en.dart`
- `lib/menu_item_detail.dart`
- `lib/post_management.dart`
- `lib/post_widgets.dart`
- `lib/profile.dart`
- `lib/restaurant_directions.dart`
- `lib/restaurant_media_viewer.dart`
- `lib/restaurant_picker.dart`
- `lib/restaurant_profile_repository.dart`
- `lib/restaurant_profile_screen.dart`
- `lib/social_models.dart`
- `lib/social_screens.dart`
- `lib/social_store.dart`
- `lib/widgets.dart`
- `test/auth_controls_regression_test.dart`
- `test/discovery_updates_test.dart`
- `test/dishcrave_flow_test.dart`
- `test/live_directory_reviews_test.dart`
- `test/multiple_media_test.dart`
