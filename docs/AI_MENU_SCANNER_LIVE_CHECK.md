# Live Gemini scanner check — 17 November 2026

The privately configured key was accepted. A read-only model lookup returned
HTTP 200. No credential value was printed, added to Flutter or committed.

## Confirmed integration fixes

1. Gemini 3.8 Flash returned HTTP 503 high demand. The MacBook's ignored local
   configuration now selects the supported `gemini-3.6-flash` model for this test.
   The repository's configurable default remains 3.8; no automatic paid fallback
   loop was introduced.
2. A real 3.6 request exposed HTTP 400: nested bounded arrays produced too many
   constrained-decoding states. `menuWireSchema()` now sends a structural grammar
   without array/string/numeric bounds or pattern/format annotations. The strict
   Zod extraction schema still enforces all original limits after generation.
3. The successful REST body used `steps -> model_output -> content`, not the SDK's
   `output_text` convenience field. `parseMenuInteraction()` now handles this
   shape, ignores thought/user/tool content, and requires completed, valid JSON.
   Existing SDK/flat output compatibility is retained. The captured real response
   was replayed offline through the corrected adapter before the phone retest.

The existing authenticated backend was restarted and private HTTPS health passed.
The owner then initiated a new scan on Bodda and the actual application workflow
completed with `provider=gemini`, `model=gemini-3.6-flash`. Device Hub's click API
was unavailable, so the owner tapped Scan and the confirmation; the resulting
screen was directly observed through Device Hub.

## Real sample result

The owner selected a tall English Starbucks coffee-menu screenshot. The backend
returned 13 real candidates and the physical phone displayed **Review scanned
menu / Items in review: 13**. New items were unchecked and Save approved items
was disabled until owner approval.

| Source item | Returned base price |
| --- | --- |
| Toffee Nut Latte | EGP 160 |
| Iced Toffee Nut Latte | EGP 160 |
| Toffee Nut Cream Iced Americano | EGP 150 |
| Toffee Nut Cream Iced Matcha Latte | EGP 180 |
| Toffee Nut Coffee Frappuccino | EGP 185 |
| Toffee Nut Creme Frappuccino | EGP 185 |
| Hot Caramel Macchiato | EGP 165 |
| Cafe Americano | EGP 125 |
| Matcha Latte | EGP 155 |
| Teavana (TM) English Breakfast Tea | EGP 100 |
| Teavana (TM) - Earl Grey Tea | EGP 100 |
| Cappuccino | EGP 135 |
| Dulce De Leche Latte | null; currency also awaiting owner confirmation |

Visual comparison with the selected source confirmed the twelve visible prices
and thirteen item names. The final item's price is outside the screenshot and
was correctly left blank. The unrelated “Add EGP 50” ordering prompt was not
assigned as its price. This is one clear English coffee screenshot, not a
representative food/Arabic/variants accuracy benchmark. No real menu was saved,
replaced, or published. All candidates remain for the owner's review.

## Draft-upgrade regression

A separate deterministic test reproduced that absolute iOS app-support paths
can retain a previous container UUID. New local drafts now store portable owned
image references, and surviving legacy copied images resolve within the current
app-support root. Only generated filenames are eligible; originals, traversal
paths and unrelated files are not deleted or rewritten as owned files.

Three new migration tests plus the existing twelve pipeline tests passed. This
fix is not presented as the cause of a transient phone thumbnail placeholder.
The migration code is validated locally and will be included in the next iPhone
build; today's live test used the already installed scanner UI with the fixed
backend.

## Verification

- Flutter analysis: no issues.
- Full local Flutter suite: 218 passed.
- Scanner adapter tests: 9 passed, including real REST-shaped output and strict
  post-generation bounds.
- Existing media tests: 5 passed.
- Existing Firestore rules/ownership were unchanged by this follow-up; their
  previously reported emulator result remains 39 passed, not a new run here.
- Live provider request: HTTP 200, completed response, strict normalization passed.
- Authenticated phone scan: completed backend job; actual 13-item review visible.
- No production publishing, Arabic live extraction, cup-size/Hot-Iced live photo,
  or cross-device published-menu test was performed in this check.

Raw screenshots, provider response bodies and private configuration are outside
Git. Only application code, tests and this report are included in the update.

## Follow-up files

- `backend/src/media/menu_scanner.js`
- `backend/test/menu_scanner.test.js`
- `lib/menu_scan_draft.dart`
- `test/menu_draft_upgrade_test.dart`
- `docs/AI_MENU_SCANNER.md`
- `docs/AI_MENU_SCANNER_LIVE_CHECK.md`
