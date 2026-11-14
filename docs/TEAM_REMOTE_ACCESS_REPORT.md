# Private team access implementation report

Date: 14 November 2026. All work used the existing local VS Code project. No GitHub fetch, pull, reset, branch switch or push was performed.

## Implemented and verified

The existing official Tailscale macOS app is installed (1.104.7) and connected to `swilamz.github`. The user enabled the tailnet HTTPS/Serve prerequisite. Private background Serve is active:

**https://boddas-mac.tail3ba59b.ts.net → http://127.0.0.1:8080**

MagicDNS resolves the MacBook's actual Tailscale IP `100.119.108.21`. A real HTTPS request verified the hostname and Let's Encrypt certificate and returned Dishcrave health. Serve status says tailnet-only. Its JSON has no enabled `AllowFunnel` entry. No Funnel, public port forwarding, router/firewall changes, exit node, subnet route or raw filesystem server was configured.

The original Node service and Firebase architecture are retained. The existing launch agent manages the server. Its storage remains outside the source workspace. Firebase Auth still verifies bearer tokens, including revocation checks, and Firestore remains authoritative for feed and social records.

## Important live policy decision

The actual tailnet policy was inspected in the administrator console. It currently contains an allow-all grant: all users/devices → all users/devices → all ports/protocols. A proposed edit would have restricted the broad source to current tailnet members and added external shared users → MacBook TCP 443 only.

**The user explicitly selected “Leave the policy unchanged.” The unsaved edit was cancelled and the original allow-all rule was reverified. No policy update or teammate invitation was saved.**

Consequently, least-privilege HTTPS-only network sharing is not complete. The private endpoint works for authorized tailnet members, but a future machine-share recipient may receive broader port access under the unchanged wildcard policy. The code's Firebase authorization remains enforced; that does not restrict access to unrelated MacBook ports. Do not describe the unchanged policy as HTTPS-only access.

`scripts/team-access.hujson` is an unapplied, reviewable policy fragment. The guide explains additive rules, narrow external sharing and revocation. A specifically authorized recipient and a reviewed access policy are still required before teammate invitations.

## Flutter/media changes

- Preserved `MEDIA_SERVER_BASE_URL` and stable Firestore media IDs. No hostname/IP/token is saved into post metadata.
- Added local and Tailscale debug/profile VS Code launch choices using prompts; removed the old fixed LAN IP/device dependency from the local launch entry.
- The team-startup helper generates ignored `.team/media-url.json` only after real private HTTPS health and missing-token checks pass.
- Media URLs reject embedded credentials, query strings, fragments and nested base paths.
- Images use bearer headers, refuse redirects, retry one 401 with a refreshed Firebase token and retain account-scoped caches.
- Connection errors now explain Tailscale versus local-Wi-Fi access in English/Arabic.
- Video uses the same authenticated media URL resolver, keeps tokens out of URLs, allows 45 seconds for initialization without capping playback duration, exposes retry, and recreates/disposes controllers safely. Runtime stream errors show recovery UI.
- Profile-only iOS configuration preserves `.local`/local-network development support without changing release TLS requirements. Android already has Internet permission; no blanket cleartext or TLS bypass was added for the team HTTPS environment.
- Server trusts proxy-forwarded IPs only from loopback when `MEDIA_TRUST_LOOPBACK_PROXY=true`; this is enabled in private local configuration for Serve. UID authentication/rate limits remain in place.

## Startup/shutdown

```sh
cd /Users/swilam/Documents/Codex/dishcrave_flutter
./scripts/start-team-server.sh
node scripts/team-server.mjs status

# Stop only Node, retaining disk files and Serve.
./scripts/stop-team-server.sh

# Disable only the matching Serve HTTPS route, retaining Node.
node scripts/team-server.mjs serve-off
```

The helper verifies the existing agent belongs to this project. It does not start duplicate processes, kill arbitrary listeners or overwrite unrelated Serve routes. Conflicting services/active Funnel cause a failure. The existing `npm --prefix backend run media:start` remains available for foreground operation when the managed instance is stopped.

The backend retains `HOST=0.0.0.0` for local iPhone HTTP builds. Proxy-only binding is already configurable as `HOST=127.0.0.1`; enabling it would break direct LAN builds until those devices use Tailscale. No automatic binding or sleep-setting change was made.

A real stop/start check verified HTTPS becomes unavailable when Node stops, restores normal health after the same agent restarts, and retains all 11 existing persistent media files.

## Automated results

