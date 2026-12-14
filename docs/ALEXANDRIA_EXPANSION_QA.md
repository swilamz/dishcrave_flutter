# Alexandria release review · December 15, 2026

Local main and origin/main started at `40af8fffaab7f8993d14453c58dc53341efc124b`, after `17f66dfee1a8b103d893dfdf71d340688dccf903`. The implementation was tested in the local working tree before commit. Existing local work was retained. The checks made no production data, cloud infrastructure or website release changes.

## Directory

The [evidence packet](ALEXANDRIA_EXPANSION_RESEARCH.md) lists every proposal, price, coverage limitation, asset gap and branch conflict. The importer retains the v1 path. Version 2 validates source dates, branches, coordinates, schedules and dish evidence. An enrichment plan limits edits to reviewed additions. Managed records stay protected. The CLI checks the reviewed hash again inside the transaction, requires an enabled administrator claim, writes a restricted local backup and records an audit document for replay protection. The configured admin UID identifies the approved account. Restrict shell and credential access separately.

The read-only plans found 11 existing listings. Ten additions would bring the total to 21. Eight existing records have eligible additions. Mohamed Ahmed and Balbaa are held for review. Starbucks remains managed. No new asset rights were established. Existing licensed covers and logos remain in place. The app uses initials and a placeholder for missing assets.

## Customer ratings

The existing review endpoint, UID documents, optional details, ownership gates, moderation, Firestore projections, map and discovery filters remain in use. The [rating design](RESTAURANT_CUSTOMER_RATINGS.md) covers transactional changes, reconciliation and release gates. Restaurant stars are independent of dish scores. Review editing reloads the current user's saved choices. Only complete totals drive averages. Older valid summaries without buckets omit the chart. Unknown data stays distinct from zero ratings.

Profiles, cards, search, saved connections, map previews and recommendations consume the same summary shape. Bars show five to one stars. The label exposes counts to screen readers. Arabic layouts preserve phone numbers and Latin text order. Review text retains the existing single live window of 5, expanding by 10 up to 100. This keeps removals and edits synchronized without stale historical pages. Older text beyond 100 is inaccessible through that window. Scores cover the full eligible collection.

The [security review](RESTAURANT_CUSTOMER_RATING_SECURITY.json) records residual risks. Delisting alone does not restrict all historical signed-in review reads. Legacy privileged writers can bypass summary maintenance. Upgrade all writers before reconciling. Production has billing disabled, no deployed refresh function and missing indexes. Live reconciliation stopped at the missing index. Approval is needed for production changes.

## Checks

| Check | Observed result |
| --- | --- |
| Baseline Flutter | 432 passed |
| flutter analyze --no-pub lib test | No issues |
| flutter test --no-pub -r expanded --concurrency=3 | 440 passed, 0 failures |
| Backend with Auth and Firestore emulators, demo-dishcrave | 134 passed, 0 failures, 0 skipped |
| Import and location subset | 19 passed, included above |
| Branch planner | Five review-only coordinate proposals |
| Flutter screenshot harness | Four captures passed using test data and local fonts |
| Physical iPhone | Wireless Bodda, iOS 27.2. Signed 72.5 MB profile build installed. Device Control confirmed launch of com.dishcrave.dishcraveFlutter and Runner PID 24945 after six seconds. Local media health returned OK. |

The first combined run inherited emulator settings in the offline CLI success case. Its subprocess now isolates those variables. Both explicit emulator refusal tests remain. The live importer still rejects emulator settings.

Physical visual testing stopped at the user's request. Expanded discovery, photos, menus, hours, map pins, ratings, edits and localization were checked through local fixtures and automated tests. No synthetic reviews were written to the live project. No manual on-device workflow is claimed.

### Rendered Flutter examples

[English profile](../outputs/alexandria-qa/profile-en.png) · [Arabic profile](../outputs/alexandria-qa/profile-ar.png) · [English rating](../outputs/alexandria-qa/distribution-en.png) · [Arabic rating](../outputs/alexandria-qa/distribution-ar.png)

The profile examples use a local manifest projection with an empty review collection. They do not report live ratings. The distribution examples use a synthetic café. These are widget renders, not phone captures.

### Backend reproduction

Run from backend with Java 21 and Firebase CLI available.

```sh
firebase emulators:exec --project demo-dishcrave --only firestore,auth --config ../firebase.emulators.json "node --test --test-concurrency=1 test/review_summary.test.js test/restaurant_projection.test.js test/public_discovery.test.js test/moderation_cases.test.js test/moderation_reports.test.js test/account_closure*.test.js test/social.test.js test/business_identity_rules.test.js test/business_account_rules.test.js test/restaurant_map_catalog.test.js test/item_reviews.test.js test/blocks.test.js test/restaurant_import.test.js test/restaurant_location_evidence.test.js"
```
