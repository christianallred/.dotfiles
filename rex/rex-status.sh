#!/bin/sh
# Usage: rex-status.sh working|done|clear|blocked permission|question
# Reports Claude's state to Rex with the Program Status Protocol (OSC 7501), so Rex marks the
# session and tab. Does nothing outside Rex, and inside tmux, where tmux-waiting.sh does this job.
[ -n "$REX_BLOCK" ] && [ -z "$TMUX" ] || exit 0

case "$1" in
  working) body="state=working:app=claude-code" ;;
  done) body="state=done:app=claude-code" ;;
  blocked) body="state=blocked:kind=${2:-permission}:app=claude-code" ;;
  clear) body="state=clear" ;;
  *) exit 0 ;;
esac

printf '\033]7501;%s\033\\' "$body" > /dev/tty 2>/dev/null
exit 0
