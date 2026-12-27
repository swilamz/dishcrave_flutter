# Dishcrave integrity review

All functional checks used synthetic data and local emulators. No production audit, migration or rollout was performed. Test paths below are relative to `test/` for Dart and `backend/test/` for JavaScript.

| Item | Reproduced failure and change | Regression coverage |
| --- | --- | --- |
| 1 | A failed read opened setup. Retry and Sign out now replace setup on failure. Only a confirmed absence permits setup. The store and repository both gate writes. | `production_frontend_test.dart` covers failed restore, save attempts, retry, sign-out, cache uncertainty and new profiles. The old expectation allowed the unsafe fallback. |
| 2 | Passport and related account keys survived closure or reappeared after delayed writes. Closure drains pending work and clears only the affected account. | `food_passport_test.dart` checks queued saves, migration state and a second account. |
| 3 | Direct writes allowed unclaimed names. A server transaction claims lowercase handles and releases prior names on rename or closure. Rules require ownership. Business names stay out of the personal namespace. | `profile_handles.test.js`, `business_account_rules.test.js`. Two simultaneous requests produced one winner. The dry run in [PROFILE_HANDLES.md](PROFILE_HANDLES.md) uses synthetic records. |
| 4 | Global review sampling missed mutual dishes. Match queries page by viewer and eligible creator UID. | `taste_scale.test.js` exercises direct comparison and discovery beyond 225 unrelated ratings. |
| 5 | DishPick missed later venues and viewer history. It now pages 30 venues at a time, handles small branches directly, and uses separate viewer reads and customer-only aggregates for large branches. | `dish_pick_scale.test.js`, `dish_pick_test.dart` cover the old limits, a misleading aggregate and multiple pages. Index costs on a live catalog remain unknown. |
| 6 | Substrings misclassified halloumi and “beautiful”. Unicode-aware boundaries preserve dessert words and ful medames. | `dish_pick_test.dart` tests positive and negative English and Arabic terms. |
| 7 | Today's exception wrongly suppressed yesterday's overnight opening. Each interval is evaluated against its starting date. | `restaurant_discovery_filters_test.dart` tests local midnight and exceptions. |
| 8 | A failed metric rejected an already committed save. The save now succeeds and a retry does not duplicate the metric. A failed metric can be lost. | `social.test.js` injects a metrics outage. |
| 9 | JSON syntax errors returned 503. Parse failures now return a safe 400. Payload limits and service errors remain distinct. | `media.test.js` checks 400, 413 and 503. |
| 10 | Direct queries and media retrieval exposed blocked authors. Authenticated reads filter both directions, including comment parents. Individual reads remain rule-protected. Restaurant posts stay visible. Guests receive no review bodies because they have no block identity. | `blocks.test.js`, `feed_queries.test.js`, `media.test.js`, `public_discovery.test.js`. Tests formerly expecting broad reads now assert denial and check equivalent pages through the server. Widget fixtures send newline-delimited pages. A live test covers block, replacement comment edit and unblock. |
| 11 | Comments previously had a five-minute lock. Authors may edit immediately until ten minutes and delete at any time. Post edits already had the correct deadline. | `post_engagement.test.js`, `post_permissions.test.js`, `self_report_widget_test.dart`. Old delayed-unlock assertions now check immediate edits, expiration and confirmed deletion. |
| 12 | A manager could publish a new verified name directly. The current name stays public. Only an independent admin can approve the pending revision. Rejection preserves the old name. Other profile edits take effect immediately. | `social.test.js` covers superseded requests, manager transfer, self-approval, rejection, concurrent approval, projection and private audit access. The prior transfer test now approves the rename first. |

## What remains outside the automated checks

Each numbered regression above failed before its fix and passed in the final suites. These checks are for a future release. Do not use production accounts for destructive tests.

| Item | Limit of the evidence | Manual action before release |
| --- | --- | --- |
| 1 | Restored sessions were tested in widgets. | On a demo phone, interrupt a profile load. Retry after reconnecting and compare the saved name and tastes. |
| 2 | Queued writes were tested with isolated preferences. | Close a disposable account with a draft on a device. Reopen a second account and check its passport. |
| 3 | No real usernames were inspected. | Follow the [audit and cutover checklist](PROFILE_HANDLES.md). Resolve collisions before enforcing claims. |
| 4 | The emulator cannot prove deployed index readiness. | Check the review UID collection-group indexes before enabling the matching backend. |
| 5 | Production aggregate latency and billing were not measured. | Verify index readiness and page latency on a representative staging catalog. |
| 6 | Tests cover the requested words, not every dialect. | No configuration required. |
| 7 | Tests cover selected overnight schedules. | Confirm actual holiday exceptions with the restaurant before publishing hours. |
| 8 | Failed analytics writes are not replayed. | Monitor save metric warnings separately from bookmark failures. |
| 9 | Error mapping was tested at the Node server. | If a proxy parses JSON first, check its 400 response too. |
| 10 | Local HTTP streaming was verified. Hosted proxy buffering and mobile reconnects remain untested. | Test two staging users through the intended proxy before switching rules. |
| 11 | The server deadline and widget timer were tested separately. | No configuration required. Check a phone with a skewed clock if the menu and server disagree. |
| 12 | Authorization, races and data updates were tested in the emulator. | Use separate manager and administrator accounts to check the queue, rejection and approval screens. |

## Local test results

| Checkpoint | Flutter | Backend | Waitlist | Analysis |
| --- | ---: | ---: | ---: | --- |
| Baseline | 532 | 235 | 60 | Existing website capture warning |
| Phase 1 | 540 | 241 | 60 | Same warning |
| Phase 2 | 542 | 245 | 60 | Same warning |
| Phase 3 after fixture and live-list fixes | 542 | 249 | 60 | Same warning |
| Final cleanup | 542 | 249 | 60 | Clean |

The CI cleanup moves preference initialization into a test helper. Analysis then passed without suppression. The opt-in website capture also passed separately.
A separate HTTP smoke check used two Firebase Auth emulator users and a temporary synthetic post. The anonymous request returned 401. A signed-in observer saw the post, lost it on block and regained it on unblock without reopening the stream. Check [README.md](../README.md) for commands, release order and signing. Hosted CI and Android signing still need validation on their target systems. No key was created.

## Operational limits

The community API requires the media service even for shared text lists. Previously downloaded data cannot be recalled. A page fails closed after ten refill batches if blocked content dominates. Test with real deployment indexes, authenticated reverse proxy streaming, older app versions and representative traffic before a coordinated cutover. Exercise both sides of the admin UI in a staging environment. No real account changes are needed for the emulator tests.

## Editor recovery

Both recovery files matched their original Git blobs at `a3dc87e`. Neither had newer uncommitted edits. The auth fragment was an obsolete local preview footer. Guest browsing is now handled in `lib/main.dart`. The file labeled social_store actually held post, comment and photo grid widgets. Their current equivalents are in `lib/post_widgets.dart` and `lib/threaded_comments.dart`. The old widget-only repost toggle and share counter were unique. They reset on disposal and did not persist real social activity. They were not reintroduced. The original text remains recoverable with:

```sh
git show a3dc87e:docs/editor-recovery/auth.dart.unsaved-backup.txt
git show a3dc87e:docs/editor-recovery/social_store.dart.unsaved-backup.txt
```
