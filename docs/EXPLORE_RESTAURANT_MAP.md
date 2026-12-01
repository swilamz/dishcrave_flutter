# Explore restaurant map

Explore → Map embeds a FlutterMap viewport backed by the same catalog as Places. The catalog reads canonical documents in pages of 32 using document IDs as cursors. Search and food filters apply to the loaded catalog, and both views identify incomplete, offline, and failed loads. Loading more advances the same cursor for both views. Camera movement operates locally and the camera survives section changes. Screen-reader controls provide zoom and reset. Selecting a pin opens a preview with the stored name, category, address and logo fallback. Nearby branches share a pin and can be selected separately by their document IDs.

See the [FlutterMap package](https://pub.dev/packages/flutter_map) and [OpenStreetMap tile usage policy](https://operations.osmfoundation.org/policies/tiles).

## Source changes

- Explore and map UI: `lib/social_screens.dart`, `lib/restaurant_map.dart`, `lib/restaurant_map_surface.dart`.
- Catalog, validation and shared filters: `lib/restaurant_map_data.dart`, `lib/restaurant_coordinates.dart`, `lib/restaurant_profile_repository.dart`, `lib/restaurant_picker.dart`, `lib/business_place_card.dart`.
- External Maps launch: `lib/restaurant_directions.dart`, `lib/restaurant_profile_screen.dart`.
- Dependencies and translations: `pubspec.yaml`, `pubspec.lock`, `lib/l10n/app_en.arb`, `lib/l10n/app_ar.arb`, `lib/l10n/app_localizations.dart`, `lib/l10n/app_localizations_en.dart`, `lib/l10n/app_localizations_ar.dart`.
- Tests: `test/restaurant_map_test.dart`, `backend/test/restaurant_map_catalog.test.js`.

## Tile configuration

Debug and profile builds use the public OpenStreetMap raster endpoint by default. The map identifies Dishcrave in its user agent, requests viewport tiles, links visible attribution to the provider and uses FlutterMap's native cache with the server's freshness headers. It offers no downloads or background prefetch.

Configure a licensed provider or self-hosted raster tiles before building for public release. Use HTTPS URLs and the actual text and link required by the provider. If the provider needs a client token, use a public client credential restricted as the provider supports. Keep server secrets out of Flutter build defines.

```sh
flutter run \
  --dart-define='MAP_TILE_URL=https://YOUR-TILE-HOST/{z}/{x}/{y}.png' \
  --dart-define='MAP_TILE_ATTRIBUTION=YOUR REQUIRED TILE CREDIT' \
  --dart-define='MAP_TILE_ATTRIBUTION_URL=https://YOUR-ATTRIBUTION-PAGE' \
  --dart-define='MAP_TILE_USER_AGENT=Dishcrave/1.0 (YOUR PUBLIC SUPPORT URL)'
```

Public release builds need an explicit tile source and attribution. If tiles fail, the map shows a retry action and Places stays available. When Firestore serves cached results, the view identifies them as saved results that may be out of date.

## Coordinate audit

A read-only Firestore query on 27 November 2026 found 11 discoverable restaurant documents. Existing validated fields and a Place ID support one pin for Starbucks · San Stefano. The other ten listings each have a documented address and null coordinates. Their source links and exact addresses are recorded in [the import manifest](../data/alexandria_restaurants.json).

| Pin status | Canonical listing |
| --- | --- |
| Existing coordinates and Place ID | Starbucks · San Stefano |
| Address only | Balbaa Village · Sidi Beshr |
| Address only | Bruxie’s · Fouad Street |
| Address only | Cilantro · Alex Library |
| Address only | Costa Coffee · San Stefano |
| Address only | Délices · Raml Station |
| Address only | Holmes Burgers · City Centre |
| Address only | Mohamed Ahmed · Raml Station |
| Address only | Pizza Minouche · San Stefano |
| Address only | Sea Gull · El Max |
| Address only | Trianon · Le Salon |

Review branch location changes against the canonical document ID and address. Prefer an official branch locator or coordinates supplied by the business, then independently check the branch identity and the location on the ground or through a permitted map source. Record source URL, verification date, source type, confidence, method, reviewer and precision in a separate review manifest. Use `latitude` and `longitude` as numeric WGS84 values and record reviewed branch precision as `locationEvidence.precision = "branch"`. The renderer now withholds every pin until the branch address and coordinate pair match complete, non-future evidence with an allowed source type, high or medium confidence, and HTTPS source. Unreviewed, approximate, incomplete, or stale results remain address-only; directions can still use the address. A plausible swapped pair outside Alexandria still needs review against a known geographic reference.

Google Place IDs used for directions also require branch-bound `placeIdEvidence` with a matching canonical address and Place ID, trusted source URL, allowed source type, high or medium confidence, reviewer, method and non-future check date. The review-only `planRestaurantPlaceIds` helper produces a before/after proposal; it never writes Firestore. An unreviewed Place ID is ignored; directions fall back to checked coordinates or the encoded branch address.

Use Suggest a correction on a restaurant profile to submit a suspected map or address issue. Administrators review the original and current listing in the moderation queue. An independent administrator can approve or reject a pending suggestion. Decisions retain their reviewer, reason, timestamp and listing version. Approval records a verification decision for the catalog team. Publishing a corrected location still requires the separately reviewed update described below.

A trusted reviewer can create a review-only plan from a current local catalog export with a `restaurants` array and a separate JSON array of reviewed evidence. Each evidence entry requires `restaurantId`, `address`, numeric `latitude` and `longitude`, `precision` set to `branch`, `checkedAt` as `YYYY-MM-DD`, `sourceUrl`, `sourceType`, `method`, and `reviewer`. Source types are `official_locator`, `owner_details`, `licensed_map`, and `field_check`.

```sh
node backend/scripts/plan-restaurant-locations.mjs catalog.json reviewed-evidence.json
```

The planner refuses unknown IDs, duplicate reviews, future dates, mismatched addresses, approximate locations, and invalid coordinate pairs. It outputs prior field values and the proposed coordinate and evidence fields. It works from local files and produces a plan for review. Before a separately authorized migration, test the plan against the Firebase emulator and compare the recorded prior values to the current listing at write time. A live coordinate update needs approval. Production coordinates remain as recorded in the audit above.

## Future Google Maps Platform integration

Keep the catalog stream, coordinates and filters, selected restaurant ID, preview and existing profile navigation. Replace the implementation behind `RestaurantMapSurface` with `google_maps_flutter` and map the same pins and callbacks to its marker and camera types. Add restricted Android and iOS keys and separate billing and quota controls before enabling the SDK. Retain existing Place IDs for external directions and verify additional IDs branch by branch. Clustering and viewport queries can be added once the directory grows. Nearby reads, route estimates and device location require their own provider configuration and permission design.

At larger scale, replace the paged catalog reader with a canonical-ID search service and a viewport endpoint using the same normalized metadata, visibility rules and cursor contract. Measure result coverage, read counts and latency against the expected corpus first. The current implementation performs client-side matching over explicitly loaded pages and requires no dedicated search provider.
