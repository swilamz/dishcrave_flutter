# Dishcrave media service

The VPS runs one Node service behind Cloudflare Tunnel. Keep the origin bound to loopback. Build clients with `--dart-define=MEDIA_SERVER_BASE_URL=https://media.dishcrave.online`. Keep credentials outside the repository. See [backup and recovery](PRODUCTION_READINESS.md) before changing storage.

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
$MEDIA_STORAGE_ROOT/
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

Config: `HOST=127.0.0.1`, `PORT=8080`, `MEDIA_STORAGE_ROOT`, `FIREBASE_PROJECT_ID=dishcrave-app`, `FIREBASE_SERVICE_ACCOUNT_PATH` (optional with ADC), `MAX_IMAGE_MB=15`, `MAX_VIDEO_MB=100`, `MAX_ATTACHMENTS_PER_POST=6`, `MAX_CONCURRENT_UPLOADS=2`, `UPLOAD_TIMEOUT_SECONDS=120`, `MIN_FREE_MB=1024`, `DRAFT_RETENTION_HOURS=168`. Numeric configuration is bounded. Rate limits apply before and after authentication. Capacity checks reserve space for concurrent processing.

## Publish lifecycle and recovery

The composer keeps an account-scoped local draft with a stable post ID. Each upload is indexed by verified UID/post/slot and its SHA-256 content hash. Retrying identical bytes returns the same media ID; changed contents cannot silently replace an upload. Editing the media selection starts a new upload reservation; old unattached drafts eventually expire. A stable metadata hash makes publishing idempotent.

Before writing Firestore, the server pins selected files as `publishing`. It then creates `posts/{postId}` transactionally and marks files `published`. If the remote response is lost, retrying confirms the same post. Media reads verify the Firestore attachment, not just an in-memory flag. Uncertain `publishing` entries are retained conservatively; they are not automatically removed, since the remote commit could have succeeded.

Only never-published `ready` drafts and temporary uploads expire after seven days. Incomplete `uploading` entries are recovered after a crash. Ordinary posts never expire. The cleanup timer never deletes published/publishing media. Restart does not wipe user files.

## Check upload buffering after an origin configuration change

A successful health check does not exercise file uploads. The origin buffers request bodies before forwarding them to Node. An unwritable temporary directory can break both stories and avatar changes without any matching upload in the Node logs.

From the checkout, run the following with the existing SSH connection settings. This sends the read-only check to the service account without installing files.

```bash
key="$HOME/.ssh/dishcrave-vps-168250"
ssh -p 9152 -i "$key/id_ed25519" -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$key/known_hosts" root@vps-168250.ssh.vps1euro.fr \
  'runuser -u www-data -- sh -s' < scripts/check-upload-buffer.sh
```

If the check fails, verify the service identity with `systemctl show dishcrave-cf-origin -p User` and the configured directory with `namei -l /run/dishcrave-cf-live/body`. Review origin logs for permission errors on POST /v1/media/upload. Keep the directory private (0700). After approval, correct only the affected directory's ownership. Never change the media library recursively. Run configuration tests as the same service user, since a root-run Nginx configuration test can change runtime directory ownership. Recheck after restarts because systemd recreates the runtime directory.
