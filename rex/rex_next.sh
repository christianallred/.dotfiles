#!/usr/bin/env bash

# Print "<session id> <window id>" of the session whose tab has waited longest on me
# (a program reported state done or blocked over OSC 7501), skipping the current session.
# Exits 1 when no other session is waiting. Usage: rex_next.sh [current session id]

# shellcheck source=/dev/null
source ~/.dotfiles/rex/rex_bin.sh
out=$("$REX" do ~/.dotfiles/rex/sessions.lua mode=next current="$1")
[[ -n $out ]] || exit 1
echo "$out"
