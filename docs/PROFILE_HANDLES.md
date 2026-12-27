# Username claims and Phase 1 rollout

## Dry run

The only data available for this review was synthetic. No live records were read or changed.
A fresh Firestore emulator was seeded with two completed reviewer profiles. The read-only
report found one collision, no invalid names, no unpublished names, and no existing claims.

| Lowercase key | Existing spellings | Example UIDs | Result |
| --- | --- | --- | --- |
| mint | Mint, mINT | legacy1, legacy2 | Duplicate and missing claim. Leave both untouched for review. |

The live duplicate count remains unknown. The test in
`backend/test/profile_handles.test.js` checks the stored spelling and absence of a new claim after the audit.

For a populated local emulator on the repository's configured port, run from the repository root.

```sh
FIRESTORE_EMULATOR_HOST=127.0.0.1:8189 node backend/scripts/report-handles.js
```

The CLI pins the project to `demo-dishcrave` and refuses remote hosts. An empty emulator
says nothing about existing accounts. The report groups completed personal profiles by
lowercase name. It flags invalid or reserved names, drafts and businesses holding names,
missing reservations, and orphaned or mismatched claims. Keep any real UID report private.

## Compatibility and release order

Older apps write usernames directly. They cannot create or rename a personal profile
under the final rules. There is no ordering that preserves those writes indefinitely
and guarantees uniqueness. Delay enforcement until supported clients can use the new API.
No deployment, migration or minimum-version enforcement was performed here.

1. Stage the Node routes and closure worker first. Leave `profileConfig/handles.ready` absent or false.
   Keep existing rules and existing clients during preparation. Keep the new build in testing
   until cutover. The new client needs authenticated access to the media API for availability,
   registration and renames. Test it against a separate emulator with the flag set.
2. Before any real-data work, obtain authorization and a backup. Audit an approved protected
   snapshot. Have account owners resolve collisions and invalid names. Never assign a winner
   by document order. Normalize old drafts by keeping suggestions only in `draft.proposedHandle`.
   Business profiles need empty top-level and draft handles. Reconcile completed draft handles
   with the actual profile. Recheck the report.
3. Arrange an upgrade window. Have the replacement build available and require the upgrade for
   registration and rename flows. If legacy writers must remain supported, defer cutover.
   Temporarily freeze profile writes using restrictive rules and pause privileged profile and
   closure writers. Recheck the final snapshot for intervening changes.
4. A separately approved backfill must reserve each valid, unique personal name in
   `handles/{lowercaseHandle}` with its owner UID in `uid`. Re-read the profile and claim
   transactionally. Never overwrite another UID. Abort on conflicts or changes. Verify a
   one-to-one mapping and an empty exceptions report before continuing.
5. Install the final rules while the new endpoints are still paused. Only a trusted operator
   may set the server-only `profileConfig/handles` document field `ready` to true.
   Resume workers and release the client. Check setup, ordinary edits, conflicts, rename,
   closure, and business profiles. Existing clients can still read profiles and perform
   conforming same-name updates. In a rollback, pause claims and keep strict rules and all
   reservations. Restoring unrestricted writes could produce new duplicates.

## Test changes

The former profile-load test treated a failed read as a new signup. It now requires the
existing local completion state to survive, with setup blocked until a confirmed read.
The business rules tests previously used unclaimed UID strings containing hyphens as
usernames. They now use valid claimed names and test rejection before the server publishes
the name. The role-lock, ownership and ordinary edit checks remain in place.
