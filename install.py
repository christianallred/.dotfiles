#!/usr/bin/env python3
import argparse
import json
import platform
import re
import shutil
import subprocess
import sys
from pathlib import Path

HOME = Path.home()
DOTFILES = HOME / ".dotfiles"

# Native Windows only gets the claude setup, run straight from this clone so a git pull updates it
WINDOWS = platform.system() == "Windows"

MIN_NVIM = (0, 12)

# Pieces of the setup that can be installed on their own (see --only / --skip)
COMPONENTS = {
    "zsh": "source .zshrc and .zsh_alias from ~/.zshrc",
    "nvim": "~/.config/nvim",
    "tmux": ".tmux.conf, session scripts and the Claude waiting-flag hooks",
    "lazygit": "~/.config/lazygit",
    "ghostty": "~/.config/ghostty",
    "rex": "~/.config/rex (session/worktree actions, tab keys) and the Claude status hooks for Rex",
    "claude": "statusline and ready-sound hooks in ~/.claude, and the second account folder if .zsh_secrets names one",
}

# (component, command, what uses it, brew package, apt package)
REQUIRED_TOOLS = [
    ("zsh", "zsh", "shell config", "zsh", "zsh"),
    ("zsh", "git", "everything", "git", "git"),
    ("nvim", "nvim", "editor (0.12+ for nvim-treesitter main)", "neovim", None),
    ("tmux", "tmux", "tm / ta session scripts", "tmux", "tmux"),
    ("lazygit", "lazygit", "lg alias, tmux session window", "lazygit", None),
    ("tmux", "fzf", "project and session pickers", "fzf", "fzf"),
    ("tmux", "yq", "wt post-create actions (mikefarah yq v4)", "yq", None),
    ("rex", "yq", "rex_session.sh and wt post-create actions (mikefarah yq v4)", "yq", None),
    ("rex", "fzf", "project picker when run from a shell", "fzf", "fzf"),
    ("nvim", "tree-sitter", "builds nvim-treesitter parsers", "tree-sitter-cli", None),
    ("nvim", "cc", "C compiler for treesitter parsers", None, "build-essential"),
    ("nvim", "rg", "telescope live grep", "ripgrep", "ripgrep"),
]

OPTIONAL_TOOLS = [
    ("nvim", "make", "avante.nvim build", None, "make"),
    ("zsh", "fnm", "node versions (brew install fnm, then fnm install --lts)", None, None),
    ("nvim", "npm", "mcphub.nvim build, Mason language servers (fnm install --lts)", None, None),
    ("nvim", "unzip", "Mason packages", None, "unzip"),
    ("tmux", "claude", "Claude Code, tmux session window", None, None),
    ("tmux", "spock", "tmux session window (go install github.com/tava-health/review-api/cmd/spock@latest)", None, None),
    ("ghostty", "ghostty", "terminal config", "ghostty", None),
    ("zsh", "wakeonlan", "eup alias", "wakeonlan", "wakeonlan"),
]

# Linux plays the claude ready sound with paplay; macOS uses afplay and WSL plays it on the Windows side
if platform.system() == "Linux" and "microsoft" not in platform.release().lower():
    OPTIONAL_TOOLS.append(
        ("claude", "paplay", "claude ready sound (also needs sound-theme-freedesktop)", None, "pulseaudio-utils")
    )


def nvim_too_old():
    out = subprocess.run(["nvim", "--version"], capture_output=True, text=True).stdout
    match = re.search(r"v(\d+)\.(\d+)", out)
    return match and (int(match[1]), int(match[2])) < MIN_NVIM


def describe(component, cmd, used_by, brew, apt):
    pkg = brew if platform.system() == "Darwin" else apt
    hint = ""
    if pkg:
        hint = f" (brew install {pkg})" if platform.system() == "Darwin" else f" (sudo apt install {pkg})"
    return f"  - {cmd}: {used_by}{hint}"


def rex_installed():
    return Path("/Applications/Rex.app").exists() or bool(shutil.which("rex"))


def check_tools(selected):
    # Rex replaces tmux, so a machine with Rex only needs tmux if it actually uses it
    tmux_optional = rex_installed()
    missing = [
        t for t in REQUIRED_TOOLS if t[0] in selected and not shutil.which(t[1]) and not (tmux_optional and t[1] == "tmux")
    ]
    missing_optional = [
        t
        for t in REQUIRED_TOOLS + OPTIONAL_TOOLS
        if t[0] in selected and not shutil.which(t[1]) and (t in OPTIONAL_TOOLS or (tmux_optional and t[1] == "tmux"))
    ]
    old_nvim = "nvim" in selected and shutil.which("nvim") and nvim_too_old()

    if not (missing or missing_optional or old_nvim):
        print("all tools found")
        return

    if missing:
        print("missing tools:")
        print("\n".join(describe(*t) for t in missing))
    if old_nvim:
        print(f"nvim is older than {'.'.join(map(str, MIN_NVIM))}, nvim-treesitter needs a newer version")
    if missing_optional:
        print("missing optional tools:")
        print("\n".join(describe(*t) for t in missing_optional))

    if (missing or old_nvim) and input("\ncontinue anyway? [y/N] ").strip().lower() != "y":
        sys.exit(1)
    print()

