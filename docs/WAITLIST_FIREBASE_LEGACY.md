> **ARCHIVE — December 1, 2026.** Historical Firebase Functions proposal and QA only. Superseded by [WAITLIST_CLOUDFLARE.md](WAITLIST_CLOUDFLARE.md). Do not execute the archived deployment commands.

# Dishcrave Official Website & Pre-Launch Waitlist

Static-first, bilingual (English / Arabic RTL) pre-launch website for **Dishcrave** (`https://dishcrave.online`), backed by Firebase Cloud Functions v2, Cloud Firestore, and Resend.

## Architecture

- **Frontend (`website/`)**: Zero-build static HTML5, modular CSS (`styles/main.css`), and vanilla ES modules (`scripts/app.js`, `scripts/i18n.js`, `scripts/config.js`).
- **Backend (`backend/src/waitlist/`)**: Bundled into `functions/index.js` via `npm --prefix backend run functions:build` and deployed as Firebase Cloud Functions v2 (`europe-west1`):
  - `waitlistApi`: Public HTTPS endpoint (`/api/waitlist/**` via Firebase Hosting rewrite) with 16 KB payload limit, CORS allowlist, honeypot check, and Firestore-backed distributed rate limiting.
  - `waitlistEmailCreated` & `waitlistEmailRetry`: Resend outbox worker with idempotency keys and exponential backoff.
  - `waitlistAdmin*`: Authenticated callable functions (`admin === true` custom claim required) for `website/admin/waitlist.html`.
- **Database (`firestore.rules`, `firestore.indexes.json`)**: Waitlist collections (`waitlistEntries`, `waitlistDeduplication`, `waitlistConfirmations`, `waitlistUnsubscribes`, `waitlistFollowUps`, `waitlistEmailOutbox`, `waitlistRateLimits`) are strictly server-only (`allow read, write: if false;`).

## Product preview asset

The homepage uses `assets/explore-current-v4-717.webp` (77 KiB) and `assets/explore-current-v4-1206.webp` (165 KiB), with the untouched 1206 × 2622 PNG as fallback. Source: `outputs/website-qa/v4/current-app-capture.png`, captured by `flutter test --no-pub --concurrency=1 --reporter expanded tools/website/capture_preview_test.dart`. It is the current real Explore widget tree rendered with bundled sample content, not a physical-device photo or a live catalog. The old screenshot and assets remain preserved. The silver hardware shell is an original inline SVG/CSS illustration informed by Apple's published iPhone 17 Pro specifications and dimensional drawings. The body is 71.85 × 150.01 mm, the cover glass 69.45 × 147.61 mm, and the active display 66.57 × 144.73 mm. Its continuous curved corners, 2.64 mm display inset, sensor aperture and side controls are independently illustrated using those dimensions. Silver is the aluminum finish, not titanium. The approved decorative status overlay displays 9:41 and 100% battery with signal/Wi-Fi symbols, not live device readings. The authentic app capture stays unchanged; no copied Apple product artwork is used. References: https://support.apple.com/en-us/125090 and https://developer.apple.com/download/files/accessories/dimensional-drawings/iphone-17-pro.pdf. Use new names for changed immutable image assets and bump cached stylesheet/module references.

## Version 4 review and QA

The landing page is static HTML/CSS/ES modules. Its Arabic counterpart (`ar/index.html`) is generated from the same markup and translation dictionary before deployment; this avoids first-paint language and direction changes. Legacy `?lang=ar` links route to the pre-localized page. The previous preview assets remain unchanged. The 717 px and 1206 px WebP variants preserve the screenshot aspect ratio; the SVG/CSS hardware frame is an iPhone 17 Pro-style illustration, not an Apple-endorsed asset. The source photograph references are in `assets/food/SOURCES.md` at the repository root; verify production usage rights before release. Sample food stories and fictional restaurant labels are illustrative, not live listings.

From the repository root:

```sh
node tools/website/build-locales.mjs
node tools/website/build-locales.mjs --check
python3 tools/website/static-audit.py
node --test tools/website/frontend.test.mjs
WEBSITE_QA_VERIFY_PREVIEW=1 node tools/website/browser-qa.cjs
# Focused mobile navigation/accessibility checks without repeating 18 layouts:
WEBSITE_QA_MOBILE_NAV_ONLY=1 WEBSITE_QA_OUT=../../outputs/website-qa/v4-release/mobile-nav node tools/website/browser-qa.cjs
```

