#!/usr/bin/env bash
set -euo pipefail

script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
printf 'Paste the Telegram bot token, then press Enter. The token will stay hidden.\n' >/dev/tty
IFS= read -rs bot_token </dev/tty
printf '\n' >/dev/tty
printf '%s' "$bot_token" | node "$script_dir/link-telegram-alerts.mjs"
