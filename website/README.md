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

Build the isolated Hosting artifact with `tools/website/prepare-worker-hosting.mjs`. The generated project pins the API origin and public widget for its environment, applies a narrow CSP and allowlists release assets. Publish with the generated `release-guard.mjs` after approval. It selects the appropriate Hosting channel and requires a healthy Worker with the expected contract and CORS. The root Firebase configuration contains the separate verification portal. [Operations guide](../docs/WAITLIST_CLOUDFLARE.md)

## App previews

The Explore, food story and Places previews are genuine captures of the Flutter app using its demonstration data. Regenerate them locally with `flutter test --no-pub tools/website/capture_preview_test.dart`. The footer credits the Places cover photo. The public social card uses the Explore capture. Release assets are versioned separately from archived source assets.
