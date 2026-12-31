#!/bin/sh
# Build the regular app with the local debug certificate for private device testing.
set -eu
cd "$(dirname "$0")/.."
if [ -z "${JAVA_HOME:-}" ] && [ -d /opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home ]; then
  export JAVA_HOME=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home
fi
if [ -n "${JAVA_HOME:-}" ]; then export PATH="$JAVA_HOME/bin:$PATH"; fi
export ANDROID_HOME="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}"
if [ -n "${MEDIA_SERVER_BASE_URL:-}" ]; then
  case "$MEDIA_SERVER_BASE_URL" in
    https://?*) set -- "--dart-define=MEDIA_SERVER_BASE_URL=$MEDIA_SERVER_BASE_URL" ;;
    *) echo "Provide an HTTPS media endpoint." >&2; exit 1 ;;
  esac
elif [ -f .team/media-url.json ]; then
  set -- --dart-define-from-file=.team/media-url.json
else
  echo "Set MEDIA_SERVER_BASE_URL to the HTTPS media endpoint (for example https://media.dishcrave.online) or create .team/media-url.json." >&2
  exit 1
fi
flutter pub get --enforce-lockfile
flutter build apk --profile --no-pub "$@"
