# Dishcrave production readiness

> See [DISCOVERY_TRUST_UPGRADE_STATUS.md](DISCOVERY_TRUST_UPGRADE_STATUS.md) for the 30 November 2026 discovery changes, test results and release blockers. This document records the earlier baseline.

## Repository baseline

Inspected local commit `5822829` and the working tree on
`feature/alexandria-live-restaurants`. Four existing post and review changes
and the untracked `outputs/` directory were retained. This assessment describes
the repository. Deployment state, provider credentials, customer data and
production traffic were outside this validation.

| System | Status | Evidence and dependencies |
| --- | --- | --- |
| Authentication and profiles | Implemented, privacy lifecycle missing | `lib/firebase_auth_repository.dart` uses Firebase Auth and `lib/main.dart` initializes Firebase. Private and public profile records are separated by `firestore.rules`. Settings offers sign-out. An end-to-end deletion request, recent-auth gate, and business-aware cleanup are missing. |
| Unified business identity | Implemented, keep current model | `backend/src/media/business_identity.js` resolves the public business actor from verified management permissions. `authorRestaurantId` and `businessRestaurantId` distinguish authorship from a tag. The repository has emulator coverage for business identity and management decisions. |
| Feed and engagement | Implemented, personalization missing | `lib/feed_timeline.dart` and `lib/firestore_posts.dart` use bounded cursor pages and separate Following sources for people and businesses. For You retrieval is based on timestamps. `backend/src/media/post_engagement.js` maintains trusted post engagement summaries. Preserve these query and interaction contracts when testing ranking. |
| Directory and discovery | Partial | `lib/restaurant_picker.dart` checks for a literal search phrase in the name, Arabic name, category, address and item names. `lib/business_place_card.dart` filters the first 30 results from its Firestore query. The ten Alexandria records have source and branch metadata, with zero populated coordinate pairs in the committed manifest. Verify coordinates and introduce indexed search before offering geographic relevance across the directory. |
| Restaurant and item reviews | Implemented, requiring hardening | `backend/src/media/social.js` and `backend/src/media/item_reviews.js` use account-scoped review writes. Item reviews have a deterministic key, transactionally updated rating totals and owner conflict checks. Item reads expand a bounded newest-first query. Reporting, moderation, stable history cursors and business responses remain open work. |
| Ownership and verification | Implemented, operational setup unverified | `lib/business_claim.dart`, `backend/src/media/social.js`, `backend/src/verification_functions.js` and `verification_portal/` share existing records and admin checks. The Resend outbox tracks delivery and retries. Confirm the verified sending domain, sender, Secret Manager key and authorized recipients before delivery testing. Review evidence retention and ownership transfer separately. |
| Business analytics | Partial | `lib/business_dashboard_repository.dart` reads daily metrics and counts tagged posts. `backend/src/media/social.js` records selected interactions. These measures describe activity in Dishcrave. Review trends, menu engagement and response workflows need additional instrumentation and permissions. |
| Media | Local service implemented, cloud serving missing | `backend/src/media/app.js` authenticates reads and writes, bounds concurrent uploads and uses Sharp and FFmpeg. `backend/src/media/storage.js` uses a PID lock, SQLite WAL, local asset files and thumbnails. `backend/src/media/menu_scanner.js` uses that same index for scan jobs and private source links. The Flutter client resolves stable IDs through `MEDIA_SERVER_BASE_URL`. |
| Notifications | In-app implemented, push missing | `lib/cloud_social.dart` reads Firestore Activity and unread counters. The repository has preferences for push, with no FCM client dependency, device-token registry or server sender. Device delivery requires FCM and APNs configuration and device testing. |
| Reporting and moderation | Missing | No in-app report or block flow, report queue, moderator policy, or appeal lifecycle was found. Security rules currently permit signed-in reads of posts and many social edges. Blocking policies must be designed for reads, writes and notifications together. |
| Accessibility and localization | Implemented in core flows, review ongoing | Flutter generated English and Arabic strings, RTL layouts, keyboard handling and theme fixtures are present. The audit did not cover every screen with VoiceOver or scaled text. |
| Release and monitoring | Partial | Flutter and Node tests and an explicit Firestore emulator configuration are present. The repository has no tracked GitHub Actions workflow or central crash and latency instrumentation. The Android release build currently uses debug signing. The media service has a health endpoint, process logs and local capacity checks. |

