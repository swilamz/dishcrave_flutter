# Dishcrave waitlist operations

Firebase Hosting serves the site in project `dishcrave-app`, site `dishcrave-online`. Cloudflare Workers handles signup, Turnstile validation, D1 storage and Resend confirmation mail. The website works with Firebase Spark.

| Environment | Website | Worker and database |
| --- | --- | --- |
| Local | `http://127.0.0.1:8788` | `127.0.0.1:8787`, fresh local D1, dummy Turnstile |
| Staging | `https://dishcrave-online--waitlist-staging-z8r58mi5.web.app` | `dishcrave-waitlist-staging.abdoswilam79.workers.dev`, `dishcrave-waitlist-staging` |
| Production | `https://dishcrave.online` | `dishcrave-waitlist.abdoswilam79.workers.dev`, `dishcrave-waitlist` |

The configured staging channel's recorded expiration was December 9, 2026. Verify it in Firebase before release. If Firebase issues a different preview origin, update the staging-only CORS and site URL in Wrangler and the staging Turnstile hostname before rebuilding. Staging accepts only configured simulator addresses. The production origin allowlist also includes `https://dishcrave-online.web.app` and `https://dishcrave-online.firebaseapp.com`.

## Local preview and checks

```sh
npm --prefix backend/waitlist-worker ci
npm --prefix backend/waitlist-worker test
node --test tools/website/*.test.mjs
node tools/website/build-locales.mjs --check
python3 tools/website/static-audit.py
node tools/website/safety-check.mjs
node tools/website/browser-qa.cjs
bash tools/website/run-worker-browser-qa.sh
bash tools/website/run-worker-browser-qa.sh --preview
```

Use ports 8787 and 8788 with synthetic addresses such as `diner@example.test`. Preview mode keeps the local Worker and website running until interrupted. The automated browser suite exercises confirmation and unsubscribe using isolated D1 fixtures.

## Owner reporting

Generate the aggregate queries for the intended environment and paste them individually into the matching database's Console under Cloudflare Storage & databases → D1. Access is governed by your Cloudflare account permissions. Give access only to authorized operators with the narrowest available permissions. This repository has no public subscriber or export API.

```sh
node backend/waitlist-worker/scripts/owner-metrics.mjs production
```

- **Confirmed identities** deduplicates verified consumer and business interests by email. **Confirmed consumers** and **confirmed businesses** count verified interests independently. Pending and opted-out interests stay visible in their own columns.
- Compare first accepted and first confirmed interests by role, language and source. Use a signup cohort when calculating a confirmation rate because a confirmation may arrive days after submission. The dated aggregates are activity totals, so same-day ratios may be misleading.
- Campaign links use `?utm_source=whatsapp`, `instagram`, `facebook`, `restaurant_community`, `startup_community`, `direct` or `other`. Unknown values fall back to `direct`. The client honors GPC and DNT. Public interaction counts are directional and can include anonymous retries or automated traffic. Use D1 confirmations for registered totals. Local and staging QA use separate databases. The SQL excludes the reserved `internal_release_test_*` campaign from subscriber analytics.
- Check queued, retrying, delayed and failed jobs and remaining budgets in D1. Check Resend **Emails** for provider delivery and bounce outcomes and **Usage** for team quotas. An accepted provider message ID means Resend accepted the send request. SMTP delivery, inbox placement and email confirmation are separate events.
- Review confirmation totals and the queue daily during a large campaign and weekly during quiet periods. Investigate repeated provider errors or jobs delayed over 15 minutes. Record version IDs and aggregate incident counts in a private operations log.

## Capacity and delivery

| Local policy | Production | Staging |
| --- | ---: | ---: |
| Signup admission slots per UTC day | 70 | 3 |
| Separate resend slots per UTC day | 8 | 1 |
| Provider attempts per UTC day | 95 | 5 |
| Provider attempts per UTC month | 2,985 | 15 |

An admission slot is deduplicated by UTC day, hashed IP, role and normalized email. The same address changing IP can consume another slot. Each IP has a shared signup budget of 8 per minute and 30 per UTC day, plus separate resend limits. Group traffic on shared Wi-Fi can hit the per-client limit. A temporary rate limit sends `Retry-After`. The admissions switch leaves confirmation and unsubscribe accessible.

The Worker attempts initial mail as soon as it saves the signup. A scheduled recovery run checks for up to five due jobs each minute. Existing cleanup still runs every five minutes. Each email has a two-minute lease and up to five provider attempts. Retries respect provider backoff and quotas. Uncertain sends retain the same idempotency key for a bounded 23-hour retry window. A fresh confirmation window is armed when a queued mail becomes sendable. A permanent failure stays recorded for review. During an outage, check the provider and queue before allowing more sends. Use the public resend flow for eligible pending contacts once delivery recovers. Resend acceptance records the handoff. Delivery to the recipient's mail server can take longer.

Free-tier planning uses Workers' 100,000 requests/day and 10 ms CPU per request, D1's 5 million rows read and 100,000 written/day with 5 GB total storage, and Resend's 100 messages/day and 3,000/month. Provider allowances may be shared with other projects and can change. Verify available capacity before a large campaign. [Workers limits](https://developers.cloudflare.com/workers/platform/limits/) · [D1 pricing](https://developers.cloudflare.com/d1/platform/pricing/) · [Resend pricing](https://resend.com/pricing) · [Resend rate limits](https://resend.com/docs/api-reference/rate-limit)

## Private Telegram alerts

