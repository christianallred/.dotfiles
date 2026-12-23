#!/usr/bin/env python3
import sys
import json
import os
import platform
import re
import unicodedata
import zlib
import socket
import subprocess
from datetime import datetime
from pathlib import Path

# Windows pipes default to cp1252, which can't print the bar or the emoji
sys.stdout.reconfigure(encoding="utf-8")

data = json.load(sys.stdin)

model = data.get("model", {}).get("display_name", "")
# Absent when the model has no effort setting
effort = (data.get("effort") or {}).get("level") or ""
workspace = data.get("workspace", {})
cwd = workspace.get("current_dir") or data.get("cwd", "")
cost = data.get("cost", {}).get("total_cost_usd", 0) or 0
duration_ms = data.get("cost", {}).get("total_duration_ms", 0) or 0
used_pct_raw = data.get("context_window", {}).get("used_percentage") or 0
pct = int(float(used_pct_raw))

CYAN   = "\033[36m"
GREEN  = "\033[32m"
YELLOW = "\033[33m"
RED    = "\033[31m"
RESET  = "\033[0m"

# Rounded ends: powerline half circles drawn in the box's color on the terminal background
# (needs a Nerd Font, or a terminal that draws powerline glyphs itself: Windows Terminal, Ghostty)
L_CAP, R_CAP = "", ""


# A color is a 256-color number or an (r, g, b) tuple for 24-bit color
def color_code(c):
    return f"2;{c[0]};{c[1]};{c[2]}" if isinstance(c, tuple) else f"5;{c}"


def fg(c):
    return f"\033[38;{color_code(c)}m"


def bg(c):
    return f"\033[48;{color_code(c)}m"


# Right-aligning: Claude Code passes the window width in COLUMNS; inside tmux the
# pane width is the fallback. Without either, the badges just follow the text.
ANSI = re.compile(r"\033\[[0-9;]*m")


def display_width(text):
    width = 0
    for ch in ANSI.sub("", text):
        if ch == "\ufe0f":
            width += 1  # emoji presentation: the previous symbol takes two columns
        elif unicodedata.combining(ch) or ch == "\u200d":
            continue
        elif unicodedata.east_asian_width(ch) in ("W", "F"):
            width += 2
        else:
            width += 1
    return width


def terminal_width():
    cols = os.environ.get("COLUMNS", "")
    if cols.isdigit():
        return int(cols)
    pane = os.environ.get("TMUX_PANE")
    if pane:
        try:
            out = subprocess.run(["tmux", "display", "-p", "-t", pane, "#{pane_width}"],
                                 capture_output=True, text=True, timeout=1).stdout.strip()
            if out.isdigit():
                return int(out)
        except Exception:
            pass
    return 0


RIGHT_MARGIN = 4  # Claude Code indents the status line 2 columns and keeps 2 free at the right


def right_align(left, right):
    gap = terminal_width() - RIGHT_MARGIN - display_width(left) - display_width(right)
    return f"{left}{' ' * max(gap, 1)}{right}"


def pill(text, text_color, box_color):
    return f"{fg(box_color)}{L_CAP}\033[1m{fg(text_color)}{bg(box_color)}{text}{RESET}{fg(box_color)}{R_CAP}{RESET}"


# Machine badge: hostname and OS in a box colored per OS, so sessions on
# different machines (Windows and its WSL share a hostname) can't be mixed up
# (text color, box color) in the 256-color palette
OS_BADGE = {
    "windows": (15, 25),   # white on blue
    "wsl":     (15, 127),  # white on magenta
    "linux":   (0, 178),   # black on yellow
    "macos":   (0, 250),   # black on light grey
}
system = platform.system()
if system == "Windows":
    os_name = "windows"
elif system == "Darwin":
    os_name = "macos"
elif "microsoft" in platform.release().lower():
    os_name = "wsl"
else:
    os_name = system.lower()
host = socket.gethostname().split(".")[0]
machine = pill(f"{host} · {os_name}", *OS_BADGE.get(os_name, OS_BADGE["linux"]))

# Remote control badge: the status line input has no remote control field, but
# while it is on, this session's sessions/<pid>.json in the config folder carries a
# bridgeSessionId (undocumented, so this may break in a future version)
rc = ""
sid = data.get("session_id")
claude_dir = Path(os.environ.get("CLAUDE_CONFIG_DIR") or Path.home() / ".claude")
for f in (claude_dir / "sessions").glob("*.json"):
    try:
        # utf-8: Windows reads cp1252 by default and fails on emoji in session names
        info = json.loads(f.read_text(encoding="utf-8"))
    except Exception:
        continue
    if info.get("sessionId") == sid:
        if info.get("bridgeSessionId"):
            rc = " " + pill("📡 RC", 15, 28)  # white on green
        break

# Account badge: the status line input has no account field, but Claude Code keeps
# the logged-in account in .claude.json (undocumented, so this may break).
# CLAUDE_ACCOUNT_BADGES (exported from the git-ignored .zsh_secrets) can give an
# account a name and a color, one "email name [color]" per line; the color is a
# hex #rrggbb (black text on light ones), a name from NAMED_COLORS or a 256-color
# number. Without an entry the badge shows the email, in a color picked from it,
# so each account keeps its own everywhere.
ACCOUNT_COLORS = [25, 90, 130, 23, 125, 58]  # dark boxes, white text
NAMED_COLORS = {"blue": 25, "purple": 90, "orange": 130, "teal": 23,
                "magenta": 125, "olive": 58, "green": 28, "red": 160, "grey": 240}
