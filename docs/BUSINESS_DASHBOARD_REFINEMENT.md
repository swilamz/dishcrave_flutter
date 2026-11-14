# Owner dashboard refinement and recorded trends — 2026-11-15

Continues the restaurant-profile redesign in the existing local Flutter workspace. The owner's actual dashboard was inspected in the iPhone 18 Pro simulator before implementation.

## Implemented

- Replaced fixed-width cards and the disconnected Tagged Posts card with a responsive four-metric grid. Normal phone widths show two equal columns; wide layouts can show four; narrow accessibility layouts stack cards. Each row shares its tallest label height, including Arabic labels.
- Added a clear dashboard title, compact restaurant logo/name/verified identity, the stored street address and localized follower count. The verified badge continues to use server-controlled approval status.
- Put analytics before profile completion. The completion panel uses the actual seven existing completeness fields and links to the existing editor or verification application as appropriate. Verification notes and the existing email-verification notice remain available.
- Grouped public profile, restaurant editing and photos/menu management into one consistent action section. Recent Mentions, Top Posts and Customer Feedback use separate tabs with distinct loading, retry and empty states.
- Preserved the existing member-authorized routes, avatar navigation, post viewer, engagement counts and restaurant media storage. Mentions use one bounded 50-record subscription shared by Recent/Top, show up to 20 recent records, and rank up to five top posts with the existing engagement cache and four concurrent requests. Feedback preserves the existing 30-record bound.
- Moved Firestore/API adapters into a repository and cached request objects outside rebuilds. Switching 7/30/90 days makes one new analytics subscription and one tagged-count comparison request, while preserving unrelated content listeners. Failed metric loads show errors/retry rather than pretending to be zero. Pending values show loading states. Private analytics, notes and customer-content listeners start only after membership is confirmed from the server restaurant record.

## Green/red indicators and graphs

- Each metric compares the selected window with the immediately preceding equally long window. Both use the same inclusive UTC calendar-day boundary, including today in the selected window.
- Higher recorded volume shows a green up arrow; lower volume shows a red down arrow and percentage; equal volume shows a neutral No change label. Arrows/text accompany color. A zero previous baseline shows New activity instead of an infinite percentage.
- Views, saves and directions have small daily sparklines based on the existing private dailyMetrics documents. Missing event-day documents represent zero recorded events. No synthetic production points or sample declines were inserted.
- The daily query is bounded to two selected periods: at most 180 existing daily documents for the 90-day view. Tagged Posts compares two aggregate count queries on real restaurant-tagged post timestamps. It does not invent a daily tagged-post series.
- Charts run earliest-to-latest from left to right independently of RTL interface direction. These are recorded engagement counts, not revenue, profit or a forecast.
- English/Arabic labels, readable light/dark colors, high-contrast green/red trend text and accessible previous/current totals are included. Long daily series have a concise day-count/minimum/maximum screen-reader summary. Charts use Flutter CustomPainter and add no dependency or animation burden.

## Files

- `lib/business.dart` — existing Dashboard route now delegates to the refined owner dashboard; existing editors, application and social routes remain.
- `lib/business_dashboard_screen.dart` — responsive layout, request lifecycle, metric/content states and manager actions.
- `lib/business_dashboard_repository.dart` — private analytics adapters, UTC periods, real historical comparisons and bounded post ranking.
- `lib/business_metric_trend.dart` — green/red indicators and daily sparkline painter.
- `lib/l10n/app_en.arb`, `lib/l10n/app_ar.arb` — new dashboard/trend strings only.
- `lib/l10n/app_localizations.dart`, `lib/l10n/app_localizations_en.dart`, `lib/l10n/app_localizations_ar.dart` — generated dashboard localization.
- `test/business_dashboard_test.dart`, `test/business_metric_trend_test.dart` — 23 focused model/widget checks.
- `docs/BUSINESS_DASHBOARD_REFINEMENT.md` — this report.

## Verification

- `flutter analyze`: clean in the current workspace and the exact isolated commit snapshot.
- `flutter test`: **177 passed** in the current workspace.
- Exact staged code snapshot: **133 passed**. The difference is the earlier uncommitted authentication/phone regression suites deliberately excluded from this commit.
- Dashboard/trend suites: **23 passed**, covering English/Arabic, light/dark, 320/430 widths, enlarged Arabic text, grid alignment, manager-only subscriptions, missing restaurants, 7/30/90 filters, duplicate request prevention, management routes, real records, errors/retry, pending versus zero, UTC boundaries, current/previous aggregation, increases/decreases, zero baselines, trend contrast and sparkline rendering.
- Live simulator: inspected the actual approved restaurant's Arabic/dark dashboard; confirmed real metric values and graphs, selected 30-day and 90-day filters, scrolled through management, and opened the real empty Feedback tab. Left the app on the seven-day owner overview. No business records, reviews or analytics history were deliberately edited for testing.
- No physical iPhone, cross-network or production decline scenario was tested in this continuation. Red/decrease behavior is verified by widget/model tests; the live restaurant currently shows new activity versus a zero prior baseline.
- Existing Firestore security rules still restrict dailyMetrics to restaurant managers. No backend, schema, rule, storage, Firebase-provider or network configuration changed. No new cloud deployment is required by this UI change.
- Earlier unrelated local source edits were preserved and excluded from the commit. The staged source and generated localization were tested independently of them.

## Practical limits

Analytics reflect events actually recorded by the existing backend. The dashboard cannot reconstruct activity from before tracking existed. Tagged post totals use aggregate reads for both periods; daily sparklines are only available for the three existing daily metric fields. Top Posts is explicitly a ranking within the bounded recent mention set, not a complete all-time ranking. Firebase and the existing configured media service must remain reachable for their respective data/media.