# Claude Code on Windows runs these commands in Git Bash, so ~ is the Windows home,
# but a .py or .sh file needs its interpreter named
STATUSLINE_SETTING = {
    "type": "command",
    "command": "python ~/.dotfiles/claude/statusline-command.py" if WINDOWS else "~/.claude/statusline-command.py",
}

READY_SOUND = "sh ~/.dotfiles/claude/ready-sound.sh" if WINDOWS else "~/.claude/hooks/ready-sound.sh"
TMUX_WAITING = "~/.claude/hooks/tmux-waiting.sh"
REX_STATUS = "~/.claude/hooks/rex-status.sh"
NEEDS_INPUT = "permission_prompt|elicitation_dialog"


def hook(event, command, matcher=None):
    entry = {"hooks": [{"type": "command", "command": command, "timeout": 5}]}
    if matcher:
        entry = {"matcher": matcher, **entry}
    return event, entry


# (event, hook entry) merged into ~/.claude/settings.json without touching other hooks
SOUND_HOOKS = [
    hook("Stop", f"{READY_SOUND} done"),
    hook("Notification", f"{READY_SOUND} blocked", NEEDS_INPUT),
]

REX_HOOKS = [
    hook("Stop", f"{REX_STATUS} done"),
    hook("Notification", f"{REX_STATUS} blocked permission", "permission_prompt"),
    hook("Notification", f"{REX_STATUS} blocked question", "elicitation_dialog"),
    hook("UserPromptSubmit", f"{REX_STATUS} working"),
    hook("PostToolUse", f"{REX_STATUS} working"),
    hook("SessionEnd", f"{REX_STATUS} clear"),
]

TMUX_HOOKS = [
    hook("Stop", f"{TMUX_WAITING} done"),
    hook("Notification", f"{TMUX_WAITING} blocked", NEEDS_INPUT),
    hook("UserPromptSubmit", f"{TMUX_WAITING} clear"),
    # clears the flag once a permission prompt is answered and the tool has run
    hook("PostToolUse", f"{TMUX_WAITING} clear"),
    hook("SessionEnd", f"{TMUX_WAITING} clear"),
    hook("SessionStart", f"{TMUX_WAITING} clear"),
]

# commands earlier versions of this script installed, removed from settings.json on the next run
RETIRED_HOOK_COMMANDS = [
    f"{TMUX_WAITING} set",
    f"{READY_SOUND} Glass",
    f"{READY_SOUND} Ping",
]


def source_from_rc(rc_name):
    rc = HOME / rc_name
    target = DOTFILES / rc_name

    # Migrate from the old symlink setup: appending to a symlinked rc file
    # would write into the dotfiles copy itself and make it source itself forever.
    if rc.is_symlink() and rc.resolve() == target.resolve():
        print(f"replacing {rc_name} symlink with a regular file")
        rc.unlink()

    if rc.exists() and f"dotfiles/{rc_name}" in rc.read_text():
        return

    print(f"adding dotfiles source to {rc_name}")
    with rc.open("a") as f:
        f.write(f"\n# Dotfiles\nsource {target}\n")


def link(name, src, dest):
    # is_symlink() so a broken symlink still counts as "already exists"
    if dest.exists() or dest.is_symlink():
        print(f"skipping {name} (already exists)")
        return

    print(f"linking {name}")
    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.symlink_to(src)


def merge_statusline(settings):
    if settings.get("statusLine") == STATUSLINE_SETTING:
        return False

    if "statusLine" in settings:
        print(f"replacing existing claude statusLine setting: {settings['statusLine']}")
    else:
        print("adding claude statusline setting")

    settings["statusLine"] = STATUSLINE_SETTING
    return True


def merge_hooks(settings, wanted):
    hooks = settings.setdefault("hooks", {})
    changed = False

    for event, entries in hooks.items():
        for entry in entries:
            kept = [h for h in entry.get("hooks", []) if h.get("command") not in RETIRED_HOOK_COMMANDS]
            if len(kept) != len(entry.get("hooks", [])):
                print(f"removing retired claude {event} hook")
                entry["hooks"] = kept
                changed = True
        hooks[event] = [e for e in entries if e.get("hooks")]

    for event, entry in wanted:
        command = entry["hooks"][0]["command"]
        entries = hooks.setdefault(event, [])
        if any(h.get("command") == command for e in entries for h in e.get("hooks", [])):
            continue

        print(f"adding claude {event} hook: {command}")
        entries.append(entry)
        changed = True

    return changed


