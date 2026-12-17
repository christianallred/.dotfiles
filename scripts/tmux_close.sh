#!/usr/bin/env bash

# Pick tmux sessions to close (TAB to mark several), confirm, and kill them.
# A client sitting in a session that is going away is moved to its previous session first.

selected=$(tmux list-sessions -F '#S' |
    fzf --multi --reverse --info=inline-right --prompt='close> ' \
        --header='TAB to mark several, ENTER to close') || exit 0
[[ -n $selected ]] || exit 0

count=$(grep -c . <<< "$selected")
read -rp "close $count session(s) and everything running in them? [y/N] " answer
[[ $answer == [yY] ]] || exit 0

current=$(tmux display-message -p '#S')
if grep -qxF "$current" <<< "$selected"; then
    tmux switch-client -l 2> /dev/null || tmux switch-client -n
fi

while IFS= read -r name; do
    tmux kill-session -t "=$name"
done <<< "$selected"
