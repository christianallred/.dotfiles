#!/usr/bin/env bash

# Kill the Rex sessions with the given IDs. Usage: rex_kill.sh SESSION_ID...

# shellcheck source=/dev/null
source ~/.dotfiles/scripts/rex_bin.sh
exec "$REX" kill "$@"
