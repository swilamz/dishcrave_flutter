# Dishcrave trust, safety and account privacy

## Dependency map

Baseline inspected at local commit `4daf9dc`. The working tree also contains the earlier post tag and review layout edits. Firebase Auth supplies the verified account UID. Firestore supplies the private profile, public attribution, social data, and business permissions. The Express media service verifies Firebase tokens with revocation checks and uses Admin SDK transactions. Firestore Rules govern mobile reads and the few remaining direct client writes. Admin SDK writes require their own authorization. [Secure Firestore queries](https://firebase.google.com/docs/firestore/security/rules-query)

| System | Current records and entry points | Safety dependency |
| --- | --- | --- |
| Account | Firebase Auth, `users/{uid}`, `publicProfiles/{uid}`. Session restore in `main.dart`, provider operations in `firebase_auth_repository.dart`, private projection in `profile_remote.dart`, public endpoint in `backend/src/media/firebase.js`. | Separate personal display from Firebase identity. Gate restricted identities before trusted mutations. A business account routes through its approved public restaurant. |
| Restaurant and verification | `restaurants/{rid}`, `ownerUid`, `managerUids`, `businessApplications/{uid}`, its `decisions`, `businessVerificationAudit`, `businessEmailOutbox`, and `restaurantImportAudit`. Flutter claim, management and ownership use `business_claim.dart`, `business.dart`, `restaurant_profile_screen.dart` and `business_identity.js`. Functions and `verification_portal/` use the existing administrator model. | Verify approved management transactionally. Treat restaurant restrictions as business decisions separate from account closure and personal blocks. |
| Posts and engagement | `posts/{postId}`, `postInteractions/{edgeId}`, `posts/{postId}/engagement/summary`, and `users/{uid}/savedPosts`. `feed_timeline.dart`, `firestore_posts.dart`, `social_screens.dart`, `post_widgets.dart`, `post_management.dart`, `post_engagement.dart`, trusted publish/edit/delete/like in `firebase.js`, `post_engagement.js` and `post_permissions.js`. | `authorRestaurantId` controls public branding, `businessRestaurantId` tags a restaurant, and `authorUid` identifies the uploading account. Feed cursors use creation time and document ID. Remove moderated content from public query results deliberately. |
| Comments and replies | `posts/{postId}/comments/{commentId}`, optional `parentId`, `authorRestaurantId`, and nested `likes/{uid}`. `threaded_comments.dart` reads ordered comments and directly writes comment-like edges under Rules. | Check post and reply targets at trusted writes. Apply restrictions to direct client comment likes as well. Preserve unrelated replies and valid totals. |
| Reviews | `restaurants/{rid}/reviews/{uid}`, `menuItemReviews/{id}` with `itemId` and `uid`, `menuItemStats/{itemId}`, restaurant item aggregates. Restaurant reading through `restaurant_profile_repository.dart`. Item reading through `menu_item_detail.dart`. Trusted writes in `social.js` and `item_reviews.js`. | An item review uses a hash of item ID and account UID. Keep exact target references and account for aggregation in moderation and closure. |
| Follows and saves | Personal reciprocal `users/{uid}/following/{target}` and `followers/{actor}`. Restaurant edges `users/{uid}/followingRestaurants/{rid}` and `restaurants/{rid}/followers/{uid}`. Restaurant saves under the account. Counters in identities. `cloud_social.dart` and `social_store.dart` observe these models. | Follow and block must share transactional conflict boundaries. Personal relationships and restaurant relationships have separate identities and policies. |
| Notifications and preferences | `users/{uid}/notifications`, `socialCounters/notifications`, `preferences/notifications`, `preferences/email`. Follow, review, mention and verification events are produced by trusted code. No push-token collection was found. Local onboarding/preferences and drafts use account-aware app storage. | Separate personal activity from verified restaurant activity. Decrement unread totals only when a source notice is affected and still unread. |
| Media | Stable IDs in post media, profile avatars, restaurant logo/cover/menu/photo slots and menu source metadata. `storage.js` owns the SQLite media index, including ownership and staged states. Scanner state and private source bindings are indexed locally. `storage_backup.js` snapshots the local index and files. | An archive/closure must account for media still referenced by business records or an uncertain publish. Coordinate both stores and keep physical deletions retryable. |

The current public collection queries are authorized for a signed-in community. Per-viewer blocking cannot act as a Firestore query filter. The blocking design will enforce reciprocal direct interaction restrictions for personal identities, remove personal follows in both directions, and apply a cached personal exclusion set to presentation without changing Firestore cursors. Public signed-in community documents remain readable under those existing collection permissions. Restaurant-authored content and public business relationships use the restaurant identity. Private manager notification delivery still needs to respect the personal recipient boundary.

Targeted moderation needs trusted enforcement and reversible state. Preserve original evidence in staff-only storage. For posts, evaluate removing the public root into a private archive so existing ordered queries omit it and subcollections can be restored. Validate any restore against the same target and account lifecycle. Comments and reviews need explicit aggregate and reply policy. Enforce the public effect through both trusted APIs and applicable Firestore Rules. Ordinary clients, including moderator clients, use trusted operations for adjudication.

## Proposed closure data handling

The following inventory guides implementation and tests. Retention periods require approval. Business closure and legal retention should be reviewed by qualified counsel before production release.

| Data | Closure handling |
| --- | --- |
| Firebase Auth and private profile | Recent authentication, durable request, immediate restriction, worker-owned cleanup, then delete the Auth record after cleanup duties. Purge profile, private subcollections, connection tokens if added, saves, notification preferences and account-scoped drafts. |
| Public personal identity | Remove public profile and avatar references. Suppress cached personal content on the requesting device. Preserve a minimal worker marker while tasks are retryable. |
| Personally authored posts, comments, replies, and reviews | Delete personal content. Recursively handle post subcollections and external interaction records. Preserve unrelated replies under the documented thread policy. Reconcile engagement and item rating counts transactionally. |
| Personal and business social edges | Remove departing account's personal and restaurant relationships from both sides. Preserve independent restaurant ownership and authorized managers. Remove personal engagement, saves and notifications and reconcile affected counters. |
| Restaurant listings and branded posts/reviews | Preserve legitimate restaurant activity. Remove private initiating identity from public data while retaining a stable restaurant actor and authorized moderation access. Revoke only the departing account's management permissions. Refer last-manager listings to a separate management review with no automatic arbitrary successor. |
| Applications, verification evidence and email jobs | Cancel pending owner communications, remove routine personal evidence and delivery payloads, and keep only access-restricted records justified by an approved dispute or legal retention policy. Separate restaurant verification from the departing account. |
| Assets, reservations and indexes | Delete personal assets only after checking retained references. Preserve verified business branding and retained media bindings. Index and file cleanup must idempotently detect partial failures, legacy avatars, uncertain publication and incomplete uploads. |
| Metrics, reports and audits | Keep aggregates that no longer identify the departing person. Remove ordinary identity links from retained staff records as justified, including report explanations and snapshots where compatible with approved evidence retention. Define TTL and holds. |
| Jobs, logs and backups | Separate restricted status and retry bookkeeping from user-visible status. Minimize retained identifiers, enforce expiry and document backup removal and restore suppression so deleted accounts do not reappear after recovery. |

## Blocking implementation policy

The blocking backend, Firestore rules and Flutter surfaces implement this policy together. Broad signed-in community queries remain available, so personal-content suppression in the feed is a presentation control.

| Surface | Intended behavior |
| --- | --- |
| Identity | Block targets are personal accounts. The authenticated actor remains the person operating the interface, even when a verified restaurant is selected. Public verified restaurant records, follows and content retain their distinct identity. |
| Follows | A block removes the personal follow edges in both directions and reconciles both sets of counters. A follow creation must read the same block pair within its transaction, including when a manager selected a restaurant actor for a direct follow. Unblocking leaves each party free to follow again. |
| Public profiles and discovery | A personal profile route observes reciprocal authorization. The blocker's presentation suppresses the blocked person's personal profile, posts and replies using its account-scoped block list. Existing public community query authorization continues to apply to cached and server-loaded collection results. |
| Direct interactions | Either direction of the block prevents new personal follows, likes, comments on personal posts, and replies or likes targeting a personally attributed comment. Changing restaurant context cannot bypass a direct restriction. Other authorized restaurant managers may continue to use the restaurant independently. Users can remove their own prior likes or saves. |
| Community content | Existing public posts and legitimate business content remain intact. Suppression happens after the query boundary and retains the underlying cursor. Missing originals can cause visible replies to stand independently under the thread policy. |
| Notifications | Personal follow notices are removed during the block transaction. Existing notices from the blocked private actor are suppressed in the blocker's Activity. A durable queue marks older unread notices read in bounded transactions and adjusts counters without deleting unrelated history. Public restaurant activity remains valid when a specific manager's private notification is suppressed. |
| Storage and synchronization | The trusted service writes directed records at `users/{uid}/blockedUsers/{target}`. Only the owner can read the list. An account can store up to 500 outgoing blocks. Flutter uses one account-scoped listener and can retain previously cached blocks offline. The server confirms new changes. |

`PUT /v1/safety/blocks/:target` accepts only a Boolean `blocked` flag. It
uses the verified UID for the owner. Blocking reconciles both personal follow
directions and counter deltas in the same transaction. Retrying either
operation returns the selected state. Unblocking can remove the owner's edge
after the target account disappears. If the other person still has a block
edge, reciprocal restrictions continue.

New direct post interactions check the signed-in UID and the personal target,
even when the acting account selects an approved restaurant. Replies to
already-threaded replies validate that reply's ID and author while preserving
the root comment layout. Older clients can continue replying to a thread as
a whole. Existing likes and community content remain in shared aggregates.
The rules check both personal authors for comment-like writes and permit
owners to remove their prior likes. Direct personal profile and avatar
requests check reciprocal blocks. Cached or previously received public
community content remains subject to the documented presentation policy.

`blockNotificationCleanup` is private, short-lived worker data keyed by the
account pair. The existing media backend processes up to 12 jobs per minute
and 50 matching unread notices per account per job. The worker checks that an
edge still exists inside every transaction. Firestore can merge the two
equality indexes used for historical notices. Retention and account closure
must also process the account's private block records and queue entries.
[Firestore index merging](https://firebase.google.com/docs/firestore/query-data/index-overview#use_index_merging)

Deploy the updated rules and authenticated API together in staging before
testing blocks with real signed-in clients. Use the same API and the minute
worker for staged activities and compare both accounts' counters. The local
emulator verifies the query and authorization contract; production index
configuration and propagation still require staging verification.

## Policy dependencies

Apple's UGC guidance calls for reporting, blocking, filtering and a contact path. Its account deletion guidance requires initiation within apps that support account creation. Google Play requires a discoverable in-app path and a functioning external web pathway. These are release requirements to validate against the final deployed flows. [Apple App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) · [Apple account deletion guidance](https://developer.apple.com/go/?id=ar-ad-support) · [Google Play policies](https://support.google.com/googleplay/android-developer/answer/18265346) · [Google Play deletion requirements](https://support.google.com/googleplay/android-developer/answer/13327111)

Egypt's Personal Data Protection Center identifies Law No. 151 of 2020 and its Executive Regulations under Decision No. 816 of 2025. Have qualified local counsel review lawful bases, retention and deletion exceptions, responses to data-subject requests, backup handling, and cross-border processing before release. [PDPC regulatory guidance](https://pdpc.gov.eg/assets/pdf-data/Guidelines/DPO.pdf) · [PDPC privacy notice guidance](https://pdpc.gov.eg/assets/pdf-data/Guidelines/Privacy%20Notice.pdf)

## Report intake

`POST /v1/safety/reports` uses the existing Firebase-authenticated Express service. The body contains a typed target, an allowed reason and optional bounded explanation. The report supplies the actual document ID and required parent IDs. Item reviews also supply the item ID, which the server checks against the stored review. The server derives the reporter from the verified token and checks current target visibility according to the existing data model.

The transaction takes a minimal snapshot of the reported content and stores its source version in `moderationReports/{hash}`. The evidence allowlist stores selected public text, ratings and stable post media IDs. It excludes private account profile fields, business ownership evidence and media bytes. The subject identity is stored separately using the restaurant ID for branded content, so legitimate restaurant records remain distinct from the initiating manager. Clients receive only a receipt.

One report per reporter and target remains effective while its case exists. A duplicate receives the same acknowledgement without changing the evidence or consuming a new quota slot. A daily window permits ten distinct accepted reports per account. The HTTP route also limits repeated attempts per authenticated UID. The Firestore catch-all denies client access to both the report collection and the quota collection. Staff access cases through authorized service endpoints.

The Flutter report sheet is shared by feed posts, threaded comments, personal profiles, public restaurant profiles, restaurant reviews and menu-item reviews. It supports Arabic and English, preserves the explanation after a failed submission, and displays a receipt only after server acknowledgement.

### Release gates

Deploy this entry point with a staffed review queue, decision enforcement, an approved evidence retention policy and a review procedure. Configure expiry of unused quota-window records alongside the retention setup. Report intake records evidence and acknowledges receipt. Account closure remains a separate phase.

### Intake validation

- `flutter analyze --no-pub` found no issues.
- `flutter test --no-pub --concurrency=2 --reporter compact` passed 292 tests, including seven new checks for target IDs, Arabic and English, light and dark themes, large text, acknowledgement, retry and account switching.
- From `backend/`, `firebase emulators:exec --project demo-dishcrave --only firestore --config ../firebase.emulators.json 'node --test --test-concurrency=1 test/*.test.js'` passed 111 tests. The six new cases exercise canonical targets, forged and stale inputs, transaction retries, quota contention, client access denial and HTTP authentication. The emulator ran locally with Homebrew Java 21 on PATH.
- `git diff --check` passed.

## Staff review and enforcement

Settings exposes Moderation to accounts with the existing `admin` claim or a
trusted `moderator` claim. The API verifies the role on each request. Clients
cannot query or write reports, decisions, or hidden content directly in
Firestore, including when signed in as staff. Decisions require a reviewer
other than the reporter, the subject author, or an authorized manager of the
restaurant acting as the subject. Report summaries expose only the fields
required by staff to choose a case. The case detail includes the original
evidence, the current published evidence when accessible, and the latest 20
decisions. Staff previews use an authenticated, case-scoped thumbnail route
which checks the saved attachment reference and serves it without caching.

The queue supports status, target type, reason, and an inclusive UTC date
range. It returns 25 cases ordered by creation time and document ID, with a
cursor for the next page. Deploy the case query indexes before testing the
combined filters in staging.

| Current case | Decision | Committed effect |
| --- | --- | --- |
| Pending | Dismiss | Record a decision and close the case as dismissed. |
| Pending | Resolve | Record a decision and close the case without changing the publication. |
| Pending, supported publication exists | Hide | Move the public record to a private hold and close the case as resolved. |
| Resolved by a hold that still exists | Restore | Return the held record to its original path if the target and its parent still permit restoration. |

Each decision updates the case revision and appends an audit record inside
the same transaction. A hide also checks the version of the content that the
reviewer inspected. Retrying the same decision ID with the same actor and
payload returns its prior result. Conflicting decisions require a fresh read.
The audit trail records the actor, target, reason, server timestamp, state
transition and request ID. Document ID and revision stay stable across retries.

The private hold is keyed by the original document path. Hiding posts,
comments, restaurant reviews, or item reviews removes the document from its
public queries. Post attachments and nested records remain available for
restoration. Public media reads validate the published post and comment likes
validate their post and comment ancestors. A hidden comment is excluded from
the count. Unrelated replies are preserved and may be shown independently.
Item review holds and restores update the item and restaurant rating totals in
the same transaction. If previous item totals fail reconciliation checks, staff
must correct the totals before hiding that review. The original uploader
cannot recreate a held publication through ordinary write APIs.

Reports on personal profiles and restaurant listings support audited review,
dismissal and resolution. Account suspension, business listing restriction and
appeals require dedicated lifecycle policies and remain outside these actions.
Staging validation remains open.

Set `MODERATION_EVIDENCE_RETENTION_DAYS` after the privacy owner establishes
the case evidence window. That window begins at adjudication. A bounded
worker clears submitted text and preview references from finalized cases
after the window, while preserving decision history and the separate hold
needed for restoration. Pending cases keep their evidence. Firestore TTL
removes expired report quota records. Review long-lived holds and audit
history under a separate policy.

### Staff validation

- `flutter analyze --no-pub` found no issues. The full Flutter suite passed
  299 tests, including decision confirmation, retry, Arabic filters and denial
  of access to case data when the backend declines the current session.
- The full Firestore emulator and Node suite passed 125 tests. The seven
  staff cases cover role boundaries, audit writes, stable cursors, concurrent
  decisions, enforced visibility, rating and comment totals, and scoped
  thumbnail access.

## Account closure

The app starts closure from account settings. It presents the effect on
personal content and any approved restaurants that the account manages.
Firebase reauthentication stays with the current identity and sign-in
provider. The service accepts explicit confirmation and a signed-in UID whose
`auth_time` is within five minutes. Refreshing a token alone cannot refresh
its original authentication time. The service creates one job for that UID.
The mobile app stores a randomly generated receipt before submission so it
can check whether an interrupted request was accepted.

| Endpoint or record | Contract |
| --- | --- |
| `GET /v1/safety/account-closure` | Verified user only. Returns account category and a bounded preview of restaurant management consequences. The worker discovers all memberships independently. |
| `POST /v1/safety/account-closure` | Verified, recently authenticated user only. Rejects client UID fields. A retry with the same receipt returns its existing status. An unrelated receipt cannot replace an accepted request. |
| `POST /v1/safety/account-closure/status` | Read-only endpoint with a rate limit. Requires a high-entropy secret in the request body and returns only status. It can be queried after Firebase sign-out. The raw receipt is never stored in Firestore or included in URLs. |
| `accountClosureJobs/{uid}` | Trusted job, access lock and backup restore marker. Clients cannot read or change it. Its creation immediately denies Firestore access with previously minted tokens. The API also checks its presence independently. |
| `accountClosureReceipts/{hash}` | Trusted status record keyed by a receipt hash. A completed receipt expires after 30 days and has an associated Firestore TTL policy. |
| `deletedContent/{pathHash}` | Server-only marker for erased post or comment paths. Keeps those IDs from being reused during cleanup and avoids connecting old references to new content. |

The worker leases due jobs and commits bounded progress checkpoints. It
disables Firebase Auth, revokes refresh tokens and waits for requests
previously admitted by the media service. Firebase Auth identity deletion is
the last action. Backoff starts at one minute and is capped at one hour. An
uncertain step can run again safely. A mismatched Auth creation timestamp
stops the job for review, and the receipt shows failure. Completed jobs
retain only their status and completion timestamp under the UID. Cleanup
progress and the Auth creation timestamp are removed when that final state
commits. The receipt becomes completed in the same transaction.

### Implemented data handling

| Data | Worker behavior |
| --- | --- |
| User, public profile and preferences | Removes the roots and current single-level subcollections, including email and notification preferences, saves, blocks, and activity. Purges report quotas. The mobile app removes supported local drafts after acceptance. |
| Personal posts and comments | Removes public and held personal records, post subcollections and cross-account saves and likes. Keeps other authors' comments on retained posts and reattaches surviving replies where necessary. Reconciles engagement summaries. |
| Restaurant-authored posts, comments and reviews | Preserves branded content through its restaurant ID. Removes the private uploader's identity from authored documents and media rows. Re-keys UID-derived restaurant review, item review, and Activity documents using opaque identifiers. |
| Reviews and rating totals | Removes personal restaurant and item reviews. Recalculates only item and restaurant totals affected by a deleted item review, preserving branded reviews. |
| Following, blocking and activity | Removes reciprocal personal follows, restaurant follower edges, and incoming and outgoing blocks. Adjusts counters against source records in the same transaction. Removes personal notifications in other users' activity and retains eligible branded notices with their private attribution removed. |
| Restaurant listings and management | Removes the departing owner's or manager's access. Preserves verification, public branding, published material and the other authorized managers. If no manager remains, the existing claim flow accepts fresh evidence for that vacancy. An independent administrator can approve against the same review generation. A rejection leaves the listing verified and eligible for another application. |
| Verification and delivery | Erases the account's application and private evidence, removes affected admin activity and email jobs, and minimizes retained decision and audit records. Prevents new verification decisions and new email submissions for a closing applicant. An email already submitted to an external service is subject to that service's deletion and retention process. |
| Media and scan artifacts | Removes personal files and thumbnails in both recognized legacy and current layouts, staged uploads, source bindings without retained use, and scanner jobs. Checks both published and held post bindings and restaurant branding slots. Reassigns legitimate restaurant media to a neutral storage record and relocates retained avatar files from the old person's directory. SQLite scrubs removed rows and truncates the WAL after cleanup. |
| Moderation records | Redacts participant attribution, relevant explanations and snapshots for erased material while retaining decision state and the minimum case records needed for staff policy review. Staff cannot restore erased content. |

Some legacy restaurant listing IDs are equal to the UID that originally
created the listing. Those IDs remain stable to preserve real reviews,
followers, menus and tags. Closure removes their authoritative owner and
manager fields. Eliminating correlation with already-known legacy IDs requires
a separately staged identifier migration.

### Deployment and recovery

`ACCOUNT_CLOSURE_ENABLED=true` activates intake and the trusted worker in the
media service. The default is off. Set `FIREBASE_PROJECT_ID` and
`FIREBASE_STAGING_PROJECT_ID` to the same separately provisioned project ID,
with isolated `MEDIA_STORAGE_ROOT` and staging service credentials. The
service rejects mixed Auth/Firestore emulator settings. Deploy the rules and
indexes first, including additional
collection-group fields and TTL for completion receipts. Wait for indexes to
be ready, deploy the updated verification Functions to enforce the same
closure marker, and pair the new media service with the new Flutter build.
Only enable intake after that environment passes the emulator scenarios with
staging identities, verifies reauthentication from each supported provider,
and confirms the owner and backup restore runbooks.

The existing Hosting bundle serves `delete-account.html` in English and Arabic.
The verification Functions reuse the same preview, request and receipt store.
Their admissions flag, `ACCOUNT_CLOSURE_WEB_ACCEPT_REQUESTS`, defaults to
false. Enable it only on the same project where the media worker is
operational. Deploy Hosting with that project's web configuration. Configure
Firebase Auth authorized domains, Google popup permissions, and phone
reCAPTCHA on the target Hosting site. Apple-linked accounts use native iOS
reauthentication and token revocation. The receipt lookup remains available
during admission pauses. The browser saves only the secret receipt and its
creation time.

For a rollback before enabling intake, keep earlier service versions and the
new server-only access rules. After a request has been accepted, retain the
closure markers, receipt reader and worker checkpoints. Set
`ACCOUNT_CLOSURE_ACCEPT_REQUESTS=false` to pause intake while the worker
continues to process accepted jobs. Restart the same compatible worker to
resume it. Restoring an earlier version of the app or data cannot reverse a
committed account deletion.

Preserve account and content tombstones separately from any backup that
predates a closure. Restore into an isolated environment. Reapply all closure
markers and replay verified cleanup against the restored Firestore and media
stores before serving clients. The restore rehearsal requires both emulators,
the authoritative `accountClosureJobs/{uid}` completion marker, and a
verified media backup copied to a new directory. With that copy offline, run
the following from `backend/` for each completed closure after the snapshot.
Use the affected UID from the separately preserved completion marker.

```bash
FIREBASE_PROJECT_ID=demo-dishcrave \
  FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9199 \
  FIRESTORE_EMULATOR_HOST=127.0.0.1:8189 \
  node scripts/closure-restore.mjs --replay "$closed_account_uid" "$restored_media_root"
```

The rehearsal refuses to target the configured primary media root or a live
Firebase project. It rejects a UID without an authoritative marker and
refuses to remove an Auth identity created after the original closure. An
incomplete replay exits with an error and leaves the marker blocking access.
Run it again to resume the saved stage. Verify each affected identity and its
published references before bringing the recovered project online. Rehearse
the complete recovery procedure in staging before production
activation. Set a maximum encrypted backup age and a corresponding marker
retention window with the privacy owner. The code keeps the minimal UID and
content-path markers until that restore horizon is established, and does not
expire them with the shorter user-facing receipt. Review legal holds, email
provider retention, issued log archives and historical backup expiry with the
qualified privacy owner. The account closure receipt reports live cleanup,
including Firebase Auth deletion, and is not a proof that historical copies
were physically overwritten.

Run the local integration and rules suites from `backend/` with Java 21 on
PATH. Both emulators must be on loopback. Tests create only demo identities
and temporary local files.

```bash
firebase emulators:exec --project demo-dishcrave --only firestore,auth \
  --config ../firebase.emulators.json 'node --test --test-concurrency=1 test/*.test.js'
```

The closure assertions use real emulator Auth tokens. They exercise recent
authentication, receipt access after sign-out, duplicate protection,
interrupted file deletion, distinct retry and completion states, owner
departure, fresh independent approval and retained restaurant assets. The
mobile suite covers Settings, confirmation, provider retry, local drafts,
English and Arabic, and a narrow dark-mode viewport. A Chromium check used a
synthetic provider to exercise Arabic RTL, consent, saved receipt status, and
recovery after a lost response. Real provider callbacks, hosted requests,
index readiness and the joint backup restore drill require verification in
staging before activation.

### Local release verification

- `flutter analyze --no-pub` found no issues. The full Flutter suite passed
  307 tests.
- The full Node suite passed 153 tests with Auth and Firestore emulators. It
  included the offline restore rehearsal with a trusted completion marker,
  a restored Auth identity and a restored avatar file.
- The Functions bundle built successfully. Chromium passed the isolated web
  confirmation, lost-response and Arabic layout check.
- The latest Flutter build loaded the Home Feed on the iPhone 18 Pro
  simulator. Profile Settings displayed the Delete account option. Destructive
  flows were exercised only against local demo users and media.
