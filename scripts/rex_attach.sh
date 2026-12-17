#!/usr/bin/env bash

# Pick a Rex session in fzf and show it in the Rex app (Rex counterpart of `ta`).
# Showing it needs Remote Control (Rex Settings > General); without it, use Shift+Cmd+S.

scripts=~/.dotfiles/scripts
# shellcheck source=/dev/null
source "$scripts/rex_bin.sh"

selected=$("$scripts/rex_sessions.sh" |
    awk -F'\t' '{ printf "%s\t%s  (%s tabs)%s\n", $1, $2, $3, ($4 ? "  ● " $4 : "") }' |
    fzf --reverse --prompt='session> ' --delimiter='\t' --with-nth=2) || exit 0

"$REX" do session.select session_id="${selected%%$'\t'*}" > /dev/null 2>&1 ||
    echo "couldn't switch: turn on Remote Control in Rex Settings > General, or press Shift+Cmd+S" >&2
