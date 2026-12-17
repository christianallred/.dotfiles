#!/usr/bin/env bash

# Pick a project from ~/code or a worktree under ~/code/worktrees/<repo>/<branch>.
# With --repos, only list main git checkouts in ~/code (no worktrees).
# With --list, print every absolute path instead of opening fzf.
# With --marked, print "w<TAB>path" for git worktrees (their .git is a file) and "-<TAB>path" for the rest.
# The fzf list marks worktrees with ⎇.
# Prints the absolute path to stdout on selection; exits non-zero on cancel.

list_projects() {
    find ~/code -mindepth 1 -maxdepth 1 -type d 2>/dev/null
    find ~/code/worktrees -mindepth 2 -maxdepth 2 -type d 2>/dev/null
}

# Worktrees have a .git file, main checkouts a .git directory
list_repos() {
    find ~/code -mindepth 2 -maxdepth 2 -name .git -type d 2>/dev/null | sed 's|/\.git$||'
}

lister=list_projects
list_only=0
marked=0
for arg in "$@"; do
    case $arg in
        --repos) lister=list_repos ;;
        --list) list_only=1 ;;
        --marked) marked=1 ;;
    esac
done

if ((marked)); then
    $lister | while read -r path; do
        if [[ -f $path/.git ]]; then printf 'w\t%s\n' "$path"; else printf -- '-\t%s\n' "$path"; fi
    done
    exit
fi

if ((list_only)); then
    $lister
    exit
fi

# Each fzf line is a marker, a tab, then the path with $HOME shortened to ~
selected=$($lister | while read -r path; do
    marker=" "
    [[ -f $path/.git ]] && marker="⎇"
    printf '%s\t%s\n' "$marker" "${path/#$HOME/\~}"
done | fzf --reverse --info=inline-right --delimiter=$'\t' --tabstop=2)

if [[ -z $selected ]]; then
    exit 1
fi

# Drop the marker and expand ~ back to the absolute path
selected=${selected#*$'\t'}
echo "${selected/#\~/$HOME}"
