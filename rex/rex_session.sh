#!/usr/bin/env bash

# Open or create the Rex session for a project/worktree dir and print its session ID.
# A new session gets four tabs: claude, nvim, lazygit, terminal (see session.lua).
# --setup adds a focused "setup" tab that runs wt.sh --actions (for a new worktree).
# --select shows the session in the Rex app (needs Remote Control); without a dir, pick one first.
# --heal SESSION DIR adds whichever of the four tabs the session is missing and prints nothing.

scripts=~/.dotfiles/scripts
rex_dir=~/.dotfiles/rex
# shellcheck source=/dev/null
source "$rex_dir/rex_bin.sh"

if [[ $1 == --heal ]]; then
    exec "$REX" do "$rex_dir/session.lua" mode=heal session="$2" dir="$3"
fi

setup=0
select=0
while [[ $1 == --* ]]; do
    case $1 in
        --setup) setup=1 ;;
        --select) select=1 ;;
        *) echo "rex_session: unknown option $1" >&2; exit 2 ;;
    esac
    shift
done

if [[ $# -eq 1 ]]; then
    dir=$(cd "$1" 2>/dev/null && pwd)
    [[ -n $dir ]] || { echo "Not a valid directory: $1" >&2; exit 1; }
else
    dir=$("$scripts/pick_project.sh") || exit 0
fi

label=$(session_label "$dir")
id=$("$REX" do "$rex_dir/session.lua" mode=open label="$label" dir="$dir" setup=$setup wt="$scripts/wt.sh") || exit 1

if ((select)); then
    "$REX" do session.select session_id="$id" > /dev/null 2>&1 || echo "rex_session: couldn't show the session, press Shift+Cmd+S to switch to $label" >&2
fi
echo "$id"
