#!/bin/sh
# Usage: tmux-waiting.sh blocked|done|clear
[ -n "$TMUX_PANE" ] || exit 0

case "$1" in
  blocked|done)
    tmux set-option -t "$TMUX_PANE" @claude_waiting "$1"
    # keep the session's place in the ready queue when it goes from blocked to done
    if [ -z "$(tmux show-options -qv -t "$TMUX_PANE" @claude_waiting_since)" ]; then
      tmux set-option -t "$TMUX_PANE" @claude_waiting_since "$(date +%s)"
      tmux set-option -t "$TMUX_PANE" @claude_waiting_pane "$TMUX_PANE"
    fi
    ;;
  clear)
    tmux set-option -u -t "$TMUX_PANE" @claude_waiting
    tmux set-option -u -t "$TMUX_PANE" @claude_waiting_since
    tmux set-option -u -t "$TMUX_PANE" @claude_waiting_pane
    ;;
esac >/dev/null 2>&1
exit 0
