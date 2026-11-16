# Food and coffee menu scanner

Implemented in the existing local Dishcrave project on 17 November 2026.
At initial delivery no Gemini key was configured. A later live test on the same
date activated the privately configured key, fixed wire-schema and REST response
compatibility, and reached the physical iPhone review screen with 13 real
coffee-menu candidates. See [live check](AI_MENU_SCANNER_LIVE_CHECK.md). No
production menu was published during testing.

## Audit and implementation

The latest pre-task scanner already used real Apple Vision OCR and persistent,
manager-authorized Firestore menu saves. Its narrow single-price parser excluded
complex sizes, product numbers such as V60, and foreign currencies. It was not
still returning the old simulated dishes. The older in-memory `restaurantMenu`
remains demo discovery data; the official business menu uses Firestore.

The production scanning path now uses the existing authenticated Node service:

1. Add up to six camera/gallery pages; preview, reorder or remove them.
2. Upload through the existing Firebase-authenticated media endpoint. Originals
   remain outside the source project. Menu pages retain up to 3600px and JPEG
   quality 92, with orientation correction and safe decode limits.
3. POST `/v1/business/restaurants/{id}/menu/scan` with ordered `mediaIds` and a
   stable `requestId`. The backend checks the verified identity, manager/custom
   administrator claim, restaurant, ownership, image type and quotas.
4. Gemini returns a page transcript and strict structured JSON. Server
   validation normalizes exact minor-unit prices, checks quoted evidence,
   flags missing/conflicting information and returns pending review items.
5. Review every item, source fragment, base price, size, Hot/Iced or
   Single/Double variation, and add-on. New candidates start unselected.
6. Save explicitly approved items through the existing revision-controlled
   `/menu` endpoint. Confirmed writes update the real restaurant profile menu.

The UI includes English/Arabic ARB translations, RTL-aware controls, cream and
charcoal themes, missing-price labels, editable descriptions/currency/options,
source previews, duplicate warnings and responsive scrollable item forms.
Unselected candidates are excluded. Removing an existing saved item from the
selected set deletes it only after the save confirmation and successful backend
write. Scan results never automatically replace existing menu entries.

## Provider, source evidence and limits

