#!/bin/sh
# Run as the origin service user. Check access without writing any files.
set -eu
dir=${1:-/run/dishcrave-cf-live/body}
if [ ! -d "$dir" ] || [ -L "$dir" ] || [ ! -x "$dir" ] || [ ! -w "$dir" ]; then
  echo "Upload directory unavailable to $(id -un) / مجلد الرفع غير متاح للمستخدم" >&2
  exit 1
fi
echo "Upload directory accessible / مجلد الرفع متاح"
