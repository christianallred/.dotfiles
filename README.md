# my dotfiles

To install, run `~/.dotfiles/install.py`

Everything is installed by default. If you already have your own setup for part of it (say, your own nvim config), pick what you want:

```bash
~/.dotfiles/install.py --skip nvim              # everything except nvim
~/.dotfiles/install.py --only tmux,zsh          # just these
~/.dotfiles/install.py --help                   # lists the components
```

Components are `zsh`, `nvim`, `tmux`, `lazygit`, `ghostty`, `rex` and `claude`. The tool check only covers the components you picked, and existing files at a link target are never overwritten. `tmux` also installs the Claude waiting-flag hooks, and `claude` installs the statusline and ready-sound hooks. The tmux workflow below needs `zsh` for its aliases (`p`, `tm`, `wt`) but the `prefix` bindings work without it.

## tmux workflow

One tmux session per project or worktree. The prefix is `Ctrl-Space`. Config is `.tmux.conf`; the scripts behind it are in `scripts/` and `claude/`.

### Layout of a session

`scripts/tmux_session.sh` creates every session with four windows, all rooted in the project dir:

| Window | Runs |
|--------|------|
| `claude` | `claude` |
| `nvim` | `nvim .` |
| `lazygit` | `lg` |
| `terminal` | a plain shell |

The session name is the project path with `$HOME/` stripped (`:`, `.` and `?` become `_`), so `~/code/feather` is `code/feather` and a worktree is `code/worktrees/feather/my-branch`. A `0-spock` session (spock, plus a `dotfiles` shell window) is also ensured on every run; the `0-` prefix sorts it first in the session list.

### Keys

| Key | Does |
|-----|------|
| `prefix f` | Project picker popup: create or switch to a project's session |
| `prefix N` | New worktree popup (`wt`) |
| `prefix D` | Remove worktrees popup (`wtc`) |
| `prefix s` | Session list, with Claude status dots |
| `prefix a` | Jump to the Claude pane that has waited longest (skips the current session) |
| `prefix u` / `prefix U` | Clear the Claude flag for this session / every session |
| `prefix r` | Reload `.tmux.conf` |
| `Cmd-1`…`Cmd-8` | Jump to window 1–8 (Ghostty sends `M-<digit>`) |
| `Cmd-Shift-S` / `F` / `A` / `K` / `R` | Same as `prefix s` / `f` / `a` / `N` / `D`, so tmux in Ghostty uses the Rex keys (Ghostty sends `M-S`, `M-F`, `M-A`, `M-K`, `M-R`). The prefix keys stay for tmux inside a Rex tab, where Rex takes the Cmd keys. |
| `Cmd-Shift-H` / `prefix H` | New session for this pane's directory, with the four default windows (`tmux_session.sh`) |
| `Cmd-Shift-J` / `prefix J` | Heal the session: add back missing claude, nvim, lazygit and terminal windows (`scripts/tmux_heal.sh`) |
| `Cmd-Shift-E` / `prefix E` | Close sessions: mark several, confirm, kill (`scripts/tmux_close.sh`) |

### Shell commands

Defined in `.zsh_alias`.

| Command | Does |
|---------|------|
| `p` | fzf-pick a project and `cd` to it. No tmux involved |
| `tm` | Pick a project, then open or switch to its session |
| `tmx` | Same, for the current directory (no picker) |
| `ta` | fzf-pick an existing tmux session and attach |
| `wt` | Pick a repo, create a worktree, run its setup, open it in tmux |
| `wtc` | Pick worktrees to remove (also `prefix D`) |
| `dot` | `cd ~/.dotfiles` |

### How the scripts work

**`scripts/pick_project.sh`** is the picker everything else shares. It lists the directories directly under `~/code` plus the worktrees at `~/code/worktrees/<repo>/<branch>`, shows them in fzf with `$HOME` shortened to `~`, and prints the absolute path of the choice. It exits non-zero if you cancel. `--repos` lists only main checkouts (directories whose `.git` is a directory), which is how `wt` tells repos from worktrees. `p` is a shell function and not a script because only the shell itself can `cd`.

**`scripts/tmux_session.sh [dir]`** takes the dir as an argument or, with none, runs the picker. It creates the session detached if it doesn't exist and builds the four windows. Then it attaches (outside tmux) or `switch-client`s (inside). Running it twice for the same dir just switches to the existing session.

**`scripts/wt.sh`** (`wt`, `prefix N`):

1. Pick a repo with `pick_project.sh --repos` and type a worktree name, which is also the branch name.
2. Fetch the repo's default branch and run `git worktree add -b <name> ~/code/worktrees/<repo>/<name> origin/<default>`.
3. Run the repo's post-create commands from `scripts/wt.yml` inside the new worktree (copy `.env`, `nvm use`, `pnpm install`). The file is keyed by repo dir name and each entry is a list of commands. They run in order, `$SRC`, `$WT`, `$REPO` and `$BRANCH` are set, and the first failure stops the run and skips tmux. A repo with no entry gets no setup.
4. Hand off to `tmux_session.sh` for the new worktree.

