# Dishcrave waitlist operations

Firebase Hosting serves the website from the existing `dishcrave-online` site in `dishcrave-app`. The site sends waitlist requests directly to a Cloudflare Worker. The Worker uses Turnstile for new registrations and resends, D1 for subscribers and the email queue, and Resend for bilingual confirmation email. This path works with Firebase Spark.

## Environments

| Environment | Site | Worker | Database |
| --- | --- | --- | --- |
| Local QA | `http://127.0.0.1:8788` | `http://127.0.0.1:8787` | `dishcrave-waitlist-local` on local disk |
| Staging | `https://dishcrave-online--waitlist-staging-z8r58mi5.web.app` | `https://dishcrave-waitlist-staging.abdoswilam79.workers.dev` | `dishcrave-waitlist-staging` |
| Production | `https://dishcrave.online` | `https://dishcrave-waitlist.abdoswilam79.workers.dev` | `dishcrave-waitlist` |

The staging Hosting channel expires December 9, 2026. Extend that channel, or update the staging Worker allowlist and staging Turnstile widget when replacing the URL. Staging signup and resend accept only the addresses listed in `WAITLIST_STAGING_RECIPIENTS`. The staging widget is restricted to the staging website hostname. The loopback test widget and its documented test secret are only valid in local mode.

Staging Hosting version `0038e84f47c679fd` and Worker deployment `8024b24ea02243bbb07b87acb5e4a7c0` accepted an English consumer signup and an Arabic business signup through the managed Turnstile widget. The queue sent both confirmation messages on the first attempt to Resend’s delivery simulator. Both confirmation links changed their records to `registered` and rejected a replay. The Arabic business link also exercised unsubscribe. Staging and production D1 both record migrations `0001_waitlist.sql` and `0002_outbox.sql`. Production was empty at migration time.

Production opened on December 3, 2026 with Hosting release `1796274673939000`, Hosting version `b7f59c6f2e4e6d21`, and Worker version `4f019aa5-544b-4bb4-b310-c5623e41197d`. The release routes the waitlist to the Worker and removes the obsolete Firebase function rewrite. Its three allowed origins are `https://dishcrave.online`, `https://dishcrave-online.web.app`, and `https://dishcrave-online.firebaseapp.com`. `www.dishcrave.online` redirects to the canonical site. The production Turnstile widget uses the same three hostnames.

## Local development and tests

Run these commands from the repository root. Node.js 22 or later is required. The browser suite uses Chrome and loopback ports 8787 and 8788. Set `CHROME_BIN` to the path to another supported Chromium executable when needed.

```sh
npm --prefix backend/waitlist-worker ci
npm --prefix backend/waitlist-worker test
node --test tools/website/frontend.test.mjs
bash tools/website/run-worker-browser-qa.sh
```

The browser script makes a new local D1 environment and uses synthetic `example.test` addresses. It prints the private temporary directory with the screenshots and logs.

## Deployments and secrets

All environments bind the database as `DB`. Migrations live in `backend/waitlist-worker/migrations`. The staging and production Workers need distinct values for `TURNSTILE_SECRET_KEY`, `TOKEN_SIGNING_SECRET`, `RATE_LIMIT_SECRET`, and the domain-restricted sending-only `RESEND_API_KEY`. Enter secret values in Cloudflare Workers secret storage, outside the repository. Retain the token signing secret across ordinary releases so that queued mail and existing links can be regenerated.

Wrangler commands for staging, after authorizing the Cloudflare account in the CLI:

```sh
cd backend/waitlist-worker
npx wrangler d1 migrations list DB --env staging --remote
npx wrangler d1 migrations apply DB --env staging --remote
npx wrangler deploy --env staging --dry-run
npx wrangler deploy --env staging
```

