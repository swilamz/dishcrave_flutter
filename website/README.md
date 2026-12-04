# Dishcrave website (internal developer guide; not a public asset)

The current live landing page is served by Firebase Spark Hosting. The waitlist uses the existing Cloudflare Workers, D1, Turnstile and Resend configuration. See [current operations guide](../docs/WAITLIST_CLOUDFLARE.md) for authoritative configuration and deployment history. The old Firebase Functions approach is archived in [WAITLIST_FIREBASE_LEGACY.md](../docs/WAITLIST_FIREBASE_LEGACY.md); do not deploy it.

## Local review and validation

From the repository root:

```sh
node tools/website/build-locales.mjs --check
python3 tools/website/static-audit.py
node --test tools/website/frontend.test.mjs
npm --prefix backend/waitlist-worker test
bash tools/website/run-worker-browser-qa.sh
```

The fixture browser suite is `node tools/website/browser-qa.cjs`. It uses loopback HTTP, synthetic responses and no production subscriber access. The Worker browser suite creates a fresh local D1 database and uses a documented dummy Turnstile key. No Resend credentials are loaded. For an interactive preview, use `bash tools/website/run-worker-browser-qa.sh --preview` when ports 8787 and 8788 are free. Review at http://127.0.0.1:8788/?lang=en or http://127.0.0.1:8788/ar/?lang=ar; use synthetic email addresses only. Confirmation emails are not sent from this preview.

## Release safety

**Do not deploy the website from the root Firebase configuration.** It retains the obsolete Functions rewrite. Prepare the Hosting-only release with `tools/website/prepare-worker-hosting.mjs` as described in the operations guide. The generated artifact removes the obsolete rewrite, restricts CSP to needed origins, and allowlists public assets. It excludes admin pages, private documents and configuration files. Use its own isolated Firebase configuration and directory for a future owner-approved deployment. Never deploy the shared application Functions/rules/indexes as part of this website release.

The December 3 website/security review and proposed changes are local only. See [review report](../docs/WAITLIST_SECURITY_UX_REVIEW.md). The prepared candidate and synthetic review screenshots are under `outputs/website-qa/security-ux/`. Keep audit logs, deployment metadata, local database files and secrets out of the Hosting artifact and any public preview.

## Approved artwork

The real Flutter Explore capture, both WebP variants, existing custom device frame and approved brand assets are retained. The capture shows bundled example content, not a live catalog or a physical-device photograph. The status overlay is decorative. Do not regenerate or replace these assets as part of routine privacy or copy edits. Asset provenance and historical visual evidence are in the archived guide.