The authenticated Node service owns media validation and several social writes.
Firestore remains the system of record for posts, profiles, notifications,
restaurant records and permissions. Local SQLite stores attachment ownership,
upload state and menu scan state required to serve the corresponding media.
Cloud Functions handle verification operations and outbox delivery. The
legacy PostgreSQL service is separate from the active Flutter media and social
path.

The subsequent local trust and safety implementation supersedes the reporting,
blocking and account-privacy gaps in this baseline. Its verification results
and activation gates are in [Dishcrave trust, safety and account privacy](TRUST_AND_SAFETY.md).

## Implemented phase — Verified media recovery

`backend/scripts/media-backup.mjs` creates and checks cold backups.
`backend/src/media/storage_backup.js` takes the same storage lock used by the
server, uses SQLite's backup API to capture committed records, and verifies
the attachment and thumbnail for each complete row. The manifest records a
SHA-256 checksum and byte length for the standalone SQLite index and each
selected file. The command publishes the manifest after copying and verifying
the files. Incomplete or corrupted snapshots fail verification.

IDs, ownership, upload and publication states, current and legacy avatar
paths, and private menu source bindings are preserved. The database keeps
entries in the interrupted `uploading` state for the server's existing
recovery logic. Their incomplete files are omitted and the tool reports the
number of such rows. Unindexed files, temporary files, logs and credentials
are outside the backup. The stored upload digest covers the original upload
bytes, so it cannot validate the processed files. The backup hashes the
processed bytes directly.

Backup data is private. The index contains account identifiers and scan data.
Store it outside the repository on an encrypted destination with restricted
access. Keep a copy of
the manifest checksum in a separate trusted location if you need to detect
tampering with both the manifest and the files. Checksum verification on its
own detects corruption and package inconsistency.

### Create and verify

Run from the Flutter workspace root. Use the media service's configured
`MEDIA_STORAGE_ROOT`, stop that service using its existing shutdown
procedure and wait for active requests to finish. Replace the example
destination with a directory on an encrypted volume. Its parent must exist
and the backup directory itself must be new.

```bash
media_backup_root="/Volumes/ENCRYPTED_BACKUP/dishcrave-media-2026-11-25"
npm --prefix backend run media:backup -- create "$HOME/DishcraveMedia" "$media_backup_root"
npm --prefix backend run media:backup -- verify "$media_backup_root"
```

Creation refuses an active or stale lock and any destination inside the source.
If a process crash left the lock behind, confirm the corresponding service
has stopped and use the existing service recovery procedure before retrying.
An interrupted run can leave a destination without a valid manifest. Use a
fresh destination for the next attempt. Verify the copy again after
transport or external storage.

### Restore rehearsal

Keep the original media root and the verified backup intact. Create a fresh
test root, copy the package and verify the copy before starting any service.

```bash
media_restore_root="$HOME/DishcraveMedia-restore-test"
npm --prefix backend run media:backup -- verify "$media_backup_root" &&
  mkdir -m 700 "$media_restore_root" &&
  rsync -a "$media_backup_root/" "$media_restore_root/" &&
  npm --prefix backend run media:backup -- verify "$media_restore_root"
```

The restored copy uses the existing `MEDIA_STORAGE_ROOT` setting. Rehearse
against test identities and a separate Firestore dataset first. The current
server accepts a separate project when `FIREBASE_PROJECT_ID` and
`FIREBASE_STAGING_PROJECT_ID` match explicitly. Local service audits can use
loopback Auth and Firestore emulators together with a `demo-dishcrave` project.
The automated restore drill connects the existing HTTP service to test
identity and post stores. After opening a restored copy, the server updates
its SQLite index and recovers interrupted rows. Verify the immutable backup
again for future restores. Firestore data and Firebase Authentication need
their own recovery policies and exercises.

## Cloud migration design and release gates

1. Set up separate staging and production identities, databases, private
   object storage and least-privilege service accounts after infrastructure
   authorization. Match the approved staging service project with the app's
   Firebase configuration before testing.
