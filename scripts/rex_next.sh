#!/usr/bin/env bash

# Print "<session id> <window id>" of the session whose tab has waited longest on me
# (a program reported state done or blocked over OSC 7501), skipping the current session.
# Exits 1 when no other session is waiting. Usage: rex_next.sh [current session id]

# shellcheck source=/dev/null
source ~/.dotfiles/scripts/rex_bin.sh
current=$1

waiting=$(
    "$REX" ls --json | yq -p=json '.sessions[].session_id' | while read -r session; do
        [[ $session == "$current" ]] && continue
        "$REX" block ls -s "$session" --json | yq -p=json '.blocks[] | .block_id + " " + .window_id' | while read -r block window; do
            "$REX" block call -s "$session" -b "$block" program_status 2> /dev/null |
                yq -p=json '.records[] | select(.state == "done" or .state == "blocked") | .updated_at' |
                while read -r updated; do
                    printf '%s %s %s\n' "$updated" "$session" "$window"
                done
        done
    done | sort | head -n 1
)

[[ -n $waiting ]] || exit 1
read -r _ session window <<< "$waiting"
echo "$session $window"
