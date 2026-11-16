# Food and café menu scanner evaluation

## What this fixture establishes

`backend/test/fixtures/menu-evaluation.json` is a synthetic ground-truth corpus.
It contains 15 cases, 33 logical products, 10 variant options, three paid
modifiers, six absent base prices, and one explicitly free product. These counts
describe the fixture. They are **not accuracy results**.

No text or expected price in this corpus is claimed to come from a real business.
Never import these products into production restaurant records. Provider mocks
derived from the expected answers exercise validation and persistence contracts;
they cannot demonstrate that an image model can read a photograph correctly.

The cases cover:

- English burgers, pizza, pasta and desserts, including decimal prices.
- Egyptian Arabic food and café names, Arabic-Indic digits and decimal marks.
- Hot/Iced Latte options, Small/Medium/Large columns, Single/Double espresso.
- V60 and the explicitly printed Ethiopia Yirgacheffe origin, without inferred
  tasting notes or roast details.
- One bilingual English/Arabic product rather than two products.
- Explicit Latte add-ons, kept separate from its base price.
- EGP, USD and EUR values without exchange-rate conversion.
- Unreadable and absent prices represented as `null`, contrasted with printed 0.
- Non-price numbers such as 250 ml, 12 oz, 18 g, V60 and 100% Arabica.
- Two overlapping source pages, a malicious instruction embedded in menu text,
  and an unreadable-image case.

The unreadable case's bracketed text is harness metadata. A future image test
must render a blank/noise image instead of putting that note onto a menu image.

## Deterministic checks

Each case supplies `sourcePages`, `expectedItems` and explicit constraints.
Prices use integer minor units; 120.50 EGP is 12050. Preserve official source
names, categories and source-page associations. A bilingual item's two labels
may be represented by `name` plus `originalName`; that representation still
counts as one logical product.

Evaluate these independently:

| Measure | Definition |
| --- | --- |
| Item precision | Matched, source-supported logical items / extracted logical items |
| Item recall | Matched expected logical items / expected logical items |
| Exact price | Correct amount **and currency**, including null/zero distinctions, / expected price slots |
| Category assignment | Correct source section / matched items with a source section |
| Variant association | Correct item + option label + amount + currency / expected variant options |
| Add-on association | Correct item/scope + modifier label + surcharge / expected modifiers |
| Duplicate detection | Correct overlapping/bilingual duplicate decisions / annotated duplicate decisions |
| Hallucinated item rate | Items with no source support / extracted logical items |
| Owner correction rate | Owner-modified extracted fields / reviewed extracted fields |

Report precision and recall separately; abstaining on all uncertain text can
improve precision while making the scanner unhelpful. Count blank/unreadable
fields as abstentions, not correct fabricated values. Report Arabic and coffee
subsets separately. Do not count a correct base price as a correct size table.

A model-produced transcript and model-produced structured answer are correlated
outputs. Matching the answer to that transcript is a useful consistency check;
it is **not independent proof** that either matches pixels in the image. All
extracted results require the authorized owner's review.

## Proposed release gates

These are proposed gates for a future consented image evaluation, not achieved
results or a promise of model performance:

- Zero unflagged invented products, prices, sizes, descriptions or origins.
- 100% of missing/unreadable prices remain null until explicitly corrected.
- At least 99% exact amount-and-currency accuracy on readable price slots.
- At least 98% correct variant/add-on-to-product associations.
- At least 98% item precision and 95% item recall on readable products.
- No save of an unapproved extracted item; 100% success for authorization,
  duplicate-request, stale-revision and cross-business rejection tests.

Always show denominators. The small synthetic corpus cannot establish a strong
statistical confidence interval or generalize to Egyptian businesses. Expand to
at least 100 legitimately obtained menu pages across food and café businesses,
including distinct fonts, tables, bilingual layouts, lighting conditions and
camera angles before making an accuracy claim. Maintain a held-out subset that
is not used for prompt tuning.

## Live evaluation procedure

1. Configure the backend provider privately. Do not put keys in Flutter or the
   fixture. Record provider/model/version and evaluation date.
2. Obtain permission to use actual food and café menus, or render these synthetic
   source pages as clearly labelled test images. Synthetic renders remain
   synthetic, even when photographed on an iPhone.
3. Have two reviewers independently transcribe names, currency, prices, variants,
   modifiers and source regions. Resolve disagreements before scoring.
4. Run one explicit live scan per case; keep live paid calls out of ordinary
   automated tests. Record image hashes, source page order, provider outcomes,
   latency and usage returned by the provider. Do not log private menu images or
   user tokens in general application logs.
5. Score the independent source annotations with the definitions above. Record
   failure cases and abstentions, including unreadable text, ambiguous currency,
   unsupported units and missing price columns.
6. In a disposable authorized business, correct a result, approve selected items,
   save, restart the app and verify the same structured menu from another
   authenticated session. Never overwrite a real restaurant's menu for QA.
7. Repeat provider-offline, media-offline, interrupted request, quota exceeded,
   account-switch, simultaneous-save and retry scenarios. Failures must preserve
   the owner's review draft and must not report a successful save.

## What remains unmeasured

This document does not certify live Gemini extraction, recognition of actual
Arabic photographs, blur/glare classification, physical camera capture, or
cross-device publication. Those require explicit live runs and suitable input
images/accounts. Deterministic mocked test results must be reported separately
from image recognition results. The implementation report records the commands
actually run and the observed physical-device checks.
