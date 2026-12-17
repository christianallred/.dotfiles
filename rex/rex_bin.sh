# Sourced by the Rex scripts: sets $REX to the rex CLI and defines session_label.
# Rex.app doesn't put the CLI on PATH, so fall back to the copy inside the bundle.

REX=$(command -v rex || true)
[[ -n $REX ]] || REX="/Applications/Rex.app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex"

# Session label for a project dir: the path with $HOME stripped, same as the tmux session name
session_label() {
    echo "${1#$HOME/}" | tr ':.?' '___'
}

# Directory a session was opened for, from its label. Empty when it can't be found; a leading
# "_" is tried as "." because session_label turns dots into underscores.
session_dir() {
    local label=$1 dir
    for dir in "$HOME/$label" "$HOME/.${label#_}"; do
        [[ -d $dir ]] && { echo "$dir"; return; }
    done
}

# A git worktree has a .git file, a main checkout a .git directory
is_worktree() {
    [[ -f $1/.git ]]
}