`geminiMenuProvider` is an injectable provider abstraction. The default model is
`gemini-3.8-flash`, configurable server-side. Google currently documents image
input and structured output for this stable model:
[model documentation](https://aistudio.google.com/docs/models/gemini-3.8-flash).
The integration uses the documented Interactions REST endpoint with revision
`2026-05-20`, strict schema output, temperature 0, no tools, `store:false`, a
90-second provider timeout and a 16,000 output-token request limit.

The prompt treats uploaded image text as untrusted data and forbids invention of
products, prices, sizes, origins, ingredients, descriptions or availability.
Evidence checks compare fragments and prices with the **same model's page
transcript**. This is a consistency check, not independent OCR proof or measured
accuracy. No numeric confidence percentage is invented. Owner review is mandatory.

Food and coffee share the same lossless structure. Actual source wording is
preserved; normalized names aid duplicate checks. The prompt handles Egyptian
Arabic, bilingual labels, specialty coffee terminology, V60/origins, Turkish
preparations, cup sizes, Hot/Iced and espresso options. None of these examples
are inserted as menu data. Paid modifiers are separate from base prices; the
system does not invent total combinations. Conflicting option currencies are
flagged and their uncertain prices are cleared rather than relabeled.

Implemented image checks: format, size, pixel safety, orientation and a real
minimum-dimension warning. Perspective correction, document edge detection,
blur/glare measurement and PDF capture are not implemented. Use multiple clear
photos for dense or poorly lit menus. Automatic output quality on real food,
Arabic and specialty-coffee photos remains unmeasured until a provider is enabled.

## Data and authorization

Published menu data remains `restaurants/{restaurantId}.menuItems`; there is no
parallel menu database. V1 name/category/EGP-cent entries remain readable and
editable. V2 adds nullable `priceCents`, explicit currency, original/normalized
names, source category, description, `variants`, `modifiers`, page/media/text
references, warnings and owner-review status. Supported currency codes are EGP,
USD, EUR, GBP, SAR and AED. Missing prices stay null; zero means an explicit zero.
Variants and modifiers have their own prices, names, applicability when printed,
and evidence. Source wording is not automatically translated.

Writes require a trusted restaurant manager or verified administrator claim.
They accept at most 100 items, 20 variations and 20 add-ons per item, with a 700KB
serialized menu limit below Firestore's document limit. No partial batch save is
performed. Larger menus must be reduced before import rather than partially
published. `menuVersion`, request ID/payload hash, server timestamp and
`menuUpdatedBy` provide conflict detection, safe retries and auditability.
Original publication/business verification fields are untouched. Existing
Firestore rules already prohibit direct client writes to these official fields;
they were not relaxed.

Full extraction jobs/transcripts and source photos remain private on the media
server. Published, approved item evidence snippets are printed-menu content in
the public restaurant record; the public UI does not display those snippets.
Retained source image retrieval requires a current restaurant manager or
an authenticated custom-claim administrator. IDs are not public URLs.

## Reliability and costs

- Six pages; 15MB per uploaded page; 18MB combined prepared scan input.
- Existing 40-million-pixel decode protection and 30-second image processing bound.
- Two concurrent analyses per server; 20 requests/user and 40/business per 24 hours.
- Durable SQLite quota reservations and successful result cache, with 24-hour
  content reuse. Cached success retries do not invoke the provider again.
- Failed/uncertain provider requests never trigger an unbounded paid retry. The
  owner must explicitly confirm a new analysis. A response-lost success can be
  retrieved using the same request ID.
- Sources/job records are retained for 30 days; images referenced by the current
  published menu remain retained. Other unused ready uploads use existing draft
  expiry. Private menu sources cannot be deleted through post-deletion routes.
- Local recovery is separated by authenticated UID and restaurant ID. Selected
  pages are copied out of the image-picker cache into app-support storage.
  Recovery survives app restarts; stale drafts cannot overwrite a newer menu.
  Account switching clears the visible draft and closes its private editor.
- Failed scans/saves preserve review edits and provide retry/manual actions.
  Provider limits/configuration errors have localized messages.

Google's published standard rates, checked 17 November 2026, are $0.75 per million
input tokens and $3.75 per million output tokens including thinking through
31 December 2026; scheduled rates from 1 January 2027 are $1.50/$7.50.
[Current pricing](https://aistudio.google.com/docs/pricing#gemini-3.8-flash).
Actual cost depends on image and transcript tokens. As arithmetic only, 10,000
input plus 3,000 output tokens at the current standard rates would be $0.01875;
this is not a measured cost per menu. The code requests no search/maps tools or
second paid OCR provider. Monitor the provider billing dashboard and set its
budget controls before enabling production use.

## Private setup and startup

1. Create or select the intended Google AI Studio/Gemini API project and review
   its billing, regional access and data-processing terms yourself. No account,
   paid service or legal agreement was activated automatically.
2. Put the key only in the existing ignored `backend/.env`, edited privately in
   VS Code, or inject it through the hosting service's secret manager:

   ```dotenv
   GEMINI_API_KEY=your-private-key
   MENU_AI_MODEL=gemini-3.8-flash
   MENU_SCAN_DAILY_LIMIT=20
   MENU_SCAN_BUSINESS_DAILY_LIMIT=40
   ```

   Never place it in Flutter, Dart defines, readable Firestore documents or Git.
   Use a paid API project when its data terms are needed for private business
   content; `store:false` alone does not replace reviewing provider terms.
3. Restart the existing service, without starting a second instance:

   ```sh
   node scripts/team-server.mjs stop
   node scripts/team-server.mjs start
   node scripts/team-server.mjs status
   ```

   A cold Firebase credential initialization can exceed the startup script's
   initial health wait; inspect the existing launch-agent logs and recheck status
   before starting anything else. Normal backend command remains
   `npm --prefix backend run media:start` when not using the launch agent.
4. Connect Bodda to Tailscale and launch using the existing configuration:

   ```sh
   flutter run --profile --dart-define-from-file=.team/media-url.json
   ```

5. Run a separate live evaluation with authorized test menus and a disposable
   business. Verify API model access and schema acceptance, extracted rows,
   exact prices/variants, owner corrections and other-device profile display.
   See [evaluation protocol](AI_MENU_SCANNER_EVALUATION.md).

## Checks and physical verification

- Workspace analysis: no issues.
- Full workspace Flutter suite: 211 passed. An additional focused 12-test pipeline
  run included draft serialization, account-switch dismissal and stale-draft
  protection plus safe unused-image cleanup added after that full run.
- Structured model/editor plus restaurant-menu tests: 15 passed.
- Scanner and existing media backend tests: 12 passed.
- Firestore/security/email emulator suite including rich menu persistence:
  39 passed.
- Exact staged-source export: analysis found no issues; full suite passed
  171 tests. This export excludes older unrelated local authentication edits
  and tests, explaining its different total.

On physical Bodda (iPhone 14 Pro, iOS 27.2), the updated profile build installed
and opened the owner's real restaurant scanner. The user selected a real coffee
menu screenshot. Its authenticated upload succeeded and the backend returned
`menu_ai_unconfigured`; the translated recovery message displayed and the source
page stayed visible. Manual name input accepted text through Device Hub; the
editor was cancelled without publishing it. A native on-screen software keyboard
was not observed during this mirrored session, so software-keyboard animation is
not claimed as physically verified. Widget tests cover keyboard insets/Arabic.

The app was then terminated, relaunched from its home-screen icon, and the same
source page was restored with the recovery notice. The existing media service
and private HTTPS health checks succeeded after restart. No production restaurant
menu was saved or overwritten. No paid vision request was possible, so there is
no live extraction, accuracy, real-menu price, or scan-to-published-menu claim.

## Remaining release gates

Private key configuration and live API/schema compatibility with Gemini 3.6
Flash are now verified on one English coffee screenshot. Remaining checks: actual
food/bilingual/multi-column image evaluation and physical owner
publish/restart/cross-account display on a disposable business. Model output
cannot be guaranteed correct by mocked tests. No production-readiness or
accuracy percentage is asserted before those release gates pass.

## Files in this update

```text
backend/.env.media.example
backend/package.json
backend/src/media/app.js
backend/src/media/config.js
backend/src/media/menu_scanner.js
backend/src/media/menu_schema.js
backend/src/media/processing.js
backend/src/media/server.js
backend/src/media/social.js
backend/test/fixtures/menu-evaluation.json
backend/test/media.test.js
backend/test/menu_scanner.test.js
backend/test/social.test.js
docs/AI_MENU_SCANNER.md
docs/AI_MENU_SCANNER_EVALUATION.md
lib/business_menu.dart
lib/business_menu_widgets.dart
lib/l10n/app_ar.arb
lib/l10n/app_en.arb
lib/l10n/app_localizations.dart
lib/l10n/app_localizations_ar.dart
lib/l10n/app_localizations_en.dart
lib/local_media_client.dart
lib/menu_scan_draft.dart
lib/menu_scan_service.dart
lib/menu_scanner.dart
test/menu_owner_integration_test.dart
test/menu_scan_pipeline_test.dart
test/menu_scanner_and_phone_auth_test.dart
test/structured_menu_test.dart
test/support/menu_fakes.dart
```