To add setup for another repo, add a key to `wt.yml`.

**`scripts/wt_clean.sh`** (`wtc`, `prefix D`) lists the worktrees of every repo in `~/code`. Mark several with TAB; the preview shows each one's status and recent log. Worktrees with uncommitted changes ask for confirmation first. The removal runs in the background in the tmux server: it kills the tmux sessions opened in those worktrees, runs `git worktree remove`, and prunes empty parent dirs. The result shows in the status bar for 5 seconds, and failures are logged to `/tmp/wt_clean.log`. If you're sitting in a session that's being removed, you're moved to your previous session first.

### Claude status in the status bar

Claude Code hooks (installed by `install.py`) call `claude/tmux-waiting.sh` to mark which sessions need attention:

- `blocked` (red dot): Claude is waiting on a permission prompt or question.
- `done` (yellow dot): Claude finished a turn and you haven't replied.
- `clear`: you sent a prompt, or the session started or ended.

The script sets `@claude_waiting` on the tmux session that owns `$TMUX_PANE`, plus `@claude_waiting_since` and `@claude_waiting_pane`, which record when the session started waiting and which pane. Flagged sessions show in `status-right` and in the `prefix s` list. `prefix a` runs `claude/tmux-next-ready.sh`, which switches to the pane with the oldest `@claude_waiting_since` outside the current session. Outside tmux the script does nothing. Sound notifications are separate; see `claude/ready-sound.sh`.

## Rex

[Rex](https://www.superlogical.com/rex/docs) can replace tmux. The tmux setup above still works as before in Ghostty or anywhere else; `install.py --only rex` adds the Rex side. Sessions are projects or worktrees, tabs are their tools, as in tmux.

| Key | Does |
|-----|------|
| `Cmd-1`…`Cmd-9` | Go to tab 1–9 (claude, nvim, lazygit, terminal, setup) |
| `Shift-Cmd-S` | Switch session: our own list with each session's tab count and Claude status (🔴 blocked, 🟡 done, shown as a dot) |
| `Shift-Cmd-E` | Close sessions: mark several with the list, confirm, and Rex kills them and everything running in them |
| `Shift-Cmd-J` | Heal the session: add back whichever of the claude, nvim, lazygit and terminal tabs are missing, in order |
| `Shift-Cmd-H` | New session here: open the session for the focused pane's directory, with the four default tabs |
| `Shift-Cmd-F` | New session from a `~/code` project (opens it if it already exists) |
| `Shift-Cmd-A` | Jump to the session that has waited longest on Claude (done or blocked), like tmux's `prefix a` |
| `Shift-Cmd-K` | New worktree: pick a repo, name it, open its session with a `setup` tab running the `wt.yml` actions |
| `Shift-Cmd-R` | Remove worktrees, killing their sessions |

Rex's own defaults cover splits and panes (`Cmd-D` split right, `Shift-Cmd-D` split down). These actions live in `rex/init.lua` (linked to `~/.config/rex`) and call the same scripts as the tmux flow:

- `rex/rex_session.sh [--setup] [--select] [dir]` (or `--heal SESSION DIR`) finds the session whose label is the project path with `$HOME/` stripped, or creates it with `rex new` and `rex window new`, and prints its session ID.
- `scripts/wt.sh --create SRC BRANCH` and `--actions WT_PATH` split worktree creation from the `wt.yml` setup, so the setup runs visibly in a Rex tab. Without a flag it behaves as before; inside Rex (`REX_BLOCK` set, not in tmux) it ends by opening a Rex session instead of a tmux one.
- `rex/rex_next.sh [current session id]` prints the session and tab with the oldest done or blocked status.
- `scripts/wt_clean.sh --list` and `--remove PATH MAIN [--force]` do the removing for the Rex picker and also kill the Rex session.
- `scripts/pick_project.sh --list` prints the candidates instead of opening fzf.
- The `tm`, `tmx`, `ta`, `wt` and `wtc` shell commands pick the Rex or the tmux flow from the environment. `tm` picks a project, `tmx` opens a session for the current directory, `ta` picks an existing session (`rex/rex_attach.sh`, backed by `rex/rex_sessions.sh`). Jumping into the session from a shell needs Remote Control turned on in Rex Settings > General; without it they create the session and tell you to press `Shift-Cmd-S`.

Claude's state shows in Rex through the Program Status Protocol: `rex/rex-status.sh`, run by Claude Code hooks that `install.py --only rex` adds, marks the session in the switcher and the tab as working, blocked or done. It does nothing outside Rex or inside tmux, where `tmux-waiting.sh` does the job.

On a remote Linux server, install the Rex server there with `rex server install ssh://HOST`. The tab and session actions in `init.lua` run on the Mac, so use `tm` and `wt` from a shell tab on the server for server projects.
