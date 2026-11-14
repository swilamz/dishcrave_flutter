# Business verification emails — implementation report

Date: 14 November 2026. Source of truth: the existing local VS Code workspace at `/Users/swilam/Documents/Codex/dishcrave_flutter`. No GitHub fetch, reset, branch change or push was performed.

## Delivered and still blocked

The existing verification state machine now atomically creates durable, independently retryable administrator and owner email jobs. Approval, rejection and changes-requested events create the matching owner decision email. The existing MacBook service runs the worker; a deployable Cloud Functions adapter uses the exact same source.

**Actual transactional email transmission is not configured or verified.** The user confirmed there is no sending domain. There is no Resend API key or verified sender in the server configuration. Firebase reports billing is disabled, so the Cloud Functions adapter has not been deployed. No inbox-delivery claim is made.

Firestore rules/indexes and the HTTPS logo/review/status pages were deployed to `dishcrave-app`. The review portal authenticates with Firebase and requires the existing administrator custom claim. It is a protected review/status interface; decisions remain available in the existing native Dishcrave administrator screen. The portal does not expose pretend working approval buttons.

## Provider and destinations

Resend extends the provider integration already present in the local Node service. Its idempotency support and delivery-status lookup are used through the authenticated server API.

- Administrator notification destination: `aboswilam400@gmail.com`, explicitly configured by the operator. This address does not itself grant administrator access.
- Existing authorized administrator: `abdoswilam79@gmail.com`, verified in Firebase Auth with `customClaims.admin === true`.
- `aboswilam400@gmail.com` is not currently a registered Firebase Auth account. It is a configured notification mailbox, not an administrator identity.
- Business-owner recipients are resolved by Firebase Admin from `ownerUid` immediately before first transmission. The business contact email in the submitted form is never used as the owner notification destination.
- Missing, disabled, deleted, phone-only or unverified owner identities block that owner's job without reversing the application or suppressing the administrator job.
- Future unattempted jobs use the current verified registered email. If the address changes after an uncertain transmission, the pinned request is stopped for administrator reconciliation rather than sent to an outdated address or silently changed under the same idempotency key.

## Lifecycle and authorization

| Committed event | Email jobs | Existing Activity integration |
| --- | --- | --- |
| Pending submission | Administrator review request + owner receipt confirmation | Owner pending notice and claim-authorized administrator notice |
| Approved | Owner congratulations/verification email | Owner approved notification; restaurant badge follows server status |
| Rejected | Owner rejection email | Owner rejection notification |
| Changes requested | Owner correction-request email | Owner correction notification |

The application transaction and its jobs commit together. An identical retry of an already-pending submission returns the existing application; a different pending submission is rejected. A corrected resubmission receives a new revision/event while retaining prior history.

Decisions require an authenticated administrator claim, a currently pending application, and the expected application revision when supplied. A business owner cannot approve their own application even if that account also has an administrator claim. Concurrent decisions resolve through a Firestore transaction; only the winning committed transition creates its email and Activity event. Reopening an already-decided application sends nothing.

`publicReason` is shareable with the owner and used in the matching decision email. `internalNotes` is stored only in administrator-readable `businessVerificationAudit` records. Internal notes and ownership evidence never enter email payloads. Existing `note` input remains a backwards-compatible shareable reason for the established native client.

## Templates and secure links

All five email types have English and Arabic HTML and plain-text versions. Arabic uses RTL layout; user-entered restaurant names and other content remain unchanged. Templates escape user content and use email-compatible table layouts, the actual Dishcrave logo, teal `#055052` and cream surfaces.

The owner's saved email locale is persisted separately at `users/{uid}/preferences/email` and synchronized from the existing language preference at submission, session restore and language changes. Administrator language is server-configured. English remains the fallback.

Public HTTPS assets and routes:

- `https://dishcrave-app.web.app/assets/dishcrave-logo.png`
- `https://dishcrave-app.web.app/admin.html?application=APPLICATION_ID`
- `https://dishcrave-app.web.app/business.html?application=APPLICATION_ID`

The administrator link opens a sign-in-protected review interface, never an approval URL. Owner status reads are scoped to the signed-in owner's UID, irrespective of URL parameters. Firebase rules independently enforce access. No Firebase tokens, API keys, private evidence attachments or MacBook LAN URLs are placed in email links or assets.

## Durable delivery records and recovery

Existing collection: `businessEmailOutbox`; no second outbox or verification collection was introduced.

Each typed job has application ID, owner UID, application revision, deterministic event ID/type, immutable safe application snapshot, event/creation timestamps, status, attempts, next eligible attempt, and lease metadata. The verified recipient, exact outbound payload, locale, first/last attempt timestamps, provider message ID and sanitized error category are persisted as they become available. A missing verified recipient is represented by the owner UID and a blocked state; no arbitrary form address is substituted.

