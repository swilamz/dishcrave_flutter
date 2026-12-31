# Video duration and adaptive post rollout

1. Deploy the reviewed **server first**, including `backend/src/media/{app,storage,processing,community_search}.js` and `backend/scripts/backfill-media-dimensions.mjs`. Keep the current service configuration and tunnel. Check a new video's upload and published metadata. No DNS, Firestore rules, or index changes are required.
2. Preview the historical backfill. Apply separately if approved.
3. Release the Flutter build. Older posts without dimensions keep the 1.03 frame. Videos without stored duration can use the native player's duration once initialized.

## Preview on the VPS

These commands have **not** been run against production. The paths follow [the Phase 2 deployment record](PHASE2_ROLLOUT.md). Use a root Bash session on the VPS during an approved maintenance window. Run each block as written in the same shell. Stop if a path or project differs. Pause any separate writers. Both modes stop the media service temporarily and read live Firestore, which can incur read charges. Preview leaves the media metadata unchanged. Normal service startup jobs resume when the service restarts.

```bash
video_backfill() (
  set -euo pipefail
  umask 077
  mode=${1:?Specify preview or apply}
  [[ $mode == preview || $mode == apply ]] || exit 2
  cd /opt/dishcrave/backend
  service=dishcrave-media
  root=/var/lib/dishcrave/live-media-20261231
  project=dishcrave-app
  cred=/etc/dishcrave/firebase-admin.json
  script=scripts/backfill-media-dimensions.mjs
  systemctl is-active --quiet "$service"
  pid=$(systemctl show -p MainPID --value "$service")
  node=$(readlink -f "/proc/$pid/exe")
  test -x "$node"
  test -f "$root/index.sqlite"
  grep -Fqx "MEDIA_STORAGE_ROOT=$root" /etc/dishcrave/media.env
  grep -Fqx "FIREBASE_PROJECT_ID=$project" /etc/dishcrave/media.env
  grep -q durationMs "$script"
  runuser -u dishcrave -- "$node" --check "$script"
  runuser -u dishcrave -- "$node" -e 'if(require(process.argv[1]).project_id!==process.argv[2])process.exit(1)' "$cred" "$project"
  runuser -u dishcrave -- ffprobe -version >/dev/null
  df -h /var/lib/dishcrave
  du -sh "$root"

  scan() {
    runuser -u dishcrave -- env -u FIRESTORE_EMULATOR_HOST -u FIREBASE_AUTH_EMULATOR_HOST \
      FIREBASE_PROJECT_ID="$project" FIREBASE_SERVICE_ACCOUNT_PATH="$cred" \
      "$node" "$script" --root "$root" --project "$project" "$@"
  }
  restart_media() {
    status=$?
    trap - EXIT
    systemctl start "$service" || exit 1
    systemctl is-active --quiet "$service" || exit 1
    runuser -u dishcrave -- "$node" --input-type=module -e '
      for (const url of ["http://127.0.0.1:8080/health","https://media.dishcrave.online/health"]) {
        let ok = false;
        for (let n = 0; n < 10 && !ok; n++) {
          try {
            const res = await fetch(url, {signal: AbortSignal.timeout(5000)});
            ok = res.ok && (await res.json()).ok === true;
          } catch {}
          if (!ok) await new Promise(r => setTimeout(r, 2000));
        }
        console.log(url, ok ? "healthy" : "failed");
        if (!ok) process.exitCode = 1;
      }' || exit 1
    exit "$status"
  }
  trap restart_media EXIT
  trap 'exit 130' INT TERM HUP
  systemctl stop "$service"
  test ! -e "$root/.server.lock"
  scan || exit 1
  if [[ $mode == apply ]]; then
    read -r -p 'Check fresh preview, disk space and verified Firestore backup. Type APPLY to proceed: ' answer
    [[ $answer == APPLY ]] || exit 1
    backup=$(mktemp -d /var/lib/dishcrave/video-backfill.XXXXXXXX)
    chown dishcrave:dishcrave "$backup"
    echo "Backup directory $backup/media"
    runuser -u dishcrave -- "$node" scripts/media-backup.mjs create "$root" "$backup/media"
    runuser -u dishcrave -- "$node" scripts/media-backup.mjs verify "$backup/media"
    scan --apply || exit 1
    scan || exit 1
  fi
)
video_backfill preview
```

Expect `apply: false`, zero errors and two healthy endpoints. Review the post, attachment, SQLite and skipped counts. The script measures published local media, including videos that already have dimensions. It fills missing dimensions and positive integer video durations in milliseconds. It checks ownership and file identity and skips unavailable, moderated or closing accounts' content where applicable. Unmatched items in a partially matched post do not increment the skipped-post count.

## Apply only after separate approval

First verify a current Firestore backup covering the **posts** collection and its restore procedure. The offline media backup covers SQLite and files only. Check that there is room for a full media copy plus operating headroom. The command repeats preview, asks for confirmation while offline, creates and verifies a private backup, applies changes, then previews again. Decline if the counts changed unexpectedly.

```bash
video_backfill apply
```

Expect zero pending posts, attachments, SQLite changes and errors on the final scan. Skips may remain. The exit trap attempts to restart and check the service on success or failure. If interrupted, verify service health manually and never remove an active lock. Firestore and SQLite writes are separate. On partial failure, reconcile the error and preview again before retrying. For code rollback, restore the previous server release and keep the additive metadata. Do not overwrite newer uploads or unrelated post changes with an old snapshot.