`browser-qa.cjs` launches one isolated Chrome instance and loopback HTTP fixture server. It uses the current Hosting security headers, checks both languages at nine viewport sizes, confirms error/duplicate/acknowledgement behavior and captures screenshots plus lab metrics under `outputs/website-qa/v4-release/`. It never contacts the live waitlist API. `CHROME_BIN` can select an installed Chromium executable. Its performance observations are not field Core Web Vitals. Run the backend lifecycle tests separately on an isolated demo Firestore emulator (`test/waitlist*.test.js`); provider calls are mocked. The social-preview generator `node tools/website/build-social-preview.mjs` uses the approved real screenshot and original logo and writes a versioned 1200 × 630 share card. It requires the existing backend `sharp` dependency.

Version 4.4 focused follow-up: 4/4 mobile navigation cases passed at 320 and 390 pixels in both locales. The real keyboard skip link and in-page navigation activate, destination headings remain visible below the sticky header, all three email controls have labels and LTR direction, focus indicators work, reduced motion is respected, and privacy navigation preserves locale. The existing navigation wraps visibly on mobile rather than using a hamburger menu. No form submissions were performed in this focused run. Evidence: `outputs/website-qa/v4-release/mobile-nav.log`. Earlier 18/18 viewport and 6/6 frontend results were retained; local LCP 96–776 ms, maximum CLS 0.012542, maximum initial resource transfer 393450 bytes (unthrottled local lab only). No complete accessibility certification or field Core Web Vitals claim.

The website never claims signup success unless the API returns its expected acknowledgement. Confirmation and unsubscribe pages require an explicit button press so mail-preview scanners cannot silently mutate a registration. Network/temporary failures allow retry. The approved Version 4.4 Hosting release is already live. Both locales and all versioned preview assets were verified byte-for-byte against the local website on December 1, 2026. The live waitlist health endpoint still returns 404. Keep registration unavailable until the real HTTPS endpoint and email delivery are configured and separately authorized. Do not repeat the completed Hosting deployment.

## Local review (no production requests)

The static preview already serves the website on the user's Mac at:

- English: http://127.0.0.1:8766/?lang=en&preview=4-release
- Arabic: http://127.0.0.1:8766/ar/?lang=ar&preview=4-release

If needed, from the repository root start `python3 -m http.server 8766 --bind 127.0.0.1 --directory website`. Static preview deliberately displays closed registration. The browser QA fixture can exercise open signup, but does not persist data or send email.

The final Version 4.4 visual evidence is in `outputs/website-qa/v4-release/`: English/Arabic desktop and mobile screenshots, full-page captures, actual local preview captures, metrics, and read-only live verification. The earlier frame comparison remains in `outputs/website-qa/v4-precision-frame/`. The final Version 4.4 review page is `outputs/website-qa/v4-release/review/index.html`, served locally at http://127.0.0.1:8767/release-4.4/ (when the comparison server is running). Previous artifacts are preserved in `outputs/website-qa/v4/`, `outputs/website-qa/v4-final/`, and `outputs/website-qa/v4-iphone-final/`. Open `compare.html` locally or use the local-only review server at http://127.0.0.1:8767/compare.html if running. The comparison shows identical-scale browser crops and the actual port-8766 preview. The comparison folder is outside Hosting's public directory. The original screenshot and both WebP variants passed SHA-256 checks before and after the frame update.

## Actual Hosting-to-Functions integration (local)

From the repository root, these are **local-only** verification commands. Do not run against production or an existing emulator database.

```sh
# Put an approved Node 22 binary on PATH for runtime-matched release checks.
WAITLIST_REQUIRE_NODE22=1 bash tools/website/run-hosting-smoke.sh closed
WAITLIST_REQUIRE_NODE22=1 bash tools/website/run-hosting-smoke.sh unconfigured
WAITLIST_REQUIRE_NODE22=1 bash tools/website/run-hosting-smoke.sh open
# After obtaining a read-only snapshot of the deployed default Firestore rules:
bash tools/website/run-hosting-smoke.sh deployed-rules
(cd backend && node --test test/waitlist_admission.test.js)
```

The runner copies only the selected rules into a newly created temporary config, uses isolated loopback ports (including WebSocket and emulator hub), sets an independent temporary runtime/locator directory, and forces the demo-dishcrave project. In HTTP modes it bundles the real current source and exposes only waitlistApi; no scheduled or event-triggered email exports are started. It clears inherited admission/sender settings and uses fixture-only environment variables and dummy credentials. The open mode explicitly enables admissions **only in that temporary emulator**; it tests synthetic example.test addresses and invokes the real outbox worker with an injected in-memory fake provider, never network email delivery. The deployed-rules mode starts Firestore only using the saved snapshot. All modes clean up their own temporary directory on exit. Java 21 and installed Node dependencies are required.