- Deterministic IDs hash application ID, revision and committed status, with a separate suffix for each email type.
- A transactional two-minute lease prevents concurrent workers from claiming the same job. Lease ownership is checked when finalizing a result.
- The exact request is pinned before contacting Resend. Crashes and timeouts retry that same payload/key.
- Provider retries use exponential backoff capped at one hour and at most eight send attempts.
- Permanent provider rejection stops automatic sending. Ambiguous/exhausted attempts require administrator review.
- Automatic retries stop before the provider's 24-hour idempotency retention expires: the implementation uses a conservative 23-hour limit after first transmission.
- Configuration and verified-recipient blocks are rechecked hourly. The owner's authenticated verification-resolution action can wake their blocked jobs earlier.
- Each administrator and owner message is independent. Failure of one never suppresses the other or changes the business decision.
- A successful provider response with a message ID records `accepted`, not `delivered`.
- Authenticated Resend status retrieval records actual provider events. `delivered`, `opened`, `clicked`, `bounced` and failure states stay distinct. Provider lookup stops after permanent lookup errors, 48 attempts or a 72-hour window; an unknown outcome never becomes false delivery success.
- The existing hourly cleanup/launch-agent process remains in place. Jobs survive Node/MacBook restarts in Firestore. The Mac must be awake and network-connected for the local worker to run.

Unattempted legacy pending jobs can migrate once to the two-message lifecycle. Attempted legacy admin jobs with uncertain acceptance require reconciliation. Legacy requests already decided are marked superseded rather than replayed as new pending requests. Historical approval/rejection emails are not bulk-sent.

At initial inspection, the existing real business application was already approved and the owner's Auth email was unverified. During the physical-device check, the owner personally opened Firebase's verification link; the app's confirmation action reloaded Auth and removed the verification notice. The owner email is now verified. Its obsolete, never-sent admin-only pending job was superseded. This implementation did not approve/reject a real business or create production applications for email testing.

## Flutter integration

- Existing business submission and completion views include an email-verification notice when needed; restaurant/application data remains saved.
- Owners can send a Firebase Auth verification link, add an email to phone-only Auth accounts through Firebase's verified-update flow, reload verification state and resume eligible email jobs. Recent-login requirements are respected; no credentials are changed by the agent.
- The existing administrator review dialog separates the owner-facing reason from internal notes and submits the expected application revision.
- The administrator toolbar opens a themed, bounded email-delivery history with job types, honest status labels, attempts and provider IDs.
- Activity displays localized pending/approved/rejected/correction messages and routes administrator submission notices to the existing review screen.
- Existing light/dark tokens and ARB localization infrastructure are reused. The email-input controller is state-owned; existing keyboard resizing behavior is preserved.

## Firestore rules and indexes

- Email jobs and internal audit documents: administrator read, all client writes denied.
- Application decisions and verification status: trusted backend writes only.
- Email locale: owner-only read/write, strict `{locale: 'en'|'ar'}` schema validated on create and update.
- Existing private profile, social edges, Activity notifications and media rules are preserved.
- Composite indexes cover due sending jobs, delivery lookups and owner-specific blocked-job resolution.

I've set up prototype Security Rules to keep the data in Firestore safe. They are designed to be secure for administrator-only email/audit reads, server-only verification and email writes, and strictly validated private language preferences. However, you should review and verify them before broadly sharing your app. If you'd like, I can help you harden these rules.

## Startup and precise configuration still required

The MacBook server is managed by the existing launch agent, `com.dishcrave.media`.

```sh
launchctl kickstart -k gui/501/com.dishcrave.media
curl http://boddas-mac.local:8080/health
```

Logs remain outside Git:

- `/Users/swilam/DishcraveMedia/logs/server.log`
- `/Users/swilam/DishcraveMedia/logs/server-error.log`

Configure private `/Users/swilam/Documents/Codex/dishcrave_flutter/backend/.env` using VS Code; do not paste API keys into chat:

```dotenv
RESEND_API_KEY=YOUR_PRIVATE_PROVIDER_KEY
BUSINESS_EMAIL_FROM=Dishcrave <verification@YOUR_VERIFIED_SENDING_DOMAIN>
```

The administrator UID, configured recipient, language and secure URLs are already set privately. The example configuration documents every key. The provider key must permit sending and email-status retrieval for delivery reconciliation.

Before live delivery:

1. Set up a Resend account and a domain you control, verify its sender/DNS configuration, and set the private key/sender above. There is currently no domain; Resend's shared test sender is restricted and is not a production substitute for sending to arbitrary restaurant owners.
2. Each business owner must verify their registered Firebase Auth email using the app notice. The current owner completed this during the physical-device check.
3. Restart the managed service. Blocked configuration jobs resume at their next scheduled check. Inspect delivery records through the administrator screen; do not manually label jobs delivered.
4. Test sending only with authorized recipient inboxes. Confirm provider acceptance, then provider delivery/inbox results separately. Do not create or approve real business applications just to test emails.

For continuous cloud processing, enable Firebase billing yourself if desired, then use the isolated `functions` source directory and Secret Manager. No billing upgrade was performed.

```sh
cd /Users/swilam/Documents/Codex/dishcrave_flutter
firebase functions:secrets:set RESEND_API_KEY --project dishcrave-app
firebase deploy --only functions:verification --project dishcrave-app
```

