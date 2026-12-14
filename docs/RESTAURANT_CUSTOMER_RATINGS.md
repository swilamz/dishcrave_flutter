# Restaurant customer ratings

## Contract

The existing `restaurants/{id}/reviews/{uid}` collection remains authoritative. The customer summary endpoint and `customerRating` on restaurant listings use the same shape. The five entries of `distribution` count one through five stars in ascending order. The empty result has `count: 0`, `average: null` and five zeroes. A missing summary means unknown.

The five integers determine the exact sum and count. The API derives the average before UI rounding. Optional review details have no effect. The separate item endpoint, item statistics and dish reviews remain independent. No external ratings enter either calculation.

For each integer star a Firestore count over all matching records minus the corresponding count with non-null business attribution includes both missing and explicitly null legacy attribution. All ten index aggregations use one transaction snapshot. This runs for detail summary requests, initialization of legacy records and explicit reconciliation. Cards read the existing projection without review queries. Invalid, fractional and out-of-range stars are excluded. Unknown non-null attributions are excluded conservatively.

## Mutation and security checks

* Verified bearer identity determines the document key. The server rejects spoofed fields, invalid ratings, a mismatched stored author, attribution changes and edits by former managers acting for a business. Managers and owners cannot rate their listing through another account mode.
* The existing strict schema limits review text to 2,000 characters, overall and dimension ratings to integers from one to five, and recommendation to a Boolean. The server caps request size and rate limits. The app cannot write server-owned rating totals, reviews, or projections through Firestore, including through update and delete.
* Review create, edit, owner delete, moderation hide and restore, personal account closure and reviewed attribution migrations adjust eligible buckets within the transaction that changes the source. Reading the canonical parent serializes competing changes. Repeated edits replace one UID's contribution. Business attribution survives removal of the original account. Hidden reviews stay outside active collections.
* The authenticated DELETE route uses the same restaurant reviews URL as POST. The target is always the authenticated principal's own document. Business attribution requires current authority. The operation is idempotent. No user-chosen review ID is accepted.
* The same transaction writes the canonical summary and replaces the signed-in projection through the existing allowlist. Public discovery reads canonical data only for opted-in records. Both audiences get a reconstructed, validated numeric summary. Individual guest excerpts still require separate visibility approval. Aggregate consent for opt-in listings covers all eligible customer stars, never private review text or names.
* Read the scoped [security assessment](RESTAURANT_CUSTOMER_RATING_SECURITY.json) before activation.

## Production gates

Read-only checks on December 14, 2026 found the Standard default database in europe-west1. The Firebase CLI listed zero deployed functions and 11 composite indexes. No restaurant reviews composite was present. The only menu item review composite was item ID with creation date. The live ratings dry run stopped at a missing-index precondition before producing a comparison. No indexes were created. On December 15 Cairo time, a read-only Cloud Billing API check returned billingEnabled=false for dishcrave-app. Automatic refresh is still blocked. No billing settings changed.

1. Review the four required collection composites already specified in `firestore.indexes.json`. Create only the approved missing indexes and wait for readiness. Keep unrelated live indexes. The required indexes are reviews on rating ascending plus authorRestaurantId ascending, reviews on publicDiscovery ascending plus createdAt descending, menuItemReviews on itemId ascending plus rating ascending, and that item pair plus authorRestaurantId ascending.
2. In the configured backend checkout run the guarded command below in dry-run mode. It compares source reviews and the entire allowlisted projection. A page includes up to 80 restaurants. `ratingChanges` counts canonical summary differences. The normal projection counts include unrelated listing differences and orphan removals. Review all changes and back up affected records.
3. After explicit authorization, upgrade every review writer and the moderation and closure workers together. Pause legacy writers while reconciling. Only an independently approved operator should append `--apply` to the command. Repeat the dry run and check zero rating changes, zero projection differences and zero invalid IDs. Repeat after imports or independent maintenance.
4. Build the projection function from the updated backend before any separately approved deployment. Rating writes refresh the projection transactionally without the function. Other listing changes still need a functioning refresh trigger or approved backfill. Never deploy an old trigger that strips the summary. If rolling back, stop old and new writer overlap and reconcile again before re-enabling rating display.

```sh
cd backend
node scripts/backfill-restaurant-projections.mjs dishcrave-app --ratings
```

The emulator accepts a local demo project with the loopback emulator host instead of production credentials. Emulator tests cannot establish that a live composite index is ready.