The Worker uses the verified `mail.dishcrave.online` sending domain and `Dishcrave <hello@mail.dishcrave.online>` as its sender. Namecheap delegates the `mail` child zone to the four ClouDNS Free servers listed in the registrar. The child zone contains the Resend DKIM TXT, SPF TXT, bounce MX, Forge CNAME and a monitoring DMARC policy. Keep the root website DNS and Namecheap Email Forwarding in place. Use the Resend domain page to check delivery authentication. [Resend domain](https://resend.com/domains/37727dec-de19-4109-a8eb-31155eb5a850)

Resend returned a simulated delivery from the branded sender and reused provider message ID `01a238ed-ee31-71bb-b46b-56bb1a0a5d03` for a duplicate idempotency key. The Worker attempts delivery in the background when a signup or resend creates an outbox job. The five-minute schedule processes due retries and jobs that the first attempt did not complete. Both Workers hold distinct keys with sending access restricted to the verified mail subdomain. The Resend key names are `Dishcrave Waitlist Staging` and `Dishcrave Waitlist Production`.

Prepare an isolated website release with the Worker URL, real public site key, and exact allowed website origin. The script checks HTTPS and CORS before writing a temporary Hosting-only project. Use the printed `destination` as the Firebase CLI working directory.

```sh
node tools/website/prepare-worker-hosting.mjs staging \
  https://dishcrave-waitlist-staging.abdoswilam79.workers.dev \
  "$STAGING_TURNSTILE_SITE_KEY" \
  https://dishcrave-online--waitlist-staging-z8r58mi5.web.app

firebase hosting:channel:deploy waitlist-staging --only website --project dishcrave-app
```

For subsequent production releases, prepare the Hosting artifact from the same script with `production` and the production Worker, public Turnstile site key, and three allowed origins. Use the generated project for `firebase deploy --only hosting:website --project dishcrave-app`. Keep staging and production variables in their own environments. Check that `/health` returns `ok: true` when admissions should be open.

Before the production cutover, verify the public `/health` response, allowlisted CORS, a genuine Turnstile challenge, D1 persistence, Resend delivery and the explicit confirm and unsubscribe actions. Use the approved test recipient. Run the legacy aggregate audit immediately before cutover from `backend` with the assigned read access.

```sh
node scripts/audit-waitlist-source.mjs dishcrave-app
```

The initial audit found zero records across the seven Firestore waitlist collections. If the count changes, obtain approval before moving records. Use `backend/waitlist-worker/scripts/legacy-snapshot.mjs` to dry-run the import in isolation and check status, consent, and token parity. Replaying a snapshot must preserve newer opt-outs. Keep Firestore source records intact.

## Subscriber access and email state

In [Cloudflare D1](https://dash.cloudflare.com/70f8656c2ca5b6dbd3f5faeff47215bc/workers/d1), choose the intended environment before opening the database Console. Use your Cloudflare account to control who can read or export data. This query shows the status breakdown without exposing email addresses.

```sql
SELECT type, status, COUNT(*) AS subscribers
FROM waitlist_subscribers
WHERE campaign <> 'internal_release_test_2026_12_03'
GROUP BY type, status
ORDER BY type, status;
```

`pending_confirmation` requires an explicit email confirmation. `registered`, `invited`, and `converted` are confirmed states. For optional launch updates, also require `marketing_consent = 1`. `unsubscribed` and `suppressed` must remain excluded. Use the subscriber’s unsubscribe workflow for ordinary requests so it records the timestamp, clears marketing consent, and cancels undelivered jobs. Never use an old export to recreate an unsubscribed contact.

For an approved export of confirmed contacts, start with a bounded page. For subsequent pages, use the previous row's `created_at` and `id` as a cursor. Export only columns required for the specific purpose and keep copies out of analytics, logs, and source control.

```sql
SELECT id, type, normalized_email, locale, confirmed_at, created_at
FROM waitlist_subscribers
WHERE status IN ('registered', 'invited', 'converted')
  AND confirmed_at IS NOT NULL
  AND campaign <> 'internal_release_test_2026_12_03'
ORDER BY created_at DESC, id DESC
LIMIT 100;
```

The underlying tables are `waitlist_subscribers`, `waitlist_tokens`, `waitlist_rate_limits`, `waitlist_email_outbox`, and `waitlist_email_quota`. The queue status `sent` records provider acceptance. Check the provider message in Resend for a delivery event. Temporary failures have bounded retries and permanent failures stay recorded. The application’s health response excludes secrets and subscriber totals.

The old site admin path links to the authenticated Cloudflare console. A separate private admin app would require a trusted identity verifier, a server-enforced owner role, and its own audit trail. Cloudflare's account permissions govern access to subscriber data and SQL exports. If you import tabular results into a spreadsheet, set text columns to text before opening them so subscriber-provided values are treated as data.

## Recovery and capacity

The previous live site release is `1796106693457000` and version `7f698d0e4bc2506b`. Its old `/api/waitlist/**` rewrite is known to return 404 because the Firebase Cloud Function was absent. If a new release needs rollback, close Worker admissions with `WAITLIST_ADMISSIONS_ENABLED=false`. This keeps already-issued confirmation and unsubscribe links eligible. Preserve the queue and all D1 records. Use the previous compatible Worker deployment or an honest closed-registration frontend while diagnosing the incident. Keep the previous website release available if static assets need recovery.

From `backend/waitlist-worker`, close production admissions and check the resulting health status. If the Worker code itself needs rollback, find the last compatible deployment with `npx wrangler deployments list --env production` and verify that it uses the same D1 binding. A Firebase Hosting asset rollback can restore the prior version from the `dishcrave-online` release history.

```sh
npx wrangler deploy --env production --var WAITLIST_ADMISSIONS_ENABLED:false
curl -sS -w '\nHTTP %{http_code}\n' \
  https://dishcrave-waitlist.abdoswilam79.workers.dev/health
```

Expect HTTP 503 and `ok: false` while admissions are closed. Existing confirmation and unsubscribe actions can still use their original protected links.

Use D1’s seven-day Time Travel on the Free plan as an incident recovery option. Freeze writes and reconcile newer signups, consent changes, opt-outs and accepted provider sends before a restore. Export only into access-restricted storage. Test restored data in an isolated database first. A local Wrangler recovery rehearsal exported synthetic browser QA records and restored them to a fresh D1 instance. Status totals, including the unsubscribed record, token counts, outbox counts and foreign-key checks matched. The CLI example below runs on staging and uses a private temporary export path.

```sh
umask 077
backup_dir=$(mktemp -d)
npx wrangler d1 export DB --env staging --remote --output "$backup_dir/staging.sql"
```

The account uses Workers Free, which allows 100,000 requests per day. D1 Free allowances include 5 million reads and 100,000 writes per day and 5 GB of total storage. Index writes count against the write budget. The Worker accepts at most 500 bot-verified admission attempts per UTC day by default, with smaller per-client limits. Resend Free limits email to 100 per day and 3,000 per month across application sends and retries. Production budgets 95 attempts per day and 2,985 per month, reserving 5 per day and 15 per month for staging. Each queue run processes up to five jobs. Retries and other account email traffic can lower actual confirmation throughput. Keep staging’s lower quotas in place.

## Release validation

The previous Hosting release returned HTTP 404 for its Firebase waitlist function. Immediately before the cutover, all seven legacy Firestore waitlist collections had zero records. The rollout published only the waitlist Worker and the existing Firebase website target. Firebase's Cloud Billing API returned `billingEnabled: false` after the deployment. Cloudflare Workers, D1, Turnstile, Resend, and the ClouDNS child zone use their free plans.

| Check | Result |
| --- | --- |
| Public website | The English page and Arabic RTL page rendered their waitlist forms and the existing Dishcrave app showcase. |
| Production server | The HTTPS health endpoint returned `ok: true`. An unapproved origin received 403. The public subscriber listing probe received 404. |
| Real signup | The authorized inbox was registered through the live English form and managed Turnstile. The production `dishcrave-waitlist` database initially recorded one pending test signup, consent, and one queued job. |
| Real email | Resend reported `delivered` for message `01a23a54-2a8e-75af-badd-b81cf515ba85`. The outbox recorded one attempt. |
| Lifecycle | The production confirmation link confirmed the record. A second confirmation returned `token_used`. The unsubscribe link changed it to `unsubscribed` and left marketing consent off. |
| Test record | D1 retains the opted-out test record under campaign `internal_release_test_2026_12_03`. The reporting queries above exclude it. |
| Automated checks | 34 Worker tests, eight frontend tests, eleven legacy Firestore email workflow tests, and the static audit passed. |
| Browser checks | Loopback Chromium tested desktop and mobile in both languages, keyboard submit, duplicate signup, failure and retry, slow-connection protection, explicit confirmation, and unsubscribe. Images use synthetic data. |
| Recovery rehearsal | The synthetic D1 export restored into an isolated database with matching subscriber states, tokens, queued-email status counts, and foreign-key checks. |

See the existing [before-release desktop capture](../outputs/website-qa/v4-precision-frame/1440-en-full.png), [waitlist desktop QA](../outputs/website-qa/waitlist-cloudflare/worker-1440-en-pending.png), [Arabic mobile QA](../outputs/website-qa/waitlist-cloudflare/worker-320-ar-pending.png), and [unsubscribe QA](../outputs/website-qa/waitlist-cloudflare/worker-unsubscribe-en.png). The signed-in D1 console is the owner interface. Resend provider delivery confirms the receiving mail server accepted the message. Inbox folder placement can be checked in the recipient account.

Official references include [Workers limits](https://developers.cloudflare.com/workers/platform/limits/), [D1 pricing](https://developers.cloudflare.com/d1/platform/pricing/), [D1 export and import](https://developers.cloudflare.com/d1/best-practices/import-export-data/), [D1 Time Travel](https://developers.cloudflare.com/d1/reference/time-travel/), [Turnstile server verification](https://developers.cloudflare.com/turnstile/get-started/server-side-validation/), and [Resend quotas](https://resend.com/docs/knowledge-base/account-quotas-and-limits/).
