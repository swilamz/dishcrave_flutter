# Dishcrave MacBook media development

The existing Flutter app now uses Firebase Auth, Firestore profiles/posts/interactions, and a separate local Express media entry point. No PostgreSQL is required for this path. The older profile API remains in the repository for compatibility and is not started by `media:start`. No Firebase Storage uploads are used.

## Start on this Mac

Terminal 1:

```sh
cd /Users/swilam/Documents/Codex/dishcrave_flutter/backend
npm ci
# Already installed on this Mac; required for video validation and previews:
brew install ffmpeg
mkdir -p "$HOME/DishcraveMedia"
chmod 700 "$HOME/DishcraveMedia"
npm run media:start
```

The existing ignored `backend/.env` contains the Admin credential path. Never copy that JSON into Flutter or commit it. On another Mac, copy `.env.media.example` to `.env`, replace the placeholder storage root, and set `FIREBASE_SERVICE_ACCOUNT_PATH` to an external service-account JSON for **dishcrave-app**, or use an existing Application Default Credentials setup (`gcloud auth application-default login`, `gcloud auth application-default set-quota-project dishcrave-app`). The account needs Firebase Auth token verification/user lookup and Firestore data access. No credential or token is logged. Startup verifies credentials and storage before listening.

Terminal 2:

```sh
cd /Users/swilam/Documents/Codex/dishcrave_flutter
ipconfig getifaddr en0
curl --fail http://127.0.0.1:8080/health
/Users/swilam/Documents/flutter/bin/flutter devices
MEDIA_HOST_IP=$(ipconfig getifaddr en0)
/Users/swilam/Documents/flutter/bin/flutter run --debug \
  -d 00008120-0011754421F0201E \
  --dart-define=MEDIA_SERVER_BASE_URL="http://$MEDIA_HOST_IP:8080"
```

Use the current IP, not a remembered one. Phone `localhost` refers to the phone, not the Mac. In iPhone Safari, open `http://<current-Mac-IP>:8080/health`; expect `ok:true`. Both devices must share Wi-Fi without client isolation. Allow Node incoming connections in macOS Firewall if prompted; do not disable the firewall. Grant Dishcrave Local Network access. If permission was denied, enable it in Settings → Privacy & Security → Local Network. A VPN or guest Wi-Fi can block LAN traffic.

