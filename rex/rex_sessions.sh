#!/usr/bin/env bash

# List Rex sessions as "<session id>\t<label>\t<tab count>\t<status>\t<worktree>", one per line.
# status is "blocked" or "done" when a program in the session reported it over OSC 7501
# (blocked wins), and empty otherwise. worktree is "1" when the session's dir is a git worktree.
# Used by `ta`; the Rex switcher runs sessions.lua itself.

# shellcheck source=/dev/null
source ~/.dotfiles/rex/rex_bin.sh
exec "$REX" do ~/.dotfiles/rex/sessions.lua mode=list