def configure_claude_settings(selected):
    settings_path = HOME / ".claude" / "settings.json"

    settings = {}
    if settings_path.exists():
        try:
            settings = json.loads(settings_path.read_text() or "{}")
        except json.JSONDecodeError as e:
            print(f"skipping claude settings ({settings_path} is not valid JSON: {e})")
            return

    wanted = (
        (SOUND_HOOKS if "claude" in selected else [])
        + (TMUX_HOOKS if "tmux" in selected and not WINDOWS else [])
        + (REX_HOOKS if "rex" in selected and not WINDOWS else [])
    )

    # list, not a generator: both merges must run
    changes = [merge_hooks(settings, wanted)]
    if "claude" in selected:
        changes.append(merge_statusline(settings))
    if not any(changes):
        print("skipping claude settings (already configured)")
        return

    settings_path.parent.mkdir(parents=True, exist_ok=True)
    settings_path.write_text(json.dumps(settings, indent=2) + "\n")


def claude_alt_account():
    """Name of the second Claude account: CLAUDE_ALT_ACCOUNT in the git-ignored .zsh_secrets."""
    secrets = DOTFILES / ".zsh_secrets"
    if not secrets.exists():
        return None
    match = re.search(r"""^(?:export )?CLAUDE_ALT_ACCOUNT=["']?([\w-]+)""", secrets.read_text(), re.M)
    return match and match[1]


def link_claude_alt_account():
    """Share the settings, CLAUDE.md and skills of ~/.claude with the second account.

    Login, history, sessions and plugins stay separate.
    """
    name = claude_alt_account()
    if not name:
        return

    main_dir = HOME / ".claude"
    shared = [main_dir / "settings.json", main_dir / "CLAUDE.md"]
    if (main_dir / "skills").is_dir():
        # skills/synced belongs to the logged-in account, so it is not shared
        shared += [s for s in sorted((main_dir / "skills").iterdir()) if s.name != "synced"]

    account_dir = HOME / f".claude-{name}"
    account_dir.mkdir(mode=0o700, exist_ok=True)
    for src in shared:
        if src.exists():
            rel = src.relative_to(main_dir)
            link(f"claude-{name} {rel}", src, account_dir / rel)


def parse_args():
    parser = argparse.ArgumentParser(
        description="Link the dotfiles into place. Everything is installed unless --only or --skip say otherwise.",
        epilog="components:\n" + "\n".join(f"  {k:8} {v}" for k, v in COMPONENTS.items()),
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    parser.add_argument("--only", metavar="LIST", help="comma-separated components to install, nothing else")
    parser.add_argument("--skip", metavar="LIST", help="comma-separated components to leave alone, e.g. nvim")
    args = parser.parse_args()

    def names(value):
        chosen = [n for n in (value or "").split(",") if n]
        unknown = [n for n in chosen if n not in COMPONENTS]
        if unknown:
            parser.error(f"unknown component(s): {', '.join(unknown)} (choose from {', '.join(COMPONENTS)})")
        return chosen

    only, skip = names(args.only), names(args.skip)
    selected = set(only or COMPONENTS) - set(skip)
    if WINDOWS:
        selected &= {"claude"}
    return selected


def main():
    selected = parse_args()
    if not selected:
        print("nothing selected")
        return

    if WINDOWS:
        configure_claude_settings(selected)
        return

    check_tools(selected)

    if "zsh" in selected:
        source_from_rc(".zshrc")

    if "lazygit" in selected:
        link("lazygit/", DOTFILES / "lazygit", HOME / ".config" / "lazygit")
    if "ghostty" in selected:
        link("ghostty/", DOTFILES / "ghostty", HOME / ".config" / "ghostty")
    if "rex" in selected:
        link("rex/", DOTFILES / "rex", HOME / ".config" / "rex")
        link(
            "claude rex status hook",
            DOTFILES / "rex" / "rex-status.sh",
            HOME / ".claude" / "hooks" / "rex-status.sh",
        )
    if "nvim" in selected:
        link("nvim/", DOTFILES / "nvim", HOME / ".config" / "nvim")
    if "tmux" in selected:
        link(".tmux.conf", DOTFILES / ".tmux.conf", HOME / ".tmux.conf")
        link(
            "claude tmux waiting hook",
            DOTFILES / "claude" / "tmux-waiting.sh",
            HOME / ".claude" / "hooks" / "tmux-waiting.sh",
        )
    if "claude" in selected:
        link(
            "claude statusline",
            DOTFILES / "claude" / "statusline-command.py",
            HOME / ".claude" / "statusline-command.py",
        )
        link(
            "claude ready sound hook",
            DOTFILES / "claude" / "ready-sound.sh",
            HOME / ".claude" / "hooks" / "ready-sound.sh",
        )

    if selected & {"claude", "tmux", "rex"}:
        configure_claude_settings(selected)
    if "claude" in selected:
        link_claude_alt_account()


if __name__ == "__main__":
    sys.exit(main())
