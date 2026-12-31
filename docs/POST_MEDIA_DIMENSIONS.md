# Phase 1 deployment and review

These steps are for **after approval**. Keep the VPS as the single writer. The optional backfill reads live Firebase even in preview mode. Only the apply step writes post metadata. No Firestore rules, composite indexes, Functions, Cloudflare configuration or new packages are required.

## 1. Prepare the reviewed files locally

Run from the project root. This packages only the four reviewed server files. The checksum list checks the current VPS against the pre-change server sources. Stop and reconcile any difference instead of overwriting a newer deployment.

```sh
set -eu
release=7889d37
stage=$(mktemp -d)
git archive "$release:backend" src/media/app.js src/media/storage.js src/media/processing.js scripts/backfill-media-dimensions.mjs > "$stage/phase1.tar"
for f in src/media/app.js src/media/storage.js src/media/processing.js; do
  git show "d4c27f6:backend/$f" | shasum -a 256 | awk -v file="$f" '{print $1 "  " file}'
done > "$stage/phase1.sha256"
key="$HOME/.ssh/dishcrave-vps-168250"
target=root@vps-168250.ssh.vps1euro.fr
scp -P 9152 -i "$key/id_ed25519" -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$key/known_hosts" "$stage/phase1.tar" "$stage/phase1.sha256" "$target:/root/"
ssh -p 9152 -i "$key/id_ed25519" -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$key/known_hosts" "$target"
```

## 2. Check the target and make backups

Use a maintenance window. On the VPS, run the following as root in one Bash session. Confirm the paths against the service configuration before continuing. They are based on the last recorded deployment. Do not print or share service credentials.

```bash
set -euo pipefail
cd /opt/dishcrave/backend
sha256sum -c /root/phase1.sha256
test ! -e scripts/backfill-media-dimensions.mjs
pid=$(systemctl show -p MainPID --value dishcrave-media)
node=$(readlink -f "/proc/$pid/exe")
root=/var/lib/dishcrave/live-media-20261231
project=dishcrave-app
cred=/etc/dishcrave/firebase-admin.json
test -f "$root/index.sqlite"
test -x "$node"
runuser -u dishcrave -- test -r "$cred"
grep -Fqx "MEDIA_STORAGE_ROOT=$root" /etc/dishcrave/media.env
grep -Fqx "FIREBASE_PROJECT_ID=$project" /etc/dishcrave/media.env
runuser -u dishcrave -- "$node" -e 'if (require(process.argv[1]).project_id !== process.argv[2]) process.exit(1)' "$cred" "$project"
command -v ffprobe
command -v ffmpeg
df -h "$root"
du -sh "$root"
backup=/var/lib/dishcrave/phase1-$(date -u +%Y%m%dT%H%M%SZ)
install -d -m 0700 -o dishcrave -g dishcrave "$backup"
tar -cf /root/phase1-previous.tar src/media/app.js src/media/storage.js src/media/processing.js
systemctl stop dishcrave-media
test ! -e "$root/.server.lock"
runuser -u dishcrave -- "$node" scripts/media-backup.mjs create "$root" "$backup/media"
runuser -u dishcrave -- "$node" scripts/media-backup.mjs verify "$backup/media"
```

If a check fails, stop. If the service has stopped, restart it with the old code before investigating. Never remove a storage lock while a writer may be active. Before applying changes to Firebase, take and verify a Firestore backup or export of the posts collection in project `dishcrave-app`. Use an existing approved backup destination. Do not grant extra access for this script.

## 3. Install and preview

```bash
tar -xf /root/phase1.tar
for f in src/media/app.js src/media/storage.js src/media/processing.js scripts/backfill-media-dimensions.mjs; do
  "$node" --check "$f"
done
preview_dimensions() {
  runuser -u dishcrave -- env -u FIRESTORE_EMULATOR_HOST -u FIREBASE_AUTH_EMULATOR_HOST \
    FIREBASE_PROJECT_ID="$project" FIREBASE_SERVICE_ACCOUNT_PATH="$cred" \
    "$node" scripts/backfill-media-dimensions.mjs --root "$root" --project "$project" "$@"
}
preview_dimensions
```

Check that `apply` is false, `errors` is zero and the counts are expected. The script only considers published media. It skips missing posts, mismatched owners or attachments, held or deleted content and closing accounts. It reads each candidate post and its authorization records, so normal Firestore read charges may apply. A dry run does not add columns or write documents.

## 4. Optional backfill with separate approval

If approval is pending, skip to step 5. To backfill later, stop the service again, refresh backups and repeat the preview first.

```bash
preview_dimensions --apply
preview_dimensions
```

The repeat preview should report zero outstanding posts, attachments, SQLite changes and errors. Each Firestore update is transactional and limited to the media array. SQLite is updated separately. After an interruption, inspect the preview and rerun only the outstanding work. Do not restore a whole database over newer posts.

## 5. Restart and verify before distributing clients

```bash
systemctl start dishcrave-media
systemctl is-active dishcrave-media dishcrave-cf-origin dishcrave-tunnel
journalctl -u dishcrave-media -n 15 --no-pager
```

On the development machine, check the endpoint after startup.

```sh
curl --fail --show-error https://media.dishcrave.online/health
```

Expect HTTP 200 with `ok: true`. In an approved test environment check an old client and an updated client against the server. Publish a rotated video and a mixed carousel with a test account, compare the thumbnail to playback, check full-screen viewing and double-tap, then verify that a blocked account still cannot read the media. Build clients from the reviewed branch with `--dart-define=MEDIA_SERVER_BASE_URL=https://media.dishcrave.online`.

If startup fails, stop the service, restore the three source files from `/root/phase1-previous.tar` in `/opt/dishcrave/backend`, then restart and verify health. The older server ignores the nullable columns and optional attachment fields. No data rollback is needed for a code rollback.
