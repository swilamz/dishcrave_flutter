# Dishcrave private team development

The current environment uses Firebase project `dishcrave-app` for accounts, posts,
comments, likes, follows and profile metadata. The existing MacBook Node service
keeps media on disk in `~/DishcraveMedia`; its existing SQLite media index remains
unchanged. Tailscale carries private network traffic. It does not synchronize data
or replace Firebase authorization.

## Verified machine and endpoint

Observed on 14 November 2026:

- Official macOS Tailscale app: version **1.104.7**.
- Hostname: **boddas-mac.tail3ba59b.ts.net**.
- Tailscale address: **100.119.108.21**.
- MagicDNS enabled; MacBook online.
- Private endpoint: **https://boddas-mac.tail3ba59b.ts.net**.
- Serve: HTTPS **443 → http://127.0.0.1:8080**.
- HTTPS certificate validates normally; no insecure certificate bypass.
- Funnel is disabled. No public router forwarding or firewall changes were made.

This is a private tailnet endpoint, not public hosting. Knowing the hostname does
not grant network access. The certificate hostname is visible in certificate
transparency logs. No private media, tokens or local filesystem paths are part of
the certificate or URLs.

## MacBook startup

Run from the existing local project:

```sh
cd /Users/swilam/Documents/Codex/dishcrave_flutter
./scripts/start-team-server.sh
```

The command locates the installed official Tailscale CLI (including the app's
bundled CLI), checks the connection and MagicDNS, validates backend configuration,
uses the existing Dishcrave launch agent if the service needs starting, verifies
the exact private Serve route, and checks both local and HTTPS health. It also
confirms protected media rejects a missing Firebase token. It writes only the
verified endpoint to ignored `.team/media-url.json` for Flutter.

It refuses an occupied unrelated port, a mismatched launch agent, conflicting
Serve routes or active Funnel. It does not kill arbitrary processes, reset other
Serve services, invite accounts or modify tailnet policies.

```sh
node scripts/team-server.mjs status
curl http://127.0.0.1:8080/health
curl https://boddas-mac.tail3ba59b.ts.net/health
```

Both health endpoints should return:

```json
{"ok":true,"service":"dishcrave-local-media"}
```

The existing server command remains available for foreground use:

```sh
npm --prefix backend run media:start
```

Do not run it concurrently with the managed launch agent. The startup helper is
preferred because it checks for an existing healthy instance first. Storage has
an additional process lock against concurrent writers.

The current launch agent is `~/Library/LaunchAgents/com.dishcrave.media.plist`.
Its source template remains `backend/scripts/com.dishcrave.media.plist.example`.
On this Mac it already points to this project and the external media/log folder.
On a replacement Mac, customize that template's absolute paths and install it
yourself before using the helper. The helper deliberately does not install or
replace system launch agents.

The Mac must be awake, online and signed into Tailscale. These commands do not
change power/sleep settings. Closing a terminal does not stop the existing
launch-agent service or background Serve configuration.

## Installation, login and HTTPS permission

