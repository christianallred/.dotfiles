#!/usr/bin/env bash

# List Rex sessions as "<session id>\t<label>\t<tab count>\t<status>", one per line.
# status is "blocked" or "done" when a program in the session reported it over OSC 7501
# (blocked wins), and empty otherwise. Used by the Rex session switcher and `ta`.

# shellcheck source=/dev/null
source ~/.dotfiles/scripts/rex_bin.sh

"$REX" ls --json | yq -p=json -o=tsv '.sessions[] | [.session_id, .label]' | while IFS=$'\t' read -r session label; do
    tabs=$("$REX" session inspect "$session" --json | yq -p=json '.windows | length')
    status=$(
        "$REX" block ls -s "$session" --json | yq -p=json '.blocks[].block_id' | while read -r block; do
            "$REX" block call -s "$session" -b "$block" program_status 2> /dev/null |
                yq -p=json '.records[].state'
        done | grep -E '^(blocked|done)$' | sort | head -n 1
    )
    printf '%s\t%s\t%s\t%s\n' "$session" "$label" "$tabs" "$status"
done
