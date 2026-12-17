# my dotfiles

To install, run `~/.dotfiles/install.py`

Everything is installed by default. If you already have your own setup for part of it (say, your own nvim config), pick what you want:

```bash
~/.dotfiles/install.py --skip nvim              # everything except nvim
~/.dotfiles/install.py --only tmux,zsh          # just these
~/.dotfiles/install.py --help                   # lists the components
```

Components are `zsh`, `nvim`, `tmux`, `lazygit`, `ghostty`, `rex` and `claude`. The tool check only covers the components you picked, and existing files at a link target are never overwritten. A missing `tmux` is only a warning when Rex is installed. `tmux` installs `.tmux.conf` and the Claude waiting-flag hook, `rex` installs `~/.config/rex` and the Claude status hooks for Rex, and `claude` installs the statusline and ready-sound hooks. The shell commands below come from `zsh`.

## Sessions

One session per project or worktree, in tmux (in Ghostty) or in [Rex](https://www.superlogical.com/rex/docs). Every session has the same four tabs (tmux calls them windows), all rooted in the project dir:

| Tab | Runs |
|-----|------|
| `claude` | `claude` |
| `nvim` | `nvim .` |
| `lazygit` | `lg` |
| `terminal` | a plain shell |

Each tool runs in a shell, so quitting it leaves a prompt instead of closing the tab. A new worktree in Rex also gets a `setup` tab.

The session name is the project path with `$HOME/` stripped (`:`, `.` and `?` become `_`), so `~/code/feather` is `code/feather` and a worktree is `code/worktrees/feather/my-branch`. tmux also ensures a `0-spock` session (spock, plus a `dotfiles` shell window); the `0-` prefix sorts it first in the session list. Rex doesn't.

## Hotkeys

The same keys work in both. In Rex they are Rex key bindings (`rex/init.lua`). In tmux they arrive through Ghostty, which sends each `Cmd-Shift-<letter>` as `Alt-Shift-<letter>` (`ghostty/config.ghostty`), and tmux binds that (`.tmux.conf`). Reload Ghostty (`Cmd-Shift-,`) after changing its config.

| Key | Does | tmux prefix version |
|-----|------|---------------------|
| `Cmd-1`…`Cmd-9` | Go to tab 1–9 (tmux: 1–8) | |
| `Cmd-Shift-S` | Switch session. Shows each session's Claude status (🔴 blocked, 🟡 done) and its tab count | `prefix s` |
| `Cmd-Shift-F` | New session from a `~/code` project, or switch to it if it exists | `prefix f` |
| `Cmd-Shift-H` | New session for the focused pane's directory | `prefix H` |
| `Cmd-Shift-A` | Jump to the session that has waited longest on Claude (done or blocked), skipping the current one | `prefix a` |
| `Cmd-Shift-K` | New worktree: pick a repo, name it, open its session | `prefix N` |
| `Cmd-Shift-R` | Remove worktrees (mark several, uncommitted changes ask first), killing their sessions | `prefix D` |
| `Cmd-Shift-J` | Heal the session: add back any missing claude, nvim, lazygit and terminal tabs | `prefix J` |
| `Cmd-Shift-E` | Close sessions: mark several, confirm, kill | `prefix E` |

The prefix is `Ctrl-Space`. The prefix versions are for tmux inside a Rex tab or over ssh, where Rex takes the Cmd keys or they never arrive. tmux also has `prefix u` / `prefix U` to clear the Claude flag for this session / every session, and `prefix r` to reload `.tmux.conf`. Rex's own defaults cover splits and panes (`Cmd-D` split right, `Shift-Cmd-D` split down), and `Cmd-K` is unbound there so the switcher is only on `Cmd-Shift-S`. tmux has no splits bound.

## Shell commands

Defined in `.zsh_alias`. `tm`, `tmx`, `ta`, `wt` and `wtc` use Rex when `REX_BLOCK` is set and you're not inside tmux, and tmux otherwise.

| Command | Does |
|---------|------|
| `p` | fzf-pick a project and `cd` to it. No tmux or Rex involved |
| `tm` | Pick a project, then open or switch to its session |
| `tmx` | Same, for the current directory (no picker) |
| `ta` | fzf-pick an existing session and attach |
| `wt` | Pick a repo, create a worktree, run its setup, open its session |
| `wtc` | Pick worktrees to remove |
| `dot` | `cd ~/.dotfiles` |

In Rex, `tm`, `tmx`, `ta` and `wt` only jump into the session if Remote Control is on (Rex Settings > General). Without it they create the session and tell you to press `Cmd-Shift-S`.

## How the scripts work

**`scripts/pick_project.sh`** is the picker everything shares. It lists the directories directly under `~/code` plus the worktrees at `~/code/worktrees/<repo>/<branch>`, shows them in fzf with `$HOME` shortened to `~`, and prints the absolute path of the choice. It exits non-zero if you cancel. `--repos` lists only main checkouts (directories whose `.git` is a directory), which is how `wt` tells repos from worktrees, and `--list` prints the candidates instead of opening fzf. `p` is a shell function and not a script because only the shell itself can `cd`.

**Creating a session.** `scripts/tmux_session.sh [dir]` (tmux) and `rex/rex_session.sh [--setup] [--select] [dir]` (Rex) take the dir as an argument or run the picker. Each finds the session for the dir or creates it with the four tabs, then switches to it. Running either twice for the same dir just switches. `rex_session.sh --heal SESSION DIR` and `scripts/tmux_heal.sh` add back missing tabs.

**`scripts/wt.sh`** (`wt`, `Cmd-Shift-K`):

1. Pick a repo with `pick_project.sh --repos` and type a worktree name, which is also the branch name.
2. Fetch the repo's default branch and run `git worktree add -b <name> ~/code/worktrees/<repo>/<name> origin/<default>`.
3. Run the repo's post-create commands from `scripts/wt.yml` inside the new worktree (copy `.env`, `nvm use`, `pnpm install`). The file is keyed by repo dir name and each entry is a list of commands. They run in order, `$SRC`, `$WT`, `$REPO` and `$BRANCH` are set, and the first failure stops the run. A repo with no entry gets no setup.
4. Open the worktree's session. In tmux the setup runs first and a failure skips the session. In Rex the session opens first and the setup runs in its `setup` tab.

`wt.sh --create SRC BRANCH` and `--actions WT_PATH` are the two halves, which the Rex action uses. To add setup for another repo, add a key to `wt.yml`.

**`scripts/wt_clean.sh`** (`wtc`, `Cmd-Shift-R`) lists the worktrees of every repo in `~/code`, and `--list` and `--remove PATH MAIN [--force]` do the same non-interactively for the Rex picker. In tmux, mark several with TAB; the preview shows each one's status and recent log, and worktrees with uncommitted changes ask for confirmation first. The removal runs in the background in the tmux server, and the result shows in the status bar for 5 seconds. Either way it kills the tmux and Rex sessions opened in those worktrees, runs `git worktree remove`, and prunes empty parent dirs. Failures are logged to `/tmp/wt_clean.log`. If you're in a session that is being removed, tmux moves you to your previous session first.

**`scripts/tmux_close.sh`** is the tmux session closer behind `Cmd-Shift-E`. In Rex the closer is an action in `rex/init.lua`, which calls `rex/rex_kill.sh`.

## Claude status

Claude Code hooks, installed by `install.py`, report when Claude is blocked or done:

- **tmux:** `claude/tmux-waiting.sh` sets `@claude_waiting` (`blocked` in red, `done` in yellow, cleared when you reply) on the tmux session that owns `$TMUX_PANE`, plus `@claude_waiting_since` and `@claude_waiting_pane`. Flagged sessions show in `status-right` and the session list. `Cmd-Shift-A` runs `claude/tmux-next-ready.sh`, which switches to the pane with the oldest `@claude_waiting_since` outside the current session.
- **Rex:** `rex/rex-status.sh` sends the state to Rex with the Program Status Protocol (OSC 7501), and Rex shows it in the switcher and on the tab. `rex/rex_sessions.sh` and `rex/rex_next.sh` read it for the switcher and `Cmd-Shift-A`.

Each script does nothing in the other's environment. Sound notifications are separate; see `claude/ready-sound.sh`.

## Rex

`rex/init.lua` is linked to `~/.config/rex` and holds the key bindings and the project, worktree, switcher, heal and close actions. They run the scripts in `rex/` and `scripts/` through a login zsh.

On a remote Linux server, install the Rex server there with `rex server install ssh://HOST`. The actions in `init.lua` run on the Mac, so use `tm` and `wt` from a shell tab on the server for server projects. The Ubuntu server currently stays on tmux.
