# Dishcrave Phase 2 rollout

Run only after authorization. These commands cover Phase 1 and Phase 2 together. Do not install the older Phase 1 archive over this release. The paths and pre-change revision come from the previous deployment record. Stop on any mismatch and reconcile with the actual VPS first.

## 1. Prepare the reviewed source locally

Use Bash in the checkout. The default base is the recorded pre-Phase 1 server. If the Phase 1 archive was already installed, use `base=7889d37` instead. This package excludes credentials, test data, dependency trees and the working directory's unrelated changes.

```bash
set -euo pipefail
base=d4c27f6
release=21f8e83
stage=$(mktemp -d)
files=(package.json package-lock.json src/media/{app,community_reads,community_search,firebase,post_engagement,processing,server,storage,verification_emails,verification_templates}.js scripts/{backfill-media-dimensions.mjs,migrate-handles.mjs,report-handles.js})
git archive "$release:backend" "${files[@]}" > "$stage/phase2.tar"
touch "$stage/phase2.new"
for f in "${files[@]}"; do
  if git cat-file -e "$base:backend/$f" 2>/dev/null; then
    git show "$base:backend/$f" | shasum -a 256 | awk -v file="$f" '{print $1 "  " file}'
  else
    echo "$f" >> "$stage/phase2.new"
  fi
done > "$stage/phase2.before"
(cd "$stage" && shasum -a 256 phase2.tar phase2.new phase2.before > phase2.sha256)
key="$HOME/.ssh/dishcrave-vps-168250"
target=root@vps-168250.ssh.vps1euro.fr
opts=(-i "$key/id_ed25519" -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$key/known_hosts")
scp -P 9152 "${opts[@]}" "$stage"/phase2.* "$target:/root/"
ssh -p 9152 "${opts[@]}" "$target"
```

## 2. Verify and back up on the VPS

Use one root Bash session in a maintenance window. Check service identity, free space, media size and project before stopping anything. Keep the existing systemd configuration and tunnel. For any approved Firebase writes, first verify a current Firestore backup and recovery procedure for the target project.

```bash
set -euo pipefail
umask 077
cd /root
sha256sum -c phase2.sha256
cd /opt/dishcrave/backend
sha256sum -c /root/phase2.before
while read -r f; do test ! -e "$f"; done < /root/phase2.new
pid=$(systemctl show -p MainPID --value dishcrave-media)
node=$(readlink -f "/proc/$pid/exe")
root=/var/lib/dishcrave/live-media-20261231
project=dishcrave-app
cred=/etc/dishcrave/firebase-admin.json
test -f "$root/index.sqlite"
grep -Fqx "MEDIA_STORAGE_ROOT=$root" /etc/dishcrave/media.env
grep -Fqx "FIREBASE_PROJECT_ID=$project" /etc/dishcrave/media.env
runuser -u dishcrave -- "$node" -e 'if(require(process.argv[1]).project_id!==process.argv[2])process.exit(1)' "$cred" "$project"
command -v ffprobe
command -v ffmpeg
df -h "$root"
du -sh "$root"
backup=/var/lib/dishcrave/phase2-$(date -u +%Y%m%dT%H%M%SZ)
install -d -m 0700 -o dishcrave -g dishcrave "$backup"
previous=/root/phase2-previous-$(date -u +%Y%m%dT%H%M%SZ).tar
tar -cf "$previous" src/media scripts package.json package-lock.json
# Stage the locked dependencies without changing the running process.
deps=$(mktemp -d /opt/dishcrave/phase2-deps.XXXXXX)
tar --no-same-owner -xpf /root/phase2.tar -C "$deps" package.json package-lock.json
chown dishcrave:dishcrave "$deps"
npm=$(command -v npm)
runuser -u dishcrave -- env PATH="$(dirname "$node"):$PATH" "$npm" --prefix "$deps" ci --omit=dev --no-fund
runuser -u dishcrave -- "$node" -e 'require(process.argv[1]+"/node_modules/sharp")' "$deps"
chown -R root:root "$deps"
echo "$deps"
echo "$previous"
systemctl stop dishcrave-media
test ! -e "$root/.server.lock"
runuser -u dishcrave -- "$node" scripts/media-backup.mjs create "$root" "$backup/media"
runuser -u dishcrave -- "$node" scripts/media-backup.mjs verify "$backup/media"
```