- `flutter analyze`: clean.
- `flutter test`: 75 passed.
- Targeted media-client tests after the final request-timeout adjustment: 10 passed.
- `npm --prefix backend run media:test`: 4 passed, including real FFmpeg video processing, ranges, authorization, persistent avatars and restaurant branding, storage restart and cleanup.
- `npm --prefix backend run team:test`: 3 passed (online/MagicDNS checks, private exact-route/conflict/Funnel checks, backend/storage validation).
- Node/shell syntax checks and `git diff --check`: passed.

## Real HTTPS and cross-account Firebase integration

Ran `backend/scripts/test-team-live.mjs --live` through the actual private HTTPS endpoint with two newly created disposable Firebase QA accounts. No existing user's identity, post or business application was changed.

Verified:

- Missing/invalid Firebase tokens return 401.
- The second account cannot read the first account's unpublished draft.
- Authenticated upload of two images and a generated video succeeds.
- Trusted publication stores the same stable media IDs in Firestore, without the server hostname.
- Another Firebase client's actual Firestore listener receives publication and caption edits.
- The second user retrieves published images, video and all thumbnails through HTTPS.
- Video byte ranges `0–31` and `32–63` return 206, supporting seeking.
- A foreign user cannot delete another user's attachments or post (403).
- Likes, comments, following and avatar references synchronize through real listeners.
- An avatar uploaded by one account is retrievable by the other.
- Owner deletion is observed by the second account's listener.
- The run's temporary accounts, posts, attachments, avatars and social records were removed.

Additional HTTPS checks returned 404 for `/.env`, `/index.sqlite`, `/avatars/` and `/posts/`, with no private filesystem paths or credential content. Protected media returned 401. These are host-side HTTPS checks, not an off-network penetration test.

## Physical device and remote-network scope

`flutter devices` freshly detected Bodda (`00008120-0011754421F0201E`). A profile build using the verified Tailscale URL was installed and launched. Before the phone joined Tailscale, Firestore captions/interactions remained visible while media showed an unavailable/retry state; the app did not crash.

The user connected Tailscale on the phone. It appeared online as `iphone-14-pro`, Tailscale IP `100.105.197.106`. A ping succeeded over the current local Wi-Fi path. This confirms a second device joined the tailnet, not an external teammate or different-network test.

Final on-phone media playback/recovery results are updated below after the last build. A cross-network device and an externally shared teammate account are not yet verified. No remote cross-network or unauthorized-device test is claimed.

The code inspection confirms that signed-in real posts/interactions/follows use Firestore streams. SharedPreferences still stores local UI preferences, demo content, drafts and cached preview state. Tailscale does not make those local-only items synchronize. Feed queries currently retain their existing bounded recent windows (50 posts, 500 interaction events); no unrelated feed/database redesign was introduced.

## Exact files changed for this task

- `.gitignore`
- `.vscode/launch.json`
- `backend/.env` — private ignored proxy flag only; no credentials displayed or shared.
- `backend/.env.media.example`
- `backend/package.json`
- `backend/src/media/config.js`
- `backend/src/media/app.js`
- `backend/test/team_server.test.js`
- `backend/scripts/test-team-live.mjs`
- `scripts/team-server.mjs`
- `scripts/start-team-server.sh`
- `scripts/stop-team-server.sh`
- `scripts/team-access.hujson` — not applied to the tailnet.
- `lib/local_media_client.dart`
- `lib/widgets.dart`
- `lib/l10n/app_en.arb`, `lib/l10n/app_ar.arb` and generated localization Dart files.
- `test/local_media_client_test.dart`
- `ios/Runner/Info-Profile.plist`
- `ios/Runner.xcodeproj/project.pbxproj` — Profile configuration selects that development-only plist.
- `docs/TEAM_REMOTE_ACCESS.md`
- `docs/TEAM_REMOTE_ACCESS_REPORT.md`
- `.team/media-url.json` — ignored generated local define file, not a credential.

Unrelated uncommitted local work was preserved.

## Remaining work requiring another identity or network

- HTTPS-only access-policy restriction was declined; live wildcard policy remains unchanged.
- No teammate has been authorized/invited; invitation/revocation behavior requires an actual approved external account.
- Cross-network iPhone/teammate access needs a separate internet connection. Same-LAN Tailscale traffic alone is insufficient evidence.
- Phone Wi-Fi loss, actual long-video interruptions, upload progress/publishing and avatar replacement through the native UI require explicit observed device checks; host integration coverage does not prove every native interaction.
- The Mac must remain awake, online, signed into Tailscale, and running Node. This remains development infrastructure, not production hosting.
