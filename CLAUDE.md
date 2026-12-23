# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Installation

Run from anywhere (`--only a,b` / `--skip a,b` pick components: zsh, nvim, tmux, lazygit, ghostty, rex, claude; tools are tied to a component in `REQUIRED_TOOLS` / `OPTIONAL_TOOLS`):

```bash
~/.dotfiles/install.py
```

This creates symlinks from `~/.dotfiles/` to the standard config locations. It does **not** use stow or chezmoi — all linking is done by hand in `install.py`. The exception is `~/.zshrc`: the script appends a `source ~/.dotfiles/.zshrc` line to it instead, so existing contents are preserved. Bash is not configured; zsh is the only supported shell. It also merges a `statusLine` entry and the hooks in `SOUND_HOOKS` and `TMUX_HOOKS` into `~/.claude/settings.json` without touching other keys or existing hooks. Before linking anything it checks for the tools the setup depends on (`REQUIRED_TOOLS` / `OPTIONAL_TOOLS` at the top of `install.py`) and asks before continuing if required ones are missing — add new dependencies there.

On native Windows (`py install.py` in a clone at `C:\Users\<you>\.dotfiles`) it only merges the Claude settings: the status line and the ready-sound hooks run straight from the clone through Git Bash (`python ~/.dotfiles/...`, `sh ~/.dotfiles/...`), so a `git pull` updates them; no links, no tmux hooks, no tool check. `.gitattributes` keeps `.sh` and `.py` files LF there.

## Git Workflow

This is a personal repo with no PR process: commit directly to `main` and push. The branch, worktree, draft-PR and review-gate rules from the shared Tava guidance do not apply here.

## Architecture

This is a symlink-based dotfiles repo. Everything lives in `~/.dotfiles/` and gets linked into place:

| Config | Links to |
|--------|----------|
| `~/.zshrc` | sources `.zshrc` |
| `~/.config/nvim` | `nvim/` |
| `~/.config/ghostty` | `ghostty/` |
| `~/.config/rex` | `rex/` |
| `~/.config/lazygit` | `lazygit/` |
| `~/.tmux.conf` | `.tmux.conf` |
| `~/.claude/statusline-command.py` | `claude/statusline-command.py` |
| `~/.claude/hooks/ready-sound.sh` | `claude/ready-sound.sh` |
| `~/.claude/hooks/tmux-waiting.sh` | `claude/tmux-waiting.sh` |

`rex/init.lua` holds the Rex actions for projects and worktrees. They call `rex/session.lua`, `rex/sessions.lua` and `rex/rex_session.sh`, `scripts/wt.sh` and `scripts/wt_clean.sh`, which pick Rex or tmux from `REX_BLOCK` / `TMUX`. Keep both paths working.

Secrets are sourced from `~/.dotfiles/.zsh_secrets` (git-ignored, never committed). Aliases live in `.zsh_alias`.

## Neovim

Plugin manager: **lazy.nvim** (bootstrap in `nvim/lua/lazy-manager.lua`). Entry point is `nvim/init.lua`, which loads:
- `lua/options.lua` — vim options
- `lua/remap.lua` — keybindings
- `lua/autocmd/lsp-attach.lua` — LSP on-attach behavior
- `lua/lazy-manager.lua` — plugin management
- `lua/lsp.lua` — LSP server setup

Plugin configs are in `nvim/lua/plugins/`. LSP server configs are in `nvim/lsp/` — add a new server by creating `<servername>.lua` there.

Formatter: **stylua** (configured in `nvim/stylua.toml` — space indents, width 2).

AI integrations: **avante.nvim** (provider and model set in `nvim/lua/plugins/ai/avante.lua`) and **mcphub.nvim** (MCP support via npm).

## Claude Statusline

`claude/statusline-command.py` is a custom Python script that formats Claude session info for the terminal statusline. It displays the logged-in account's email (read from `oauthAccount` in `~/.claude.json`, or in `$CLAUDE_CONFIG_DIR` when set; undocumented, may change), model, effort level (`effort.level`, left out when the model has none), directory, git branch/status, context %, cost, duration, and rate limits with color coding. The 5-hour reset time uses the machine's zone, except where that zone is UTC (the headless server), where it shows `America/Denver`; `STATUSLINE_TZ` overrides both. The machine badge and a green `📡 RC` badge (shown while remote control is on) sit at the right end of the first line: the script pads to the width in `COLUMNS` (tmux pane width as fallback) less 4 columns, since Claude Code indents the status line 2 and keeps 2 free; without a width they follow the text. The account badge leads the first line, before the model. It shows the email in a color hashed from it, unless `CLAUDE_ACCOUNT_BADGES` (exported from `.zsh_secrets`, one `email name [color]` per line, color a hex `#rrggbb` (black text when light), a name from `NAMED_COLORS` or a 256-color number) gives that email a name and color; never put an email in a tracked file. The RC badge appears while remote control is on: the status line input has no field for it, so the script finds this session's `sessions/<pid>.json` in the config folder (`~/.claude` or `$CLAUDE_CONFIG_DIR`) by `sessionId` and checks for a `bridgeSessionId` (undocumented, may change).

## Claude Accounts

Plain `claude` uses `~/.claude` and whatever login that computer has. A second account is optional and set in the git-ignored `.zsh_secrets`: `CLAUDE_ALT_ACCOUNT` (its name) and `CLAUDE_ALT_PROJECTS` (folder names in `~/code`, one per line in a zsh array). This repo is public, so never write the account's name or its projects in a tracked file.

With those set, `.zsh_alias` defines `claude-<name>`, which sets `CLAUDE_CONFIG_DIR` to `~/.claude-<name>` for its own login, history, sessions, plugins and user MCP servers, and a `claude` function that opens that account inside the listed projects (worktrees included) and the normal one elsewhere; `command claude` skips it. The tmux and Rex session scripts type `claude` into an interactive shell, so they follow the same rule; non-interactive scripts don't. `install.py` (`claude` component, not on Windows) creates the folder and links `settings.json`, `CLAUDE.md` and each skill except `skills/synced` from `~/.claude`, so a settings change in one account applies to both.

## Claude Ready Sound

`claude/ready-sound.sh done|blocked` plays a sound in the background and does nothing when no player is available. The `Stop` hook plays `done` when Claude finishes a turn; the `Notification` hook plays `blocked` for permission prompts and elicitation dialogs. macOS uses `afplay` (Glass / Ping). WSL plays `C:\Windows\Media` sounds through `powershell.exe` (Windows Notify System Generic / Windows Ding), since WSLg audio is unreliable. Linux uses `paplay` (or `pw-play`, `canberra-gtk-play`) with the freedesktop `complete` / `message` sounds.

## Claude Waiting Flag in tmux

`claude/tmux-waiting.sh blocked|done|clear` sets or unsets the `@claude_waiting` option on the tmux session that owns `$TMUX_PANE`, and does nothing outside tmux. The `Notification` hook sets `blocked`; the `Stop` hook sets `done`; `UserPromptSubmit`, `PostToolUse`, `SessionStart` and `SessionEnd` clear it. `.tmux.conf` reads it in the `prefix + s` session list and in `status-right` and binds `prefix + u` / `prefix + U` to clear the flag for the current session / every session. The script also records when each session started waiting (`@claude_waiting_since`) and which pane (`@claude_waiting_pane`), keeping that place in line until the flag clears; `prefix + a` runs `claude/tmux-next-ready.sh` to jump to the longest-waiting pane outside the current session.