Tailscale is already installed here. For another Mac use the
[official macOS installer](https://tailscale.com/download/mac). Complete the
system-extension/VPN approvals and sign-in yourself.

The bundled CLI works without creating a global executable or symlink:

```sh
TS=/Applications/Tailscale.app/Contents/MacOS/Tailscale
"$TS" version
"$TS" status
"$TS" serve status
"$TS" funnel status
```

If HTTPS is disabled, the startup command stops with a configuration message.
Enable HTTPS/Serve in the tailnet's administrator console. The CLI's initial
`serve` attempt also provides a machine-specific activation link. Do not enable
Funnel or accept an unrelated permission prompt.

The route used by the helper is:

```sh
"$TS" serve --bg --https=443 http://127.0.0.1:8080
```

Always obtain the actual URL from `serve status` after a machine rename or tailnet
change. A status entry alone does not prove the backend is healthy; the helper
performs an HTTPS request too.

## Restrict teammates before sharing

**Current decision:** the live allow-all policy was inspected, and the user chose
not to change it. The proposed restriction below is not applied. HTTPS-only
teammate access is therefore not yet enforced; no teammate was invited.


Use machine sharing to grant each teammate access to **this MacBook only**.
Teammates keep their own Tailscale and Firebase identities. Do not share a personal
password, Firebase Admin JSON, reusable auth key or Mac login.

Review/merge `scripts/team-access.hujson` in the existing tailnet policy. It scopes
external shared users to the observed MacBook address and **TCP 443 only**:

```json
{
  "hosts": {"dishcrave-media": "100.119.108.21"},
  "grants": [
    {"src": ["autogroup:shared"], "dst": ["dishcrave-media"], "ip": ["tcp:443"]}
  ]
}
```

**This is a policy fragment, not a replacement policy.** Preserve legitimate
existing owner/administrator access. Tailscale rules are additive: adding this
fragment does not restrict a broader existing `* → *` grant/ACL that also includes
shared users. Narrow/remove overlapping shared-user wildcard permissions first.
Use the console's policy preview/tests to confirm:

- Shared teammate → this MacBook TCP 443: allowed.
- Shared teammate → this MacBook TCP 22, 80, 8080 and other ports: denied.
- Shared teammate → other tailnet devices: denied.

For restricted tailnet membership instead of machine sharing, create a named
developer group with explicit members and grant that group this destination/port
only. Avoid assigning teammates a tailnet administrator role. Review all existing
grants; group membership alone does not negate an existing allow-all policy.

No teammate invitation is sent by any project script. Administrative policy access
and actual recipient authorization are required before sharing.

### Invite and revoke

1. Open [Tailscale Machines](https://login.tailscale.com/admin/machines) as the
   tailnet owner/admin.
2. Find the actual `boddas-mac` machine and choose **Share**.
3. Invite the specifically authorized teammate by email, or generate a
   single-recipient invitation link and send it privately yourself.
4. The teammate signs into their own Tailscale account, accepts the machine share,
   installs/connects Tailscale on their development computer **and phone**, then
   checks the HTTPS health URL.
5. To revoke, open the machine's sharing settings and remove that recipient.
   Revoke unused invitations separately. Remove membership/grants too if using a
   member group rather than machine sharing. Verify the former recipient can no
   longer reach TCP 443. Removing a network share does not delete Activity history
   or their Firebase account.

Do not advertise subnet routes, configure an exit node, enable SSH, or expose raw
folders. Machine sharing plus a reviewed HTTPS-only policy is sufficient.

## Flutter: local or private-team media

Everyone uses the same Firebase development project, with their own Dishcrave
account. Firebase client configuration is not an Admin credential. Teammates do
not need the backend `.env`, service-account JSON or media directory.

On a teammate's existing working Flutter checkout, after connecting Tailscale:

```sh
flutter pub get
flutter run \
  --dart-define=MEDIA_SERVER_BASE_URL="https://boddas-mac.tail3ba59b.ts.net"
```

Use the endpoint above only while it is still confirmed by `tailscale serve
status`. If renamed, obtain the replacement from the host; do not guess it.

On this Mac, the startup helper provides the equivalent ignored define file:

```sh
flutter run --dart-define-from-file=.team/media-url.json
```

The VS Code launch picker now has local-media debug and Tailscale debug/profile
entries. They prompt for the address instead of embedding an old home IP or fixed
phone ID. Select the currently connected device in VS Code.

Existing local Wi-Fi remains supported:

```sh
flutter run --dart-define=MEDIA_SERVER_BASE_URL=http://boddas-mac.local:8080
```

If mDNS is unavailable, use the MacBook's current LAN address from
`ipconfig getifaddr en0`; both devices must be on that LAN. Debug/local development
uses the existing iOS local-network permissions. HTTPS team access uses a trusted
certificate and needs no broad ATS exception. Android already has Internet
permission; no cleartext exception is added for the HTTPS team environment.

Firestore stores stable media IDs, never a Tailscale hostname or LAN URL. Images,
thumbnails, videos, avatars and restaurant branding resolve through the client's
current base URL. Both environments therefore use the same published documents.
Release builds continue to reject an HTTP base URL.

## Backend binding and authorization

`HOST=0.0.0.0` is retained for existing LAN iPhone builds. Serve always forwards to
loopback. Restrict tailnet teammates to 443, because binding all interfaces also
allows access to port 8080 if tailnet policy mistakenly permits it.

To use a proxy-only server later, set private `backend/.env` to `HOST=127.0.0.1`
and restart the managed service. Direct LAN HTTP builds will then stop working;
first move those phones onto Tailscale/HTTPS. No router or firewall changes are
needed for either mode.

`MEDIA_TRUST_LOOPBACK_PROXY=true` trusts forwarded client IPs **only from a
loopback reverse proxy** for IP rate limiting. Direct LAN requests do not gain
permission to spoof those headers. Firebase UID rate limiting and authorization
remain enforced. Tailscale identity headers do not grant Dishcrave privileges.

Every protected request still verifies a Firebase ID token with revocation
checking. Uploads validate size/type, generated IDs and ownership. Private drafts
are owner-only; published media and current public avatars are visible to other
authenticated Dishcrave users. Tokens travel in Authorization headers, not URLs.

Images refresh a rejected token once and retry safely. Image caches are scoped by
account and media ID. Video playback uses authenticated headers, a bounded
45-second startup window, normal HTTP ranges for seeking, and a retry action that
recreates the controller with current credentials. Controllers are disposed on
replacement/removal and pause when the app is backgrounded. Playback duration is
not capped by the initialization timeout.

## Stop/restart safely

```sh
# Stop the managed Node server only; keep files and Serve configuration.
./scripts/stop-team-server.sh

# Restart/check Node and private Serve.
./scripts/start-team-server.sh

# Disable only this matching HTTPS Serve route; keep local Node running.
node scripts/team-server.mjs serve-off
```

Stopping the managed service bootouts the exact verified Dishcrave launch agent
so KeepAlive does not immediately restart it. Starting loads that same agent
again. No unrelated process is killed. Do not use `tailscale serve reset` on a Mac
with other services; the helper refuses conflicts rather than wiping them.

The existing server logs are:

- `~/DishcraveMedia/logs/server.log`
- `~/DishcraveMedia/logs/server-error.log`

Do not send logs containing credentials, tokens or private application evidence
to teammates. The project's request-error logger omits authorization headers.

## Troubleshooting

| Symptom | Check |
| --- | --- |
| `tailscale` command not found | Use the bundled app CLI or run the project helper; no global installation is required here. |
| CLI cannot load preferences | Run from a normal permitted terminal; macOS app settings are outside restricted execution sandboxes. |
| Private name does not resolve | Connect Tailscale, check MagicDNS/exact hostname, and verify iOS Settings → VPN actually selects Tailscale rather than a competing provider. The app’s apparent connection state alone is insufficient. |
| HTTPS timeout | Check tailnet grants, Mac awake/online status, Serve configuration and local health; do not disable certificate validation. |
| HTTPS 502 | Serve is up but Node is down; run the startup helper and inspect server logs. |
| `/health` succeeds but media returns 401 | The caller needs their own valid Firebase session; health alone is intentionally not an authentication test. |
| Own draft works, another user gets 404 | Expected for unpublished private media; publish first. |
| Missing media returns 404 | Check that its stable ID exists on this Mac; Firestore metadata does not copy files to other Macs. |
| 403 on delete | Only the uploader/author can delete their attachments/posts; sharing does not override ownership. |
| Upload interrupted | Reconnect, retain the draft and retry. Publication retries use the same post ID; no false success is shown. |
| Video unavailable | Retry after reconnecting; the new controller obtains fresh auth headers. Check thumbnail/range responses. |
| Local HTTP works, private phone fails | The phone also needs Tailscale installed/connected, not just the development Mac. |
| Mac restarted | Background Serve persists; the existing launch agent starts Node at login. Check both health paths. |

When the Mac or Tailscale is offline, reachable Firestore metadata can still load.
Media displays the existing unavailable/retry state; uploaded files remain on
disk across service restarts. Existing drafts remain stored locally until a
confirmed successful publish. This is a development server with no production
uptime guarantee.

## Validation commands

```sh
flutter analyze
flutter test
npm --prefix backend run media:test
npm --prefix backend run team:test
```

Optional disposable live integration check (uses actual development Firebase and
private media service; creates/removes only its own QA resources):

```sh
cd backend
MEDIA_SERVER_BASE_URL=https://boddas-mac.tail3ba59b.ts.net \
  node scripts/test-team-live.mjs --live
```

Never provide the Admin environment used by that host-only QA script to teammates.
Ordinary teammates run Flutter with their own Firebase sign-in.

## Verification scope

See `docs/TEAM_REMOTE_ACCESS_REPORT.md` for actual test results, modified files,
policy/invitation status and any remaining physical-device/cross-network checks.
An on-Mac HTTPS test is not proof of remote cross-network access. A real authorized
second device on a different internet connection must complete that final check.

Official references:
[Serve](https://tailscale.com/docs/reference/tailscale-cli/serve),
[machine sharing and access controls](https://tailscale.com/docs/features/sharing),
[macOS installation](https://tailscale.com/download/mac).