2. Use Cloud Run for authenticated metadata and authorization endpoints,
   Cloud Storage for durable original and processed objects, and Firestore
   transactions for media metadata and lifecycle state. Avoid moving the
   current SQLite service directly into a container. Cloud Run's writable
   filesystem is ephemeral. The current HTTP/1 upload contract also exceeds
   Cloud Run's 32 MiB request limit for videos. Use an authenticated upload
   session plus private resumable uploads for large attachments.
   [Cloud Run container contract](https://docs.cloud.google.com/run/docs/container-contract)
   [Cloud Run limits](https://docs.cloud.google.com/run/quotas)
   [Cloud Storage resumable uploads](https://docs.cloud.google.com/storage/docs/resumable-uploads)
3. Validate file types and declared limits before finalization. Process media
   with a bounded worker and persistent state for retries. Use immutable
   object generations and idempotent jobs. Keep staged uploads separate from
   published objects and expire abandoned staging data only, with explicit
   retention and quotas. Preserve the current authenticated read contract
   for private menu sources and test byte-range reads and seeking.
   [Cloud Storage request preconditions](https://docs.cloud.google.com/storage/docs/request-preconditions)
   [Cloud Storage checksum validation](https://docs.cloud.google.com/storage/docs/data-validation)
4. Import a verified package into staging under its existing media IDs.
   Reconcile IDs, owner UIDs, post IDs, asset sizes and private source
   associations with a separately authorized Firestore snapshot. Include
   published and uncertain-publish records in reconciliation. Use generation
   preconditions so retrying an import cannot overwrite an existing object.
   Firestore's managed export has billing and bucket requirements.
   [Firebase managed export and import](https://firebase.google.com/docs/firestore/manage-data/export-import)
5. Rehearse reads, publishes, retries, deletes and recovery across two
   accounts. Measure transfer and request costs, upload concurrency, storage
   growth, first-content latency and image/video response times. After cutover
   approval, freeze local writes, take a final verified snapshot and copy
   the delta before changing traffic. Keep old post IDs and Firestore
   references stable. Roll back the endpoint only after accounting for any
   writes already accepted by the new service. Keep the old store intact
   until the recovery and retention period is complete.

The migration design still requires implementation of cloud object serving and
upload sessions, worker processing, the import and reconciliation utility,
deployment configuration and approved infrastructure. The new verified
package is the input to that work. Validation used local fixtures and a demo
Firestore project.

## Validation and phase order

- Run `flutter analyze --no-pub` and
  `flutter test --no-pub --concurrency=2 --reporter compact` for the Flutter
  baseline and regression check.
- Run `npm --prefix backend run media:backup:test` for backup tests and the
  local restore drill. Coverage includes committed WAL recovery, private
  source links, avatar compatibility, authorization and video ranges,
  destination safety and checksum failures.
- From `backend/`, run the full suite against an explicit demo project.
  Put Java 21 on PATH if the installation is managed by Homebrew.

```bash
cd backend
PATH="/opt/homebrew/opt/openjdk@21/bin:$PATH" firebase emulators:exec \
  --project demo-dishcrave --only firestore --config ../firebase.emulators.json \
  'node --test --test-concurrency=1 test/*.test.js'
```

The baseline found a stale auth test that expected missing-credentials
behavior for a malformed token. The fixture now exercises both branches
independently with a synthetic token.

Final checks completed with no Flutter analyzer findings, 285 passing
Flutter tests and 105 passing backend tests against the demo Firestore project.
Five of the backend tests cover backup and recovery. The CLI also created and
verified a new synthetic snapshot and returned an error for a missing
directory.

Backup creation and verification stream each file with one file in flight, so
memory use is bounded per file. Both operations scan the selected media bytes.
One benchmark run against 32 synthetic records (65 MiB plus the index) took
1.43 seconds to create and verify the package and 0.12 seconds to verify it
separately. These are local fixture measurements. Staging and production
latency, throughput and costs remain unmeasured.

| Priority | Remaining work | Release gate |
| --- | --- | --- |
| Zero | Reporting, moderator decisions and audit history, account blocking and deletion | Trusted backend authorization, visibility rules, appeals and deletion retention reviewed and exercised against fixtures. |
| Zero | Managed media migration, backups and recovery | Explicit environment configuration, approved IAM and billing, migration reconciliation, rollback exercise and monitored authenticated staging traffic. |
| One | Directory search and For You relevance | Verified locations, Arabic and transliteration fixtures, bounded indexed candidate retrieval, and ranking tests that preserve cursor behavior and Following semantics. |
| One | Review integrity and business analytics | Reliable sorting and history, authorized business responses, explainable metrics, and checks against duplicate or self-generated engagement. |
| One | Push notifications and verification operations | FCM device-token and preference controls, APNs setup, verified email sender and authorized real-device delivery tests. |
| Two | CI, signing, observability and release QA | Isolated test environments, credential-safe logs, Android release signing, accessibility checks and measured baseline alerts. |

The backup tool is ready for an offline staging rehearsal. A production cutover
requires the remaining priority-zero gates and explicit approval.