Debug iOS builds use `Runner/Info-Debug.plist`, with a local-network usage explanation and `NSAllowsLocalNetworking`. Release/Profile use the ordinary Info.plist without this exception. No global arbitrary-load ATS exception is added. Existing Android debug-only cleartext permission is retained; release Flutter configuration rejects HTTP. See [Apple's local-network ATS documentation](https://developer.apple.com/documentation/bundleresources/information-property-list/nsapptransportsecurity/nsallowslocalnetworking).

Stop with Ctrl-C; restart with `npm run media:start`. Shutdown finishes active requests and closes the persistent index. Server output is the log; optionally run `npm run media:start 2>&1 | tee -a "$HOME/DishcraveMedia/logs/server.log"`. Do not run two processes against the same root. If a hard crash leaves a lock, startup verifies that its PID no longer exists before recovering it. Never delete a lock while that server is running.

## Design and endpoints

`backend/src/media/`: `config.js`, `firebase.js`, `storage.js`, `processing.js`, `app.js`, `server.js`.

- `GET /health`: public availability only; exposes no filesystem or disk details.
- `POST /v1/media/upload?postId=...&slot=0`: Firebase Bearer token, raw streamed bytes with `application/octet-stream` and Content-Length. Slots 0–5. The UID comes solely from verified Firebase tokens, including revocation checking.
- `POST /v1/posts/:postId/publish`: caption, category, location, optional restaurantId, ordered mediaIds. The trusted server validates file ownership/completion and writes Firestore. Direct client post writes are denied by rules, preventing forged references.
- `GET /v1/media/:mediaId` and `/thumbnail`: authenticated access; unpublished media only for its owner, attached posts visible to signed-in community members. Video retrieval supports HTTP ranges. Tokens are headers, never URLs.
- `DELETE /v1/media/:mediaId`: owner-only unattached drafts. Attached files require deleting the whole post.
- `DELETE /v1/posts/:postId`: owner-only, remove Firestore post first, then disk media. Retrying deletion is safe. A failed disk removal leaves inaccessible files until retry rather than a broken visible post.

The index is SQLite with WAL and FULL synchronization, outside source control. It is only a media index, not a replacement application database. Storage is deliberately flat beneath `posts/`, with random UUID filenames; no user-controlled filename, UID or path is used as a disk path:

```text
~/DishcraveMedia/
  index.sqlite              # ownership, post, slot, hash, type, lifecycle
  index.sqlite-wal / -shm    # while running
  .server.lock
  posts/<UUID>.media
  posts/<UUID>.thumb.jpg
  temporary/<UUID>
  logs/
```

Original images are decoded with a 40-megapixel input cap, oriented, resized within 2400×2400, stripped of metadata, and encoded as JPEG. Thumbnails fit within 480×480. PNG transparency is flattened by JPEG. HEIC works only when the installed Sharp decoder supports it; otherwise users receive an actionable conversion error. Input type is determined from bytes, followed by real decoding. See [Sharp security guidance](https://sharp.pixelplumbing.com/security/).

Videos accept MP4/MOV with H.264 or HEVC, up to 60 seconds and 4K. FFprobe validates streams and duration; FFmpeg makes a preview. Video is preserved, not expensively transcoded; metadata embedded in the original video is retained. Missing FFmpeg rejects video safely rather than pretending validation succeeded. Processing is bounded to two uploads, with upload, decoder and subprocess deadlines. GET files stream directly from disk.

Config: `HOST=0.0.0.0`, `PORT=8080`, `MEDIA_STORAGE_ROOT`, `FIREBASE_PROJECT_ID=dishcrave-app`, `FIREBASE_SERVICE_ACCOUNT_PATH` (optional with ADC), `MAX_IMAGE_MB=15`, `MAX_VIDEO_MB=100`, `MAX_ATTACHMENTS_PER_POST=6`, `MAX_CONCURRENT_UPLOADS=2`, `UPLOAD_TIMEOUT_SECONDS=120`, `MIN_FREE_MB=1024`, `DRAFT_RETENTION_HOURS=168`. Numeric configuration is bounded. Rate limits apply before and after authentication. Capacity checks reserve space for concurrent processing.

## Publish lifecycle and recovery

The composer keeps an account-scoped local draft with a stable post ID. Each upload is indexed by verified UID/post/slot and its SHA-256 content hash. Retrying identical bytes returns the same media ID; changed contents cannot silently replace an upload. Editing the media selection starts a new upload reservation; old unattached drafts eventually expire. A stable metadata hash makes publishing idempotent.

Before writing Firestore, the server pins selected files as `publishing`. It then creates `posts/{postId}` transactionally and marks files `published`. If the remote response is lost, retrying confirms the same post. Media reads verify the Firestore attachment, not just an in-memory flag. Uncertain `publishing` entries are retained conservatively; they are not automatically removed, since the remote commit could have succeeded.

Only never-published `ready` drafts and temporary uploads expire after seven days. Incomplete `uploading` entries are recovered after a crash. Ordinary posts never expire. The cleanup timer never deletes published/publishing media. Restart does not wipe user files.

Firestore holds stable IDs and `storageProvider: local`, public author name/handle, caption, category, restaurant link, location, kind and timestamp. No LAN address or Firebase token is persisted. `LocalMediaClient` resolves IDs against the current build setting. Uploads stream with progress and one automatic retry; failures preserve the draft and do not report success. Images use bounded, account-scoped memory caching, timeout and retry placeholders. Video controllers use authenticated URLs and are disposed with the carousel page. Images remain available for a short in-memory cache period; media cannot be newly loaded when the Mac is asleep/offline or the phone leaves its LAN.

The community feed subscribes to the newest 50 posts. Likes/comments are Firestore interactions (newest 500 loaded for this development feed); saves are private account subcollections. These bounds mean this first development version is not a complete historical pagination/count system. Following, restaurant reviews and activity aggregation retain their existing implementation; they have not been rearchitected by this media change. Profiles now use the existing Firestore directory implementation, carrying over the same account's completed local profile when no cloud profile exists. Legacy PostgreSQL-only profiles on other devices are not automatically migrated.

## Checks and real upload verification

```sh
cd /Users/swilam/Documents/Codex/dishcrave_flutter
npm --prefix backend run media:test
/Users/swilam/Documents/flutter/bin/flutter analyze
/Users/swilam/Documents/flutter/bin/flutter test
# Optional explicit LIVE test creates and removes a temporary Firebase identity/post:
node --env-file=backend/.env backend/scripts/smoke-media.mjs --live
# Disk/index report (read-only):
node --env-file=backend/.env backend/scripts/storage-status.mjs
df -h "$HOME/DishcraveMedia"
```

Server tests cover real file upload/decoding, bearer rejection, invalid content, upload bounds, ID/path validation, duplicate handling, private draft access, ownership deletion, published retrieval/ranges, restart persistence, and cleanup that preserves published media. Flutter tests cover upload bytes/auth/progress/retry, publication account switching, offline messages, and the existing app flows.

On Bodda: sign in → Create → select a photo/video → preview → Publish. Verify `posts/<id>.media` and the index on the Mac and `posts/{postId}` in Firestore. Open the Home post, swipe all attachments, play/seek video, restart server, open it again, then stop the server and confirm a retry placeholder. Repeat on a second authenticated phone if available. A successful Mac smoke test is not a substitute for this physical device workflow.

Prototype Security Rules keep profiles/saves owner-only, require sign-in for community data, prevent direct post writes, and validate interaction fields and ownership. Review and verify them before broadly sharing the app. Syntax validation is a compiler check, not an exhaustive security proof. Media/interaction additions do not grant admin privileges or expose profile email/draft records.

## Backup and restore

Use the [verified media backup and restore workflow](PRODUCTION_READINESS.md#implemented-phase--verified-media-recovery) for indexed attachments, thumbnails, and the SQLite index. It checks every selected file and stages a standalone index.

For a separate full local archive, stop the server first, then copy the **whole root**, including index and media. Keep the backup on an encrypted external disk (replace the example volume name with a mounted destination):

```sh
# After Ctrl-C in server terminal:
mkdir -p /Volumes/YOUR_BACKUP_DRIVE/Dishcrave
rsync -a "$HOME/DishcraveMedia/" /Volumes/YOUR_BACKUP_DRIVE/Dishcrave/media-backup/
# Verify a dry-run shows no remaining differences:
rsync -an "$HOME/DishcraveMedia/" /Volumes/YOUR_BACKUP_DRIVE/Dishcrave/media-backup/
```

For restore, leave the current folder intact, restore into a new directory with `rsync -a`, set `MEDIA_STORAGE_ROOT` to that absolute directory, and start the server. Restore index and files together, never just one. Back up Firestore separately with an authorized Google Cloud export process; copying the local root does not back up posts. Never delete published content automatically to free storage.

## Optional login startup and production

`backend/scripts/com.dishcrave.media.plist.example` is an optional LaunchAgent template; edit the absolute Node/backend paths and load it only if you want persistent login startup. It is **not installed automatically**. It cannot keep a sleeping/offline Mac reachable. No sleep settings, port forwarding, public tunnels, or firewall disabling are performed.

For production: use HTTPS hosting, durable replicated media storage, an asynchronous processing queue, full pagination/count aggregation, monitoring/backups, and a reviewed authorization model. Do not expose this LAN HTTP development service publicly. Firebase credentials remain exclusively on the server.

## Verified on Bodda (12 November 2026)

The local debug build launched and restored the signed-in account. Physical testing found a Firestore permission-denied error; deploying the compiled rules with the Firebase CLI fixed it. The community feed then loaded, the uploaded video opened and played on the physical iPhone, and seven media records (six images and one video) across three posts matched their Firestore references after the media server restart. All 45 Flutter tests passed, both media-server integration tests passed, the existing backend API test passed, and the dependency audit reported zero vulnerabilities. A full second-phone workflow and physical offline/reconnect test remain unverified; automated offline error and restart checks passed.