config_dir = Path(os.environ.get("CLAUDE_CONFIG_DIR") or Path.home())
try:
    info = json.loads((config_dir / ".claude.json").read_text(encoding="utf-8"))
    email = (info.get("oauthAccount") or {}).get("emailAddress") or ""
except Exception:
    email = ""


def account_badge(email):
    label, text, color = email, 15, ACCOUNT_COLORS[zlib.crc32(email.encode()) % len(ACCOUNT_COLORS)]
    for line in os.environ.get("CLAUDE_ACCOUNT_BADGES", "").splitlines():
        fields = line.split()
        if len(fields) >= 2 and fields[0].lower() == email.lower():
            label = fields[1]
            if len(fields) >= 3:
                c = fields[2].lower()
                if re.fullmatch(r"#[0-9a-f]{6}", c):
                    color = tuple(int(c[i:i + 2], 16) for i in (1, 3, 5))
                    if 0.299 * color[0] + 0.587 * color[1] + 0.114 * color[2] > 150:
                        text = 0
                elif c in NAMED_COLORS:
                    color = NAMED_COLORS[c]
                elif c.isdigit() and int(c) < 256:
                    color = int(c)
            break
    return pill(label, text, color)


if email:
    account = account_badge(email)
else:
    account = pill("account unknown", 15, 160)
# These take the place of the login, so the email alone would mislead
if os.environ.get("ANTHROPIC_API_KEY") or os.environ.get("ANTHROPIC_AUTH_TOKEN"):
    account += " " + pill("API key set", 15, 160)

# Context bar: a rounded track, filled in green / yellow / red by context usage
if pct >= 90:
    fill = 160
elif pct >= 70:
    fill = 178
else:
    fill = 34
TRACK = 238

filled = min(pct // 10, 10)
empty = 10 - filled
left = fill if filled else TRACK
right = fill if not empty else TRACK
bar = (f"{fg(left)}{L_CAP}{bg(fill)}{' ' * filled}{bg(TRACK)}{' ' * empty}"
       f"{RESET}{fg(right)}{R_CAP}{RESET}")

mins = duration_ms // 60000
secs = (duration_ms % 60000) // 1000

compactions = 0
transcript = data.get("transcript_path")
if transcript:
    try:
        with open(transcript, errors="ignore") as f:
            compactions = sum(1 for line in f if '"subtype":"compact_boundary"' in line)
    except OSError:
        pass

dir_name = Path(cwd).name if cwd else ""

# Git info
branch = ""
git_status = ""
try:
    result = subprocess.run(
        ["git", "-C", cwd, "-c", "core.hooksPath=/dev/null", "branch", "--show-current"],
        capture_output=True, text=True
    )
    if result.returncode == 0:
        branch = result.stdout.strip()

    staged = subprocess.run(
        ["git", "-C", cwd, "-c", "core.hooksPath=/dev/null", "diff", "--cached", "--numstat"],
        capture_output=True, text=True
    )
    modified = subprocess.run(
        ["git", "-C", cwd, "-c", "core.hooksPath=/dev/null", "diff", "--numstat"],
        capture_output=True, text=True
    )
    staged_count = len([l for l in staged.stdout.strip().splitlines() if l])
    modified_count = len([l for l in modified.stdout.strip().splitlines() if l])

    if staged_count > 0:
        git_status += f"{GREEN}+{staged_count}{RESET}"
    if modified_count > 0:
        git_status += f"{YELLOW}~{modified_count}{RESET}"
except Exception:
    pass


# rate limits
rate = data.get('rate_limits', {})
five_h_obj = rate.get('five_hour', {})
week_obj = rate.get('seven_day', {})
five_h = five_h_obj.get('used_percentage')
week = week_obj.get('used_percentage')
parts = []

# Reset times in the machine's zone, except on UTC servers (evileeyore-server),
# where they show in Mountain time. STATUSLINE_TZ overrides both.
def reset_tz():
    name = os.environ.get("STATUSLINE_TZ")
    if not name and datetime.now().astimezone().tzname() == "UTC":
        name = "America/Denver"
    if not name:
        return None
    try:
        from zoneinfo import ZoneInfo
        return ZoneInfo(name)
    except Exception:  # no tz database (e.g. Windows without tzdata)
        return None

if five_h is not None:
    reset_ts = five_h_obj.get('resets_at')
    reset_str = f" (@{datetime.fromtimestamp(reset_ts, reset_tz()).strftime('%H:%M')})" if reset_ts else ""
    parts.append(f"5h: {five_h:.0f}%{reset_str}")
if week is not None:
    parts.append(f"7d: {week:.0f}%")




# The account leads the first line, so it is the first thing seen
effort_fmt = f" 🧠 {effort}" if effort else ""
if branch:
    left = f"{account} {CYAN}[{model}]{RESET}{effort_fmt} 📁 {dir_name} | 🌿 {branch} {git_status}"
else:
    left = f"{account} {CYAN}[{model}]{RESET}{effort_fmt} 📁 {dir_name}"
print(right_align(left, f"{machine}{rc}"))

cost_fmt = f"${cost:.2f}"
compact_fmt = f" | 🗜️ {compactions}" if compactions else ""
print(f"Context: {bar} {pct}%{compact_fmt} | {YELLOW}{cost_fmt}{RESET} | ⏱️ {mins}m {secs}s | 📊 {' '.join(parts)}")