Evidence from December 1, 2026:

| Test | Verified outcome | Evidence |
|---|---|---|
| Closed HTTP mode (prior successful run, preserved) | Actual Hosting rewrite -> bundled waitlistApi; structured 503; both locales; zero writes in seven collections; confirmation remains available and single-use; unsubscribe idempotent | `outputs/website-qa/v4-final/hosting-smoke.log` |
| Enabled flag, neither sender configured | Actual Hosting rewrite returns structured 503; consumer/business blocked; all seven collections empty | `outputs/website-qa/v4-release/hosting-unconfigured-smoke.log` |
| Open HTTP mode | Real consumer/business registration, concurrent normalized duplicate prevention, honeypot, invalid input, optional profile, double opt-in, single-use confirmation, idempotent unsubscribe, distributed limiter/Retry-After, two synthetic queued jobs; mocked email failure/backoff/retry, stable provider idempotency keys, redacted errors and raw-token scrubbing; 70 denied client operations | `outputs/website-qa/v4-release/hosting-open-smoke.log` |
| Deployed rules snapshot | 105 denied operations (list/get/create/update/delete across seven collections and anonymous, ordinary, admin-claim clients); all synthetic documents unchanged | `outputs/website-qa/v4-release/deployed-rules-smoke.log` |
| Admission unit tests | 4/4 passed: production default closed, callback exceptions/nonboolean states fail closed for both registration routes, readiness transitions, DB failure while open returns structured 503, brand spelling | `outputs/website-qa/v4-release/admission-tests.log` |

The earlier host Node 26 mismatch is now resolved for local release validation: all three HTTP modes (closed, open, enabled-without-sender) were rerun successfully under Node 22.23.5 using a temporary official Node.js macOS arm64 archive checked against its published SHA-256. Firebase explicitly reported "Using node@22 from host" in all three runs. Each mode exited 0; the temporary runtime and emulator directories were removed. The Mac system Node remains unchanged. Evidence: `outputs/website-qa/v4-release/node22-runtime.log` and `node22-{closed,open,unconfigured}.log`. The optional WAITLIST_REQUIRE_NODE22=1 guard rejects an incorrect runtime before creating an emulator. Those initial runtime checks reused the existing local dependencies. A subsequent strict dependency review identified and resolved a separate Node 22 lockfile issue in the isolated release candidate described below. Cloud/Linux installation, actual provider delivery and production event scheduling remain unverified. No real email provider configuration or deliverability was demonstrated. Existing reliability tests also cover expired tokens, abandoned leases, inactive jobs, and retry timing; do not repeat the full mobile/app suites for a website-only release.

## Isolated Node 22 waitlist release candidate

The shared Functions lockfile contains `@firebase/database-compat@2.1.8` and `@firebase/database@1.1.6`, both declaring Node >=24.12.0 despite the configured Node 22 runtime. The installed-tree emulator tests alone did not detect this package installation compatibility problem. Do not deploy the shared package as-is for the waitlist.

