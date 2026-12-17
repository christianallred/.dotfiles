#!/usr/bin/env bash

# Pick worktrees of the repos in ~/code (TAB to mark several), git worktree remove them,
# and kill any tmux session opened in them. Picking and the uncommitted-changes prompt
# happen in the popup; the removal runs in the tmux server (--run) and reports in
# status-right when it finishes. A client sitting in a session that is going away
# is moved to its previous session first.
#
# Non-interactive modes: --list prints "label<TAB>path<TAB>main" per worktree;
# --remove PATH MAIN [--force] removes one and kills its sessions (tmux and Rex).

cd "$HOME" || exit 1

# shellcheck source=/dev/null
source ~/.dotfiles/rex/rex_bin.sh

# A worktree has a .git file naming its main checkout: "gitdir: <main>/.git/worktrees/<name>".
# Reading those files instead of running git in every repo keeps the list instant.
list_worktrees() {
    local dir gitdir main tilde='~'
    for dir in ~/code/*/ ~/code/worktrees/*/*/; do
        dir=${dir%/}
        [[ -f $dir/.git ]] || continue
        gitdir=$(sed -n 's/^gitdir: //p' "$dir/.git")
        main=${gitdir%/.git/worktrees/*}
        printf '%s\t%s\t%s\n' "${dir/#$HOME/$tilde}" "$dir" "$main"
    done
}

sessions_in() {
    tmux list-sessions -F "#{session_path}"$'\t'"#{session_name}" 2>/dev/null |
        awk -F'\t' -v p="$1" '$1 == p || index($1, p "/") == 1 { print $2 }'
}

# Kill the tmux sessions opened in a worktree and its Rex session
kill_sessions() {
    local s
    while IFS= read -r s; do
        [[ -n $s ]] && tmux kill-session -t "=$s"
    done < <(sessions_in "$1")
    "$REX" kill "$(session_label "$1")" > /dev/null 2>&1
}

# Remove one worktree and any now-empty parent dirs under ~/code/worktrees. Output goes to $log.
remove_worktree() {
    local path=$1 main=$2 force=$3 dir
    kill_sessions "$path"
    git -C "$main" worktree prune
    git -C "$main" worktree remove $force "$path" >> "$log" 2>&1 || return 1
    dir=${path%/*}
    while [[ $dir == "$HOME/code/worktrees/"* ]] && rmdir "$dir" 2>/dev/null; do dir=${dir%/*}; done
}

# Remove the worktrees listed in the jobs file (label, path, main, force per line).
# Inside tmux the result shows in status-right for 5 seconds (@wt_clean_msg);
# git's output for a failed removal stays in $log.
log=/tmp/wt_clean.log
run() {
    local jobs=$1 label path main force removed=0 failed=0 msg
    : > "$log"
    while IFS=$'\t' read -r label path main force; do
        if remove_worktree "$path" "$main" "$force"; then
            removed=$((removed + 1))
        else
            echo "failed to remove $label" >> "$log"
            failed=$((failed + 1))
        fi
    done < "$jobs"
    rm -f "$jobs"

    if ((failed)); then
        msg="#[fg=red,bold]✗ $failed worktree removal(s) failed: $log"
    else
        msg="#[fg=green]✓ removed $removed worktree(s)"
    fi
    if [[ -n $TMUX ]]; then
        tmux set -g @wt_clean_msg "$msg" \; refresh-client -S
        sleep 5
        tmux set -gu @wt_clean_msg \; refresh-client -S
    else
        ((failed)) && cat "$log"
        echo "removed $removed, failed $failed"
    fi
    return $((failed > 0))
}

if [[ $1 == --run ]]; then
    run "$2" > /dev/null 2>&1
    exit
fi

# Non-interactive modes, used by the Rex actions in rex/init.lua
case $1 in
    --list)
        list_worktrees
        exit
        ;;
    --remove)
        : > "$log"
        remove_worktree "$2" "$3" "$4"
        status=$?
        ((status)) && cat "$log" >&2
        exit $status
        ;;
esac

selected=$(list_worktrees | fzf --multi --reverse --info=inline-right \
    --delimiter='\t' --with-nth=1 --prompt='remove> ' \
    --header='TAB to mark several, ENTER to remove' \
    --preview='git -C {2} status -sb; echo; git -C {2} log --oneline -10')
[[ -z $selected ]] && exit 0

lines=()
while IFS= read -r line; do lines+=("$line"); done <<< "$selected"

current=""
[[ -n $TMUX ]] && current=$(tmux display-message -p '#S')
leave_current=0
jobs=$(mktemp -t wt_clean) || exit 1

for line in "${lines[@]}"; do
    IFS=$'\t' read -r label path main <<< "$line"

    force=""
    if [[ -n $(git -C "$path" status --porcelain 2>/dev/null) ]]; then
        git -C "$path" status -s
        read -rp "$label has uncommitted changes, remove anyway? [y/N] " answer
        if [[ $answer != [yY] ]]; then
            echo "skipped $label"
            continue
        fi
        force=--force
    fi

    printf '%s\t%s\t%s\t%s\n' "$label" "$path" "$main" "$force" >> "$jobs"
    [[ -n $current ]] && sessions_in "$path" | grep -qxF "$current" && leave_current=1
done

if [[ ! -s $jobs ]]; then
    rm -f "$jobs"
    exit 0
fi

if [[ -z $TMUX ]]; then
    run "$jobs"
    exit
fi

tmux run-shell -b "PATH='$PATH' '$0' --run '$jobs'"
((leave_current)) && { tmux switch-client -l 2>/dev/null || tmux switch-client -n; }
exit 0
