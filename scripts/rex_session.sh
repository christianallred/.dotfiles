#!/usr/bin/env bash

# Open or create the Rex session for a project/worktree dir and print its session ID.
# A new session gets four tabs: claude, nvim, lazygit, terminal. A tool that exits leaves a shell
# in its tab, as tmux did, instead of closing the tab.
# --setup adds a focused "setup" tab that runs the repo's wt.yml actions (for a new worktree).
# --select shows the session in the Rex app (needs Remote Control); without a dir, pick one first.

scripts=~/.dotfiles/scripts
# shellcheck source=/dev/null
source "$scripts/rex_bin.sh"

setup=0
select=0
while [[ $1 == --* ]]; do
    case $1 in
        --setup) setup=1 ;;
        --select) select=1 ;;
        *) echo "rex_session: unknown option $1" >&2; exit 2 ;;
    esac
    shift
done

if [[ $# -eq 1 ]]; then
    dir=$(cd "$1" 2>/dev/null && pwd)
    [[ -n $dir ]] || { echo "Not a valid directory: $1" >&2; exit 1; }
else
    dir=$("$scripts/pick_project.sh") || exit 0
fi

label=$(session_label "$dir")
id=$("$REX" ls --json | L=$label yq -p=json '.sessions[] | select(.label == strenv(L)) | .session_id' | head -n 1)

if [[ -z $id ]]; then
    id=$("$REX" new "$label" -c "$dir" --window claude --json -- sh -c 'claude; exec zsh -l' | yq -p=json '.session_id') || exit 1
    "$REX" window new nvim -s "$id" -c "$dir" --focus=false -- sh -c 'nvim .; exec zsh -l' > /dev/null
    "$REX" window new lazygit -s "$id" -c "$dir" --focus=false \
        --env "LG_CONFIG_FILE=$HOME/.config/lazygit/config.yml" -- sh -c 'lazygit; exec zsh -l' > /dev/null
    "$REX" window new terminal -s "$id" -c "$dir" --focus=false > /dev/null
    ((setup)) && "$REX" window new setup -s "$id" -c "$dir" --keep-open -- "$scripts/wt.sh" --actions "$dir" > /dev/null
fi

if ((select)); then
    "$REX" do session.select session_id="$id" > /dev/null 2>&1 || echo "rex_session: couldn't show the session, press Shift+Cmd+S to switch to $label" >&2
fi
echo "$id"
