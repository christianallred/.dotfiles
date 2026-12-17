# Sourced by the Rex scripts: sets $REX to the rex CLI and defines session_label.
# Rex.app doesn't put the CLI on PATH, so fall back to the copy inside the bundle.

REX=$(command -v rex || true)
[[ -n $REX ]] || REX="/Applications/Rex.app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex"

# Session label for a project dir: the path with $HOME stripped, same as the tmux session name
session_label() {
    echo "${1#$HOME/}" | tr ':.?' '___'
}
