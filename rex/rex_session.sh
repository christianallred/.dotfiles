#!/usr/bin/env bash

# Open or create the Rex session for a project/worktree dir and print its session ID.
# A new session gets four tabs: claude, nvim, lazygit, terminal. Each tab is a plain shell that
# the tool is typed into, as with tmux, so Rex sees the tool as the foreground program and a tool
# that exits leaves a prompt instead of closing its tab.
# --setup adds a focused "setup" tab that runs wt.sh --actions (for a new worktree).
# --select shows the session in the Rex app (needs Remote Control); without a dir, pick one first.
# --heal SESSION DIR adds whichever of the four tabs the session is missing and prints nothing.

scripts=~/.dotfiles/scripts
rex_dir=~/.dotfiles/rex
# shellcheck source=/dev/null
source "$rex_dir/rex_bin.sh"

tabs=(claude nvim lazygit terminal)
command_for() {
    case $1 in
        claude) echo claude ;;
        nvim) echo "nvim ." ;;
        lazygit) echo lg ;;
    esac
}

# Type a command into a tab's shell: start_in SESSION BLOCK COMMAND
start_in() {
    [[ -n $3 ]] || return 0
    "$REX" send -s "$1" -b "$2" "$3" > /dev/null
    "$REX" send-key -s "$1" -b "$2" enter > /dev/null
}

# Add a tab for a tool, at position INDEX when given: add_tab SESSION DIR TAB [INDEX]
add_tab() {
    local created block
    created=$("$REX" window new "$3" -s "$1" -c "$2" --focus=false --json) || return 1
    block=$(yq -p=json '.block_ids[0]' <<< "$created")
    start_in "$1" "$block" "$(command_for "$3")"
    [[ -z $4 ]] || "$REX" window move "$(yq -p=json '.window_id' <<< "$created")" -s "$1" --index "$4" > /dev/null
}

if [[ $1 == --heal ]]; then
    session=$2
    dir=$3
    existing=$("$REX" session inspect "$session" --json | yq -p=json '.windows[].label')
    for i in "${!tabs[@]}"; do
        grep -qxF "${tabs[i]}" <<< "$existing" || add_tab "$session" "$dir" "${tabs[i]}" $((i + 1))
    done
    exit
fi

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
    created=$("$REX" new "$label" -c "$dir" --window claude --json) || exit 1
    id=$(yq -p=json '.session_id' <<< "$created")
    start_in "$id" "$(yq -p=json '.initial_windows[0].block_ids[0]' <<< "$created")" "$(command_for claude)"
    for tab in nvim lazygit terminal; do
        add_tab "$id" "$dir" "$tab"
    done
    ((setup)) && "$REX" window new setup -s "$id" -c "$dir" --keep-open -- "$scripts/wt.sh" --actions "$dir" > /dev/null
fi

if ((select)); then
    "$REX" do session.select session_id="$id" > /dev/null 2>&1 || echo "rex_session: couldn't show the session, press Shift+Cmd+S to switch to $label" >&2
fi
echo "$id"