The CLI prompts privately for the secret and non-secret sender parameters. The Functions source is isolated from the MacBook backend `.env` so that local service-account paths or other private local settings cannot be imported into cloud deployment configuration. The predeploy build bundles the shared state machine/worker from `backend/src`; it does not maintain a divergent implementation. The prepared cloud runtime is Node 22. The Functions adapter is not deployed or live-tested while billing/sender configuration is missing.

## Automated validation

- `flutter analyze`: no issues.
- `flutter test`: 70 passed, including new lifecycle-label English/Arabic and light/dark tests.
- Firestore emulator social/email/rules tests: 35 passed, zero failures.
- Node media tests: 4 passed, including persistent avatars, business images, ownership and restart behavior.
- Cloud adapter source/module and portal JavaScript syntax checked; generated cloud bundle is checked separately.
- Dependency audit: zero reported vulnerabilities after applying the compatible gRPC patch override. No forced dependency downgrade was performed.

Coverage includes duplicate submissions, independent recipient failures, trusted registered-address routing, missing/unverified/deleted/disabled identities, verification recovery, no forged jobs, owner/private data isolation, administrator authorization, self-approval denial, exact decision email selection, concurrent decisions, correction resubmission, timeout uncertainty, pinned retries, retry limits, concurrent workers, email-address changes, provider acceptance versus delivery, bounded delivery lookup, legacy migration, escaped templates and Arabic RTL.

Reproducible backend command (Java 21 and Firebase CLI must be available):

```sh
cd /Users/swilam/Documents/Codex/dishcrave_flutter/backend
PATH=/opt/homebrew/opt/openjdk@21/bin:$PATH npm run verification:test
npm run media:test
```

After the final copy changes, the two focused Flutter email-label tests also passed.

The checked-in emulator configuration uses port 8189, separate from the live MacBook service on port 8080. Tests explicitly load the real security rules, use demo projects and mocked provider responses, and send no real emails.

## Local files modified or created for this email task

- `.gitignore`
- `backend/.env` — private configuration only, ignored by Git; no API key was supplied.
- `backend/.env.media.example`
- `backend/package.json`, `backend/package-lock.json`
- `backend/src/media/app.js`
- `backend/src/media/firebase.js`
- `backend/src/media/server.js`
- `backend/src/media/social.js`
- `backend/src/media/verification_emails.js`
- `backend/src/media/verification_templates.js`
- `backend/src/verification_functions.js`
- `backend/test/social.test.js`
- `backend/test/verification_emails.test.js`
- `firebase.json`, `firebase.emulators.json`, `firestore.rules`, `firestore.indexes.json`
- `functions/package.json`, `functions/package-lock.json`; `functions/index.js` is a generated ignored build artifact.
- `lib/app_preferences.dart`, `lib/main.dart`
- `lib/business.dart`, `lib/social_screens.dart`
- `lib/verification_email_ui.dart`
- `lib/l10n/app_en.arb`, `lib/l10n/app_ar.arb` and the three generated localization Dart files.
- `test/verification_email_ui_test.dart`
- `verification_portal/admin.html`, `business.html`, `index.html`, `portal.css`, `portal.js`, `firebase-config.json`, `assets/dishcrave-logo.png` (copy of the existing official asset).
- `docs/VERIFICATION_EMAIL_IMPLEMENTATION_REPORT.md`

Unrelated existing local changes were retained.

## Live and physical verification

- Public HTTPS review page and logo returned HTTP 200.
- Browser: English/Arabic sign-in layouts inspected; administrator sign-in and claim-protected access to the actual existing application and its delivery record verified. No application decision was changed.
- MacBook service health checked after restart, including local hostname access. No router/firewall changes or public exposure of the media service were made.
- Transactional email provider: no Resend sending or recipient delivery verification was performed; credentials and a verified sending domain are missing. The separate Firebase Auth verification email was requested successfully and the owner completed the link themselves.
- Physical iPhone: Bodda was detected over Wi-Fi. A profile build was installed and launched with `MEDIA_SERVER_BASE_URL=http://boddas-mac.local:8080`. The administrator's retained session, Home/Profile navigation, server-hosted avatar, Settings → Business verification → Email delivery navigation, and the actual stored restaurant delivery record were inspected. The user then switched to the business-owner account. Its persisted restaurant logo, approved status, 86% profile completion and real analytics loaded. The verification notice correctly detected the unverified registered Auth email. Firebase accepted the verification-link request, the user personally opened that link and confirmed verification, and tapping 'I verified my email' cleared the notice without changing restaurant approval. The app was left on the business Dashboard. No new production application or decision was created for testing. This verifies Firebase Auth email recovery, not Resend business-lifecycle email delivery; that still needs provider/sender configuration.

## Primary provider documentation

- [Resend idempotency keys](https://resend.com/docs/dashboard/emails/idempotency-keys)
- [Resend email sending API](https://resend.com/docs/api-reference/emails/send-email)
- [Resend email retrieval API](https://resend.com/docs/api-reference/emails/retrieve-email)
- [Firebase Functions setup and deployment](https://firebase.google.com/docs/functions/get-started)
