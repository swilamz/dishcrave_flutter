# Business ownership and public identity

Dishcrave uses a Firebase Auth UID for sign-in, account recovery, app preferences, and action authorization. In business mode, a restaurant ID is the public identity. Its live restaurant document supplies the name, logo, description, locations, hours, and public contact details.

## Data ownership

| Record | Responsibility |
| --- | --- |
| `users/{uid}` | Private account and onboarding state. The account kind records the signup choice. Restaurant permissions come from the verified restaurant membership. |
| `businessApplications/{uid}` | Private application and decision history. New listings become public when an authorized administrator approves them. Claim approvals use the existing restaurant ID. |
| `restaurants/{restaurantId}` | Canonical public identity and trusted ownership references. `managerUids` supports several authorized UIDs. A login can manage several existing restaurants through context selection. |
| Posts, comments, and reviews | Store `authorRestaurantId` for branded authorship. `businessRestaurantId` on a post identifies the place it tags. The originating UID stays available for authorization, audit, and existing per-account interactions. |
| Activity | Branded actors and normal restaurant targets use stable references. Private verification notices retain historical submission details. |

Business registration uses one sign-in and the existing restaurant application or claim. The Profile tab and the owner's own legacy account link both open the restaurant profile, with owner controls when permitted. The profile menu and dashboard use the same restaurant editor. Owner email and phone stay private. The separate, optional public business contact fields are written only when an approved manager enters them in the restaurant editor.

Imported restaurants are discoverable without an owner. Signed-in customers can tag and review them while a claim is pending. Business accounts can optionally apply to manage an existing listing. After independent approval, the owner manages the same record and its existing reviews, followers, and menu.

Account-level follows, saves, likes, and notification preferences retain their existing keys. A business-attributed follow records the business that the account represented at the time. Removing an account follow removes the existing edge without sending a new branded event. Menu-item reviews retain the one-review-per-account constraint.

## Authorization and lifecycle

The media service and Firestore use current membership and approved, active status to authorize branded actions and management. Pending, rejected, suspended, deleted, and revoked associations cannot manage the restaurant. Private business analytics follow the same gate. An app session with stale or cached membership never creates server authority. The signed-in selection watches the live restaurant relationship.

Ownership changes must be performed by a trusted operator or service. Update the existing document's ownership and manager references atomically so the restaurant ID, followers, reviews, media, and branded posts remain associated with the same business. One current approval or claim per applicant is the supported onboarding flow. Additional authorized managers and assignments can use the same login and restaurant context picker.

Legacy owner-profile links resolve to a sole approved managed restaurant. Ambiguous or unavailable business accounts have no personal public profile. Legacy owner avatar references are private, while canonical restaurant logo IDs remain readable through authenticated media requests. An edited logo is a new media ID, so current profile and author views update without overwriting the previous file.

## Historical attribution and rollout

Existing identity and content records are preserved. Historical documents without a trusted business reference cannot reliably be reassigned from present-day membership. The app protects legacy business-only personal labels. A reviewed migration can attach a business ID to historical content when there is evidence of the actor's business context at the time.

Prepare a JSON file with `entries`. Each entry has `path`, `actorUid`, `restaurantId`, and a short `evidence` statement. Run the script from the backend directory. The first command validates the plan without writes. Applying requires a successful private backup and uses document update-time preconditions.

```bash
node scripts/migrate-business-actors.mjs /path/to/reviewed-manifest.json
node scripts/migrate-business-actors.mjs /path/to/reviewed-manifest.json --apply
```

Release the app, media service, and the matching Firestore rules and indexes together. Wait for the `authorRestaurantId` and `createdAt` index to become ready before releasing the app. It powers posts published by a restaurant and the branded portion of the Following feed. Older business clients need the updated app to write branded comments. Review the legacy migration manifest separately before applying it to live data.

## Validation

| Check | Result |
| --- | --- |
| Flutter analysis and tests | No issues. 253 tests passed. |
| Firestore emulator | 60 tests passed for social and ownership flows, security rules, verification emails, and item reviews. The claim test covers an authenticated review written while approval is pending. |
| Node service tests | 25 tests passed for media, menu scanning, post permissions, directory import, and team access. The SQL integration test also passed. |
| Firebase Functions | Bundle built successfully. |
| iPhone 18 Pro simulator | The debug build succeeded. All ten covers appeared in Explore, including the listings behind Show more restaurants. Illustrative credits are available from Photo credits on the listing. The unclaimed Balbaa listing opened its cover, Community section, and review editor. Review writes were exercised with the emulator. |
