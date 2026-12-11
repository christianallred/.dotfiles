#!/bin/sh
# Usage: tmux-next-ready.sh <client> <current session id>
# Switches the client to the Claude pane that has waited longest, skipping the current session.
client=$1
current=$2

next=$(tmux list-sessions -F '#{@claude_waiting_since} #{@claude_waiting_pane} #{session_id}' |
  awk -v cur="$current" 'NF == 3 && $3 != cur' | sort -n | head -n 1 | cut -d ' ' -f 2)

if [ -z "$next" ]; then
  tmux display-message -c "$client" "no other claude session is waiting"
else
  tmux switch-client -c "$client" -t "$next"
fi