The production Worker queues an alert when a signup is successfully confirmed. The Telegram message gives the list, confirmation time in Cairo and current number of unique people on the confirmed waitlist. Someone on both lists counts once. Subscriber contact details and confirmation links stay in the waitlist system. An interest generates one alert, and existing confirmations are excluded. The Worker tries to send immediately and checks for pending alerts on its minute schedule. Telegram failures use bounded retries and respect rate limits. A timeout after Telegram accepted a message can rarely produce a duplicate on retry. Confirmation emails use their own Resend quota.

Apply migration `0004_owner_alerts.sql` and deploy the Worker before pairing. Create a dedicated bot with [@BotFather](https://t.me/BotFather). From a local Terminal in this repository, run:

```sh
bash backend/waitlist-worker/scripts/link-telegram-alerts.sh
```

Paste the bot token into the hidden prompt. Open the one-time link and press **Start** in the bot's private chat. The script stores the token and chat ID as Cloudflare Worker secrets and sends one test Telegram message. Keep the token out of chat, screenshots and source control. The alerts stay inactive while either secret is missing. To stop alerts, remove the two Telegram secrets from the production Worker or block the bot. [Telegram bot setup](https://core.telegram.org/bots/tutorial)

Send `/total` in the paired chat to get the current number of unique confirmed emails. Migration `0005_telegram_commands.sql` stores the status of the bot's webhook registration. The Worker checks the webhook secret supplied by Telegram and the paired private chat before answering. [Telegram Bot API](https://core.telegram.org/bots/api#setwebhook)

## Approved release procedure

1. Run the local checks and review the before-and-after previews. Record the current Hosting and Worker versions for rollback. Review the staging D1 migration list.
2. Apply the pending additive migration in the approved environment, then deploy the matching Worker. Review the Worker bindings before both operations. The existing `UNIQUE(type, normalized_email)` key remains in place. Migration `0003_interests.sql` adds hashed preference grants, an email template version, consent history, aggregate views and counters. It preserves subscriber IDs, tokens, queued mail and existing consent. Stage and validate before applying it in production.
3. Set `TURNSTILE_SECRET_KEY`, `TOKEN_SIGNING_SECRET`, `RATE_LIMIT_SECRET` and `RESEND_API_KEY` in each Worker's secrets. Use different values for staging and production, keep the existing signing key through ordinary releases and scope Resend keys to the verified sender domain. Verify Resend's DKIM, SPF and bounce records on the existing `mail.dishcrave.online` zone. Use a simulator recipient for staging.

From `backend/waitlist-worker`, the staging commands are:

```sh
node_modules/.bin/wrangler d1 migrations list DB --env staging --remote
node_modules/.bin/wrangler d1 migrations apply DB --env staging --remote
node_modules/.bin/wrangler deploy --env staging
```

For the separately approved production rollout, use `--env production` after reviewing the production database and Worker binding. Secrets belong in the corresponding Cloudflare environment.

4. Use the isolated artifact generator from the repo root. Production requires the pinned public production widget key and all three origins. Staging requires its own public key and exact configured preview origin.

```sh
node tools/website/prepare-worker-hosting.mjs staging \
  https://dishcrave-waitlist-staging.abdoswilam79.workers.dev \
  "$STAGING_TURNSTILE_SITE_KEY" \
  https://dishcrave-online--waitlist-staging-z8r58mi5.web.app

node tools/website/prepare-worker-hosting.mjs production \
  https://dishcrave-waitlist.abdoswilam79.workers.dev \
  "$PRODUCTION_TURNSTILE_SITE_KEY" \
  https://dishcrave.online \
  https://dishcrave-online.web.app \
  https://dishcrave-online.firebaseapp.com
```

5. In the printed artifact directory run `node release-guard.mjs --offline` to verify the manifest. To publish after approval, run `node release-guard.mjs --publish-staging` for staging or `node release-guard.mjs --publish-production` for production. The wrapper selects the project, site and channel behavior. It checks healthy contract v2 and exact CORS before calling Firebase. Firebase's predeploy hook checks again. Use the artifact's wrapper every time. Root Firebase configuration serves the verification portal. [Firebase Hosting targets](https://firebase.google.com/docs/hosting/multisites)
6. In staging, verify both roles in both languages, double opt-in, unsubscribe, role isolation, email delivery, queue recovery, the aggregate queries and confirmation links issued by the previous release. Use an authorized simulator or test account. For future production smoke tests, separately authorize the least intrusive interaction and record the outcome.

## Recovery and retention

If release health fails, suspend new admissions using `WAITLIST_ADMISSIONS_ENABLED=false` when appropriate. Keep token routes and existing jobs online. For a frontend regression, use Firebase Hosting release history to restore the prior version. For a Worker regression, verify compatibility with the additive migration and active template versions before rolling it back. Restoring a prior Worker can reintroduce older duplicate-response behavior and leave newer queued templates unreadable. In that case keep admissions closed and fix forward. Preserve D1 and its new columns during application rollback. A D1 point-in-time restore can discard later registrations and decisions and requires a separate data recovery plan. [Firebase release management](https://firebase.google.com/docs/hosting/manage-hosting-resources) · [D1 migrations and recovery](https://developers.cloudflare.com/workers/wrangler/commands/d1/)

The existing scheduled cleanup prunes expired tokens after seven days if no active mail needs them, and expired rate-limit buckets after one day. Operational proposals for owner approval include reviewing abandoned pending interests after 30 days, reducing old resolved outbox details after 90 days and retaining aggregate traffic for 12 months. Preserve the minimum necessary consent and suppression history and address backups when applying a retention policy. Keep backups in access-controlled storage under a documented retention schedule. Review local privacy obligations and publish the owner's verified contact channel before public launch. New deletion schedules are outside this release.
