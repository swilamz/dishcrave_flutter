# Onboarding and device-access restructuring

Workspace: `/Users/swilam/Documents/Codex/dishcrave_flutter`.

## Journey

Previous: splash → permission-preferences screen → introduction → authentication → basics → role → role-specific pages (including a duplicate identity page for reviewers) → welcome → completion save.

Now: splash → existing four photo introductions → existing authentication → personal basics → role → remaining role-specific pages → device access → “You're All Set!” → confirmed save → Home for reviewers or Dashboard for business owners.

The removed page is the one titled “Let's give your taste some personality”. Personal basics already collects its photo/name/username/bio fields. Existing biographies, cuisines, dietary and review preferences remain stored and editable; no profile documents or preference fields are deleted. The later review-style page remains.

Existing completed authenticated accounts bypass signup. Incomplete accounts resume a versioned stable step ID. Legacy numeric reviewer/business steps are migrated; the deleted identity step advances to taste, and an old incomplete welcome resumes device access. Successful authentication alone never marks a profile complete. Business identity, ownership and verification remain separate; no restaurant is automatically approved.

## Permissions and policy decision

The three existing capabilities are notifications, photos/videos, and camera. Location was not substituted.

- Notifications: native UNUserNotificationCenter on iOS; runtime POST_NOTIFICATIONS on Android 13+, notification-manager status on older Android. Full and quiet/provisional authorization are distinguished. Authorization does not prove APNs/FCM delivery is configured.
- Photos/videos: the existing ImagePicker-backed system picker is retained. “Try the photo picker” opens the real picker and grants access only to chosen items. It does not upload or persist the exercise selection. The UI says system picker ready, not library access granted. Previously authorized full/limited library access is reported distinctly.
- Camera: native AVFoundation authorization on iOS and CAMERA on Android. Missing camera hardware is unavailable; denial/restriction is not presented as a grant.

Apple guidelines 4.5.4, 5.1.1(iv), and 5.1.2 prohibit requiring optional system permissions to access an app. Camera is also optional because existing photos can be uploaded. The request explicitly allows a documented policy-compliant alternative, implemented as follows:

1. The primary Continue action is gray and disabled until notifications and camera are OS-authorized and photo access is either authorized/limited or available through the private picker.
2. A separate, plainly labeled “Continue with limited features” records an explicit review choice without changing any permission status. Both actions pass through the same device-access step and completion save.
3. The photo row uses a real picker action rather than a misleading library-permission switch. Notification/camera toggles reflect OS state. Changing an existing grant opens Settings; switches never pretend to revoke OS access.
4. A pure three-authorization gate is tested for 0/3, 1/3, 2/3 and 3/3. Picker capability is explicitly distinct from a library authorization.

There is no fake production grant, coercive permission wall, broad media-read permission, local grant boolean, or development bypass flag.

Sources:

- https://developer.apple.com/app-store/review/guidelines/
- https://developer.android.com/training/data-storage/shared/photo-picker

## Lifecycle and persistence

A single permission controller queries native status on entry, after requests and after app resume/Settings return. Concurrent requests are guarded; authorization is never inferred from a preference or tap count. Unknown/error states cannot enable primary Continue. Missing channel support is unavailable. Restricted controls explain their status; permanent denials expose Settings. Native permission results stay device-owned and are not persisted as cloud grants.

Introduction completion uses the existing independent `social.onboarding` key. The current slide is separately persisted as `social.introductionPage`. Profile drafts add `flowVersion`, `stage`, and `permissionsReviewed`; the latter records review/optional-access choice, not an OS grant. Completion is still confirmed through the existing ProfileDirectory/Firestore flow. No new database or authentication implementation was introduced. Final profile saving remains guarded and failed saves retain the draft.

English/Arabic ARB resources cover device access, completion, signup labels and handle-validation messages. The existing teal/cream/charcoal tokens, responsive scrolling, system text scaling, directional layout and native auth routes are retained. The device-access header reuses the real logo and localized Back action.

## Files in this task

- `lib/main.dart`
- `lib/entry.dart`
- `lib/social_store.dart`
- `lib/profile_draft.dart`
- `lib/profile_setup.dart`
- `lib/permissions.dart`
- `lib/permissions_intro.dart`
- English/Arabic ARBs and their three generated localization files under `lib/l10n/`
- `ios/Runner/AppDelegate.swift`
- `android/app/src/main/kotlin/com/dishcrave/dishcrave_flutter/MainActivity.kt`
- `test/dishcrave_flow_test.dart`
- `test/profile_setup_test.dart`
- `test/onboarding_completion_test.dart`
- `test/permissions_intro_test.dart`
- `test/onboarding_restructure_test.dart`
- `lib/remote_media_image.dart` (existing one-line brace-style repair required by analysis).
- `test/media_recovery_test.dart` (existing fixture read repair required to let the full test suite finish).
- This report.

Existing iOS camera/photo usage strings and Android manifest declarations were sufficient. No native permission, Firebase project key, signing secret, server credential, storage policy, or Tailscale configuration was added.

## Validation

- Current local workspace: `flutter analyze` clean; all 135 Flutter tests passed.
- Tests include old-draft migration for both roles, identity removal, introduction restore, role destinations, final-save failure and pending-save guards, actual-status mapping, strict authorization gate, denial/Settings return, unsupported/restricted behavior, limited/provisional states, optional choice without fake grants, and 320px enlarged-text layouts in English/Arabic and both themes.
- Physical iPhone: `flutter devices` detected no physical device in this session. Physical permission dialogs, camera access, and Settings recovery are not claimed as tested.
- iOS simulator: native build succeeded; an existing completed account restored directly to Home. The shared permission settings displayed OS-authorized notifications/camera and system-picker readiness. The picker action entered its loading state; final picker presentation could not be inspected because automatic tool approval review hit its usage limit. No new native grant or full first-time signed-in journey is claimed.
- Exact onboarding-only commit snapshot: `flutter analyze` clean; all 91 included Flutter tests passed. Its dependency lockfile matches the local workspace. Generated localization contains only this task's new keys.
- Staged diff whitespace checks and added-content credential scan were clean; no private configuration or uploaded media is staged.
- Android bridge source was reviewed and tested through the Dart abstraction; Android native compilation/device testing was unavailable in this environment.

## Git scope

The current branch is `feature/local-media-server`; origin is the user's existing `swilamz/dishcrave_flutter` repository. The task authorizes a normal commit/push after validation. No pull/fetch/reset/rebase/force push or merge into main is part of this work.

Earlier unstaged auth, icon, feed and comment edits are preserved locally and excluded from this commit. The isolated baseline exposed a pre-existing analyzer lint and a media test fixture that hung under FakeAsync; their two tiny validation repairs are included so the exact published snapshot can pass the required checks. No media runtime behavior is changed by those repairs. Localization is staged from the existing HEAD plus this task's new ARB keys, with fresh generated output, so earlier auth-only translations are also left unstaged. A separate export of the staged snapshot is checked before committing, rather than assuming the current working tree and the published patch are identical.

## Delivery

Branch: `feature/local-media-server`.

Commit message: `feat(onboarding): restructure signup flow and integrate permission controls`.

The verified commit SHA and direct GitHub link are supplied in the final delivery message after the normal push. Earlier unrelated working-tree changes remain local and uncommitted.
