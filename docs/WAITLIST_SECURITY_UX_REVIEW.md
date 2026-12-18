# Dishcrave website and waitlist review

This December 3 review documents the prior release. Use the [current operations guide](WAITLIST_CLOUDFLARE.md) for the next release.

December 3, 2026 · Local release candidate

[English preview](http://127.0.0.1:8788/?lang=en) · [Arabic preview](http://127.0.0.1:8788/ar/?lang=ar) · [Privacy preview](http://127.0.0.1:8788/privacy/?lang=en) · [Before-and-after gallery](http://127.0.0.1:8767/)

## Security audit and independent review

The baseline was the local `feature/alexandria-live-restaurants` worktree at `72280ac`, including existing uncommitted website and Worker files. Reconciliation covered the English and Arabic site, deployed headers and readiness, legacy Hosting routes, API routes, D1 schema and migrations, Turnstile, Resend and its outbox, secrets by name only, consent and token handling, dependencies, and the Cloudflare administrative access model. Production Hosting and Worker observations were read-only.

An independent security reviewer conducted the initial read-only review. Independent final checks re-reviewed the remediated code and tests, including the release-candidate hardening added after the first pass. A separate browser specialist tested the baseline and revised site. The security reviewers found no confirmed Critical or High customer-data exposure in the inspected public surface. Cloudflare account membership, provider settings, and other systems outside the published site and waitlist were outside the verification scope.

| Finding | Severity and disposition | Evidence and validation |
| --- | --- | --- |
| A resend could invalidate a still-current confirmation email | Medium · fixed | `backend/waitlist-worker/src/store.js` now accepts an unexpired link for the current enrollment. The D1 tests confirm using an older link, cancel the unsent replacement, and reject expired or revoked links. |
| A signup request could record unverified marketing consent or add arbitrary business names to a confirmation email | Medium · fixed for new jobs | `store.js`, `validation.js`, and `website/scripts/token-page.js` record optional consent on successful mailbox confirmation. The checkbox defaults off. New outbox jobs omit submitted names. Tests verify pending consent stays off, the confirm action may opt in, replay cannot modify the choice, and previous job payloads remain stable for retries. |
| A follow-up token remained usable after the recipient confirmed | Low · fixed | The profile update in `store.js` requires pending confirmation. The test checks that stored fields are unchanged and the neutral response stays the same. The browser no longer claims preferences were saved based on this neutral acknowledgement. |
| Public campaign attribution could match a marker excluded by the owner report | Medium · fixed | `validation.js` reserves internal test campaign prefixes. A synthetic regression verifies rejection and no subscriber write for both forms. Ordinary campaigns remain valid. |
| Rejected requests could spend the global admission budget, and missing edge bindings could leave expensive routes exposed | Low to Medium · fixed | `security.js` checks the local allowance first and hosted requests fail closed before D1 when the limiter is missing or broken. The synthetic tests exercise the configured budget, UTC rollover, parallel admissions, and fail-closed behavior. The candidate caps production admissions at 70 per UTC day with 95 reserved provider attempts. |
| Legacy unsubscribe expiry was ignored | Low · fixed | D1 checks the explicit expiry for imported links, with tests for expired links and standard open-ended unsubscribe links. |
| Public Hosting included the old admin notice and broader than necessary network access | Low · fixed in candidate | `tools/website/prepare-worker-hosting.mjs` limits public files, rejects symlinks, pins each Worker to its environment, removes the obsolete rewrite, and tightens CSP. Confirmation and unsubscribe pages use `no-store`. Checks cover excluded files, cross-environment endpoints, symlinks, and headers. |
| The Worker had vulnerable development-only transitive dependencies | Tooling · fixed | Scoped updates to `sharp`, `undici`, and `ws` under Miniflare cleared five audit entries in the isolated package. The clean install, audit, and Worker tests passed. |
| A second emailed link opened in the same tab could retain the first link’s state | Low · fixed | `token-page.js` handles new fragments, clears the optional checkbox, and ignores stale results. Browser and frontend checks cover explicit confirmation and no write on page load. |

The public API has no subscriber read, list, or export operation. Tested controls include strict request methods and schemas, bounded JSON parsing, exact allowed browser origins, server-side Turnstile validation, hashed purpose-specific tokens, bound SQL, neutral duplicate acknowledgements, and atomic subscriber and outbox writes. Cloudflare account permissions govern owner access to D1. No production signup, unsubscribe, real email, subscriber query, or secret rotation was performed.

## Privacy notice

The former infrastructure section was removed from the actual public HTML in both languages. The four-section notice has localized contents links and covers the data collected, necessary service-provider processing, potential processing outside the visitor’s country, language preference, device and connection information used to prevent abuse, email choices, unsubscribe, retention, and privacy rights. The Hosting artifact leaves operational docs and obsolete admin pages out of the public build.

A monitored privacy mailbox and a written retention schedule still require owner approval. The wording preserves the published commitment to provide a contact before public launch. Have the notice reviewed for applicable disclosure and cross-border requirements before release.

## Website and waitlist

UI/UX Pro Max's landing-page design-system, form validation and responsive-input guidance informed the tighter header, shorter value proposition, steadier form, and accessible in-form messages. The teal and cream identity, branded fonts, front-facing iPhone 17 Pro showcase, and genuine Explore capture remain. Both existing WebP sizes and the PNG match their baseline hashes. The bundled Cairo and Plus Jakarta Sans files remove external font requests. Reduced motion, keyboard navigation, distinct form and email-confirmation states, and LTR email entry in Arabic were checked.

| Visitor action | Previous copy | Revised experience |
| --- | --- | --- |
| Join | “Submitting…” | “Joining…” and inline status with repeat submission prevented |
| Request accepted | “If confirmation is needed, an email is queued.” | “One more step! Check your inbox for confirmation instructions, including your spam folder.” |
| Email service delayed | A request/queue explanation | “Confirmation emails may take a little longer. Check your inbox later.” |
| Network interruption | “We could not confirm your request.” | “Check your connection and try again.” The draft stays in the field. |
| Confirmation link expired | “Invalid or expired link” | “This link has expired” with a new-link action |
| Confirmation complete | Fully confirmed state only on the email action page | “You're on the list!” after a verified response |

Duplicate requests keep the same acknowledgement across subscriber states. The page does not claim that any individual email was sent based on a signup response. Arabic copy uses concise conversational wording and preserves the same distinctions.

## Validation

| Check | Command and result |
| --- | --- |
| Worker and D1 regressions | `npm --prefix backend/waitlist-worker test` · 41 passed, covering simulated provider retries, outbox state, access boundaries, malformed inputs, consent, quotas, and token transitions. |
| Dependencies | `npm --prefix backend/waitlist-worker audit --audit-level=high` · zero known advisories reported. |
| Frontend and bilingual markup | `node --test tools/website/frontend.test.mjs` · 13 passed. `node tools/website/build-locales.mjs --check` and `python3 tools/website/static-audit.py` passed. |
| Chromium fixture | `WEBSITE_QA_OUT=outputs/website-qa/security-ux/after-fixture node tools/website/browser-qa.cjs` · 18 width and language combinations from 320 to 1920 px, plus interaction and retry checks. The mobile navigation mode passed four more combinations. |
| Actual loopback Worker and D1 | `bash tools/website/run-worker-browser-qa.sh` · passed English and Arabic signup, implicit keyboard submit, duplicate and resend behavior, interrupted and slow requests, consent, confirmation and unsubscribe, and legacy admin-file exclusion. Fresh synthetic database only. |
| Independent browser review | Playwright and Chromium with axe detected zero violations in 14 sampled views. Keyboard navigation and focus, live-region structure, contact-field direction, FAQ, and reduced motion received focused checks. This was browser emulation and automated accessibility coverage. |
| Release artifacts | `node tools/website/prepare-worker-hosting.mjs production …` · 44 allowlisted public files and exact health/CORS checks for the configured origins. Wrangler production dry run validated the bundled code and bindings. |

Independent mobile lab captures used 150 ms latency and 1.64 Mbps download. In the 390 px runs, English layout shift dropped from 0.043 to 0 and Arabic from 0.038 to 0. The comparison blocked the legacy external font requests and loaded the candidate's bundled fonts. In that run, cold LCP increased from 732 to 908 ms in English and from 764 to 960 ms in Arabic. Warm captures remained close at 552–588 ms. The candidate removed a reproducible readiness-driven jump and external font requests. These timings are lab observations, with no production performance or cross-browser conclusion.

Evidence, screenshots of both languages at desktop and mobile sizes, signup submission and error examples, and confirmation and privacy captures are in `outputs/website-qa/security-ux/`. Restart the test preview with `bash tools/website/run-worker-browser-qa.sh --preview`.

## Release readiness and remaining decisions

The candidate is ready for owner visual approval. Firebase Hosting, Cloudflare Workers, D1 and Turnstile, and the Resend sending setup were preserved. This review made no changes to plans, production records, DNS, credentials, or production deployments. The compatibility and quota checks used an isolated database and simulated mail. The updated candidate still needs an approved staging check with managed Turnstile and Resend test credentials before a production rollout.

After approval, deploy the compatible Worker before the Hosting build so both confirmation request shapes are accepted. Retain that Worker compatibility during any Hosting rollback because already-open pages can continue sending the new payload. Existing confirmed consent, opt-outs, and the email queue are preserved. Previously pending records ask for optional marketing consent at mailbox confirmation. The rollout requires no D1 migration.

Residual risks include provider delays beyond a confirmation’s 48-hour lifetime, an email already in flight at the time of opt-out, and query-string tokens on legacy links in upstream logs. Monitor queue age and the provider budget and review log access. An email confirmation proves inbox control. Business ownership and correctness of submitted business details remain separate checks.