If backup fails, restart the unchanged service and investigate. Never remove a live storage lock.

## 3. Install the server and verify before sharing the app

```bash
tar --no-same-owner -xpf /root/phase2.tar
tar -tf /root/phase2.tar | grep -E '\.(mjs|js)$' | while read -r f; do runuser -u dishcrave -- "$node" --check "$f"; done
mv node_modules "$deps/previous-node-modules"
mv "$deps/node_modules" node_modules
systemctl start dishcrave-media
systemctl is-active dishcrave-media dishcrave-cf-origin dishcrave-tunnel
journalctl -u dishcrave-media -n 20 --no-pager
curl -fsS --retry 6 --retry-connrefused http://127.0.0.1:8080/health
curl -fsS --retry 3 https://media.dishcrave.online/health
```

Expect both health checks to return `ok: true`. The dependency refresh above applies to the VPS only. No Firebase rules, Functions, composite indexes, worker or DNS updates are required for this server release. The separate Functions lockfile takes effect on the next approved Functions build and deployment. Keep the existing username gate unchanged. Older clients retain their request shapes and a bilingual text fallback in Activity. Test both builds using approved staging accounts, including like retries, reply navigation, blocks, an Arabic search across pages, cache eviction and logout. The new search requires the updated server.

Search starts a Firestore listener per requested collection on first use. Budget approximately one read per post and completed profile on a fresh load, plus changes, reconnects, candidate documents, moderation markers, block and closure checks. The server checks Firebase Auth for people. Monitor first-search latency and memory with `systemctl show dishcrave-media -p MemoryCurrent -p NRestarts` and Firestore usage before expanding traffic.

For code rollback, stop the service, restore `tar -xpf "$previous"` in the same directory. If dependencies were swapped, run `mv node_modules "$deps/failed-node-modules" && mv "$deps/previous-node-modules" node_modules` before restarting and repeating both checks. Newly added files are unused by the old entry point. Keep existing data and reservations. Roll back the client if it depends on the search endpoint.

## 4. Optional Firebase operations, each separately authorized

In the same VPS session define this helper. Even previews read live records. Keep reports private.

```bash
admin_script() {
  runuser -u dishcrave -- env -u FIRESTORE_EMULATOR_HOST -u FIREBASE_AUTH_EMULATOR_HOST \
    FIREBASE_PROJECT_ID="$project" FIREBASE_SERVICE_ACCOUNT_PATH="$cred" "$node" "$@"
}
admin_script scripts/migrate-handles.mjs --project "$project"
```

If already ready and reconciled, leave the gate alone. Otherwise inspect invalid UIDs, duplicate groups, unpublished names, mismatches and missing claims. Resolve exceptions with owners. Never auto-rename or override a claim. If legacy clients can still write usernames directly, **defer cutover**. Follow [the compatibility checklist](PROFILE_HANDLES.md) to freeze competing writes and verify existing server-only protections before proceeding. Do not apply unrelated security rules as part of this release.

Only with backfill approval, a verified backup, paused registration and other writers frozen, rerun preview, then create missing claims and re-audit.

```bash
admin_script scripts/migrate-handles.mjs --project "$project"
admin_script scripts/migrate-handles.mjs --project "$project" --apply
admin_script scripts/migrate-handles.mjs --project "$project"
```

Stop on any outstanding issue. After separate cutover approval and verification that ownership rules are enforced, run the following. It audits again in a transaction and only sets the readiness field. Resume authorized writers and verify registration, rename and collision handling.

```bash
admin_script scripts/migrate-handles.mjs --project "$project" --mark-ready --confirm-project "$project"
admin_script scripts/migrate-handles.mjs --project "$project"
```

The optional media backfill is independent. Use a fresh maintenance window, stop the service, refresh backups and execute [the Phase 1 preview and optional apply steps](POST_MEDIA_DIMENSIONS.md#3-install-and-preview) starting at the `preview_dimensions` function. Skip all archive extraction. Restart and recheck both endpoints.