The separately generated candidate at `outputs/website-qa/v4-release/waitlist-node22-candidate/` preserves the shared source, manifests, Firebase config and uncommitted app work. It pins only database-compat 2.1.7 (within firebase-admin's declared range), which resolves database 1.1.5; both support Node 22. The generated lock differs in package versions only for these two transitive dependencies (npm places them under firebase-admin). Its configuration contains **only Functions**, with codebase verification, runtime nodejs22, and an entry point exporting exactly waitlistApi, waitlistEmailCreated and waitlistEmailRetry. The bundled source is the real shared implementation, so it may contain other internal app code; those other endpoints are not exported or deployed by the candidate.

Verified locally on Node 22.23.5: engine-strict clean install (207 packages, install scripts disabled), package version delta assertion, exact three exported endpoint names, HTTPS/event/scheduler metadata and europe-west1 region, candidate SHA-256 checks, and both closed/open actual Hosting -> bundled Function -> Firestore integration modes. The open test injects a mocked provider directly into the outbox worker; the real cloud event trigger, scheduled delivery, provider credentials and Linux cloud build are not demonstrated by this test. The earlier failed candidate build log reflects an overly strict package-path assertion (npm relocated the two packages); the final candidate build passed after comparing package names correctly. See `candidate-build.log`, `candidate-closed.log`, and `candidate-open.log` under `outputs/website-qa/v4-release/`.

To regenerate from the repository root with Node 22 on PATH (local only; choose a new candidate name, never overwrite a validated candidate):

```sh
bash tools/website/prepare-waitlist-release.sh waitlist-node22-candidate-next
export WAITLIST_RELEASE_CANDIDATE="$PWD/outputs/website-qa/v4-release/waitlist-node22-candidate-next"
WAITLIST_REQUIRE_NODE22=1 bash tools/website/run-hosting-smoke.sh closed
WAITLIST_REQUIRE_NODE22=1 bash tools/website/run-hosting-smoke.sh open
```

Review the generated `SHA256SUMS`, locked dependency delta, exported functions and source revision before any deployment. If source or package inputs change, regenerate and revalidate instead of silently deploying stale output. This preparation does not deploy anything or contain provider credentials or admission-enabling configuration.

## Deployment — approval required for backend and admissions

### Verified current production state (December 1, 2026)

- Version 4.4 Hosting deployment is complete, live version `7f698d0e4bc2506b` (released 06:31:33 UTC). Both locale pages, CSS v4.4, app/i18n JS v4.4, and three unchanged Explore image variants match local bytes. Do not redeploy already verified website files. The public preview has the approved frame, 9:41, battery 100, cellular/Wi-Fi symbols, and shortened caption.
- GET homepage returns 200; both custom-domain and Firebase default-site waitlist health URLs return 404. The read-only Functions inventory is empty. The live Hosting release configuration **does** contain `/api/waitlist/**` -> `waitlistApi` in `europe-west1`. Missing deployed Functions, not the frontend path or DNS, is the established cause.
- Read-only Cloud Billing API response: `billingEnabled=false`. Cloud Functions v2 deployment requires the Blaze/billing-enabled project; the API/scheduler/worker may incur charges. Do not call helper functions that automatically enable APIs merely to check billing. Budget alerts are not a hard spending cap.
- Deployed default Firestore ruleset `539b70af-56a1-4dd3-b02f-cc23af900591` differs from local rules. It has no explicit waitlist matches but its recursive default deny protects all seven private collections, as verified in the isolated emulator (105 permission denials). Rules snapshot SHA-256 `b4f3817e0507b40890936fdce045ea8e2814024c72d759e991b8ebb17b8975f3`. No rules publication is required merely to establish this denial at the checked revision. Recheck the active ruleset immediately before any admission opening.
- Deployed index inventory: 11 composite indexes and zero field overrides; no waitlist-specific indexes or TTL policies. The public HTTP API uses document lookups/transactions and the worker uses a single-field status query, so the local waitlist admin composite indexes are not prerequisites for that initial public deployment. Separately review the three proposed expiry TTL policies, retention/cost implications, and optional admin query indexes before enabling those policies or admin features. TTL can delete expired documents and requires its own authorization. Firestore emulators do not prove production composite-index availability.
- Read-only evidence: `outputs/website-qa/v4-release/live-verification.log`, `production-metadata.log`, `deployed-firestore-rules.snapshot`, and `deployed-firestore-indexes.snapshot.json` in that directory. Snapshots are outside the Hosting public directory. No production subscriber records were accessed.

### 1. Website status

The user authorized the Version 4.4 website-only release and it succeeded. Future design releases require fresh approval. If approved in the future, confirm target `website` maps only to `dishcrave-online`, review the exact Hosting payload and run only:

```sh
firebase deploy --project dishcrave-app --only hosting:website
```

Do not run this now. Keep the current HTTPS domain, DNS, and unrelated verification-portal Hosting site unchanged. The UI correctly reports unavailable registration until the backend is actually operational.

### 2. Backend provisioning with new admissions closed — separate approval

1. Obtain explicit authorization for Blaze billing, required cloud APIs/services, budget alerts and any provider configuration. Check current IAM, quotas, supported Node 22 runtime and enabled services. Do not enable billing, APIs or paid services solely to perform a readiness check. Cloud Functions v2 may require Cloud Build, Artifact Registry, Cloud Run, Eventarc, Secret Manager and Cloud Scheduler, in addition to Firestore. Review associated costs.
2. Re-fetch active deployed rules and indexes before opening admissions. If their checked hashes change, repeat the isolated privacy tests. Do **not** deploy the dirty shared firestore.rules or firestore.indexes.json. Current deployed default-deny rules passed privacy tests; public registration and outbox require no waitlist composite indexes under the current index inventory. If explicit deny blocks, TTL or admin indexes are desired, prepare an independently reviewed waitlist-only patch based on the **current deployed** configuration, preserving every unrelated rule, index and field override. Obtain separate authorization, review retention effects, and wait for required indexes to become ready. Do not publish rules/indexes as part of the Functions command.
3. Use the isolated, checksum-verified Node 22 waitlist candidate documented above, not the shared Functions package. The candidate passed engine-strict local installation and actual closed/open HTTP integration under Node 22.23.5. Verify the exact dependency/source inputs and target cloud build on Node 22 Linux; no Linux cloud build was performed here. Use the runtime guard for subsequent local smoke checks. Keep the actual project param `WAITLIST_ACCEPT_REGISTRATIONS=false` explicitly in the reviewed runtime configuration. Use a verified sender `WAITLIST_EMAIL_FROM=Dishcrave <waitlist@dishcrave.online>` (example only; actual provider verification required), `WAITLIST_SITE_URL=https://dishcrave.online`, and `WAITLIST_EMAIL_LOGO_URL=https://dishcrave.online/assets/dishcrave-logo.png`. Set `RESEND_API_KEY` in Secret Manager only with explicit approval, never in source, logs, or browser code. Confirm sender/domain ownership, provider settings, secret access and verified delivery. Do not change DNS without separate approval.
4. The existing Firebase CLI 15.35.0 selector parser was checked against the candidate configuration: the selectors include the three intended endpoints from the verification codebase and exclude unrelated app/admin exports. The isolated configuration has no Hosting, Firestore rules/indexes, or other codebases, and no predeploy hook that rebuilds the shared package. Before running the command, review the candidate and verify its checksum; set the approved closed-admission runtime parameters in the candidate Functions environment (for example `functions/.env.dishcrave-app`, excluding secrets), confirm Secret Manager configuration, and stop if an unexpected deployment or configuration change is proposed. Run **only after separate backend deployment approval**, from the repository root:

```sh
cd outputs/website-qa/v4-release/waitlist-node22-candidate
shasum -a 256 -c SHA256SUMS
firebase deploy --project dishcrave-app --config firebase.json --only functions:verification:waitlistApi,functions:verification:waitlistEmailCreated,functions:verification:waitlistEmailRetry
```

   Do not deploy all functions or the entire verification codebase. Do not include Hosting, Firestore rules, indexes, migrations, or admin callables. The live Hosting rewrite is already correct; no redeploy is necessary to repair it. After deployment, verify function inventory, region, event trigger and retry scheduler status using read-only metadata. GET health should intentionally return HTTP 503 with JSON `{"ok":false,"service":"dishcrave-waitlist"}`. A 404 remains a deployment/routing failure; a 503 with this response is a deliberate registration pause.

### 3. Email validation and admission opening — additional approvals

Keep the production gate false during provider setup. An explicit flag and nonblank sender establish an operational configuration gate, not proof of provider readiness or Firestore availability. Obtain separate authorization for a real sender delivery test using a controlled test mailbox, ideally an isolated staging environment. Test actual outbox worker delivery and failure recovery in that environment; no live production test registration or seeded production outbox record is implied by backend deployment approval. A production end-to-end test, if required, needs its own authorization for synthetic data/email and a reviewed controlled activation/rollback procedure. Confirm privacy, sender verification, credentials, trigger/scheduler behavior, monitoring, rate limits, costs and retention before opening.

Only after explicit user approval to open admissions, set `WAITLIST_ACCEPT_REGISTRATIONS=true` and update **only** the named API function with the reviewed configuration:

```sh
# From the same reviewed candidate directory; after approved parameter change:
shasum -a 256 -c SHA256SUMS
firebase deploy --project dishcrave-app --config firebase.json --only functions:verification:waitlistApi
```

Verify structured 200 health; do not treat it as proof of successful real email delivery. Monitor delivery/outbox and API errors, and perform a real controlled lifecycle test only when separately authorized. Watch API 429/5xx rates, pending confirmation volume, email outbox queued/retry/failed/sending counts and oldest job age, provider delivery/bounce reports, and billed usage. Investigate stale leases, sustained queue growth and failed delivery before accepting more traffic; pause admissions on serious delivery or privacy incidents. Use aggregated metrics and redacted error categories, never raw subscriber addresses or tokens in logs. Do not collect live registrations before approval. Optional administrative callables and their indexes require independent review/authorization.

### Rollback

With approval, set the admission flag false and update only waitlistApi using the same narrow selector. Confirm structured 503 for health and no new registrations, while existing confirmation/unsubscribe continue functioning. Preserve all existing subscriber records, tokens, and email outbox state. Restore a prior website Hosting release via Firebase Console release history only if a visual regression requires it and the user authorizes it. Do not roll back subscriber data, change DNS, or publish unrelated repository changes. Do not disable workers indiscriminately while outstanding confirmations remain.
