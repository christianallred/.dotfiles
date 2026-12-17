#!/usr/bin/env bash

# Add back whichever of the claude, nvim, lazygit and terminal windows the current tmux session
# is missing, each at its usual number when that number is free. Run from inside tmux.

session=$(tmux display-message -p '#{session_name}')
dir=$(tmux display-message -p '#{session_path}')
existing=$(tmux list-windows -t "=$session" -F '#{window_name}')

tools=(claude nvim lazygit terminal)
for i in "${!tools[@]}"; do
    name=${tools[i]}
    grep -qxF "$name" <<< "$existing" && continue

    target="$session:$((i + 1))"
    tmux new-window -d -t "$target" -n "$name" -c "$dir" 2> /dev/null ||
        tmux new-window -d -t "$session:" -n "$name" -c "$dir"

    case $name in
        claude) tmux send-keys -t "$session:$name" "claude" C-m ;;
        nvim) tmux send-keys -t "$session:$name" "nvim ." C-m ;;
        lazygit) tmux send-keys -t "$session:$name" "lg" C-m ;;
    esac
done
