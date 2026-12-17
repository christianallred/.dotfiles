# my dotfiles

Install with `~/.dotfiles/install.py`. It installs everything; pick parts with `--only a,b` or `--skip a`, for example `--skip nvim` if you have your own editor setup. `--help` lists the components: `zsh`, `nvim`, `tmux`, `lazygit`, `ghostty`, `rex`, `claude`.

## How we work

One session per project or worktree, in [Rex](https://www.superlogical.com/rex/docs) or in tmux under Ghostty. The two behave the same.

Every session has four tabs, rooted in the project dir: `claude`, `nvim`, `lazygit`, `terminal`. Quitting a tool leaves a shell, so a tab never closes by accident. Sessions are named after the path (`code/feather`, `code/worktrees/feather/my-branch`).

Work on a branch happens in a worktree under `~/code/worktrees/<repo>/<branch>`. A new worktree runs the repo's setup from `scripts/wt.yml` (copy `.env`, `pnpm install`), and removing one also kills its session.

Claude tells us when it needs us. A red dot means blocked on a permission or question, a yellow dot means done and waiting for a reply. The dots show in the session switcher, and one key jumps to whichever session has waited longest.

## Hotkeys

The same keys work in both. Rex binds them itself (`rex/init.lua`). For tmux, Ghostty sends each `Cmd-Shift-<letter>` as `Alt-Shift-<letter>` (`ghostty/config.ghostty`) and tmux binds that (`.tmux.conf`). The tmux prefix is `Ctrl-Space`; use the prefix version inside a Rex tab or over ssh, where the Cmd keys don't reach tmux.

| Key | Does | tmux prefix |
|-----|------|-------------|
| `Cmd-1`…`Cmd-9` | Go to tab 1–9 (tmux: 1–8) | |
| `Cmd-Shift-S` | Switch session, with tab counts and Claude dots | `s` |
| `Cmd-Shift-F` | New session from a `~/code` project | `f` |
| `Cmd-Shift-H` | New session for the focused pane's directory | `H` |
| `Cmd-Shift-A` | Jump to the session that has waited longest on Claude | `a` |
| `Cmd-Shift-K` | New worktree | `N` |
| `Cmd-Shift-R` | Remove worktrees (mark several) | `D` |
| `Cmd-Shift-J` | Heal the session: restore missing tabs | `J` |
| `Cmd-Shift-E` | Close sessions (mark several) | `E` |

Only in tmux: `prefix u` / `U` clear the Claude flag, `prefix r` reloads the config. Only in Rex: its own splits (`Cmd-D`, `Shift-Cmd-D`). We don't use splits.

## Shell commands

From `.zsh_alias`. In Rex they open Rex sessions, in tmux tmux ones.

| Command | Does |
|---------|------|
| `p` | Pick a project and `cd` to it |
| `tm` / `tmx` | Open a session from a picked project / the current dir |
| `ta` | Pick an existing session |
| `wt` / `wtc` | New worktree / remove worktrees |
| `dot` | `cd ~/.dotfiles` |

In Rex, `tm`, `tmx`, `ta` and `wt` only jump into the new session if Remote Control is on (Rex Settings > General). Otherwise they create it and you press `Cmd-Shift-S`.

## Where things live

- `rex/`: the Rex config (`init.lua`, linked to `~/.config/rex`) and its scripts.
- `scripts/`: the tmux scripts and the worktree scripts both setups share (`wt.sh`, `wt_clean.sh`, `pick_project.sh`).
- `claude/`: the statusline, the ready sound, and the tmux Claude-status hooks. Rex's status hook is `rex/rex-status.sh`.

Each script has a header comment saying what it does and how to call it. The Ubuntu server stays on tmux. To run Rex there, install its server with `rex server install ssh://HOST`; the actions in `init.lua` run on the Mac, so use `tm` and `wt` from a shell tab on the server.
