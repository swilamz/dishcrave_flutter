# DishCrave Domain Architecture & Future Mobile App Integration

## 1. Domain & Subdomain Architecture (`dishcrave.online`)

| Hostname | Purpose | Status | Notes |
| --- | --- | --- | --- |
| `https://dishcrave.online` | Canonical official website & waitlist | Pending backend deployment, DNS ownership and TLS | The dedicated `dishcrave-online` Hosting site and apex binding were created on 27 November 2026. Deployment requires active project billing. Firebase is waiting on the TXT records shown in the Hosting console before issuing the apex certificate. |
| `https://www.dishcrave.online` | Canonical redirect | Active on the default Hosting site | Valid HTTPS with a 301 redirect to `https://dishcrave.online` |
| `https://dishcrave-app.web.app` | Existing verification & closure portal | Active | Preserved independently in `verification_portal/` |
| `verify.dishcrave.online` | Future dedicated verification portal | Optional future | Only provision when migrating `verification_portal/` |
| `business.dishcrave.online` | Future restaurant management portal | Optional future | Only provision when web business dashboard launches |
| `api.dishcrave.online` | Future public mobile API | Optional future | Point to Cloud Run once local media server is migrated |

## 2. DNS & Email Authentication Checklist

- **Registrar actions required by owner**:
  - Add the `hosting-site=dishcrave-online` TXT record at the apex and the current `_acme-challenge` TXT value shown on the dedicated Hosting site's custom-domain page.
  - Preserve the existing apex A record and the active `www` redirect on the verification Hosting site.
  - Add Resend DNS records (SPF, DKIM, and DMARC) for `dishcrave.online` (or `mail.dishcrave.online`).
  - Do **not** delete existing MX or unrelated TXT records if another mail provider is active on the domain.

## 3. Future Mobile App Deep Linking (Universal Links & App Links)

Do not publish `apple-app-site-association` or `assetlinks.json` until the production signing keys and iOS Team ID are finalized.

### Prerequisites
- **Android (`com.dishcrave.dishcrave_flutter`)**:
  - Release keystore SHA-256 certificate fingerprint (currently `android/app/build.gradle.kts` uses debug signing).
  - Publish `website/.well-known/assetlinks.json` with `Content-Type: application/json` in `firebase.json`.
- **iOS**:
  - Finalized `CFBundleIdentifier` and Apple Developer **Team ID**.
  - Enable `Associated Domains` capability (`applinks:dishcrave.online`).
  - Publish `website/.well-known/apple-app-site-association` covering `/r/*` (restaurants), `/p/*` (posts/dishes), `/invite/*`, and `/confirm/*`.

## 4. Waitlist-to-App Account Conversion Design

- Waitlist entries **never** automatically create Firebase Authentication accounts.
- When a user signs up in the DishCrave mobile app and verifies their email address via Firebase Auth (`emailVerified === true`), a trusted backend conversion hook can match `sha256("consumer:" + normalizedEmail)` in `waitlistDeduplication`, link the `uid`, and transition `waitlistEntries.status` from `registered` / `invited` to `converted`.
- Similarly, a business waitlist entry never grants restaurant ownership; the business user must complete DishCrave's existing `businessApplications` ownership verification flow (`lib/business_claim.dart` + `backend/src/media/social.js`).
