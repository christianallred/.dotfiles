-- Rex setup: Cmd+1..9 switch tabs, Cmd+K switches sessions (Rex defaults, bound here so they stay put).
-- A session is a project or worktree, a tab is one of its tools. The project and worktree flows
-- are the Rex counterparts of tmux's prefix+f, prefix+N and prefix+D and run scripts/*.sh.

local home = os.getenv("HOME")
local scripts = home .. "/.dotfiles/scripts"
local rex_scripts = home .. "/.dotfiles/rex"

for i = 1, 9 do
  rex.bind("cmd+" .. i, "client.tab.goto", { index = i })
end

local function tilde(path)
  if path:sub(1, #home) == home then
    return "~" .. path:sub(#home + 1)
  end
  return path
end

local function lines(text)
  local out = {}
  for line in text:gmatch("[^\r\n]+") do
    out[#out + 1] = line
  end
  return out
end

-- Scripts run through a login zsh so they see the same PATH as a terminal (git, yq, nvm, claude)
local function sh(script, ...)
  local argv = { "zsh", "-lc", 'exec "$0" "$@"', (script:match("^rex_") and rex_scripts or scripts) .. "/" .. script }
  for i = 1, select("#", ...) do
    local arg = select(i, ...)
    if arg ~= nil then
      argv[#argv + 1] = arg
    end
  end
  return rex.exec(argv, { timeout = 120 })
end

local function say(message)
  rex.ui.pick{ title = message, items = { "OK" } }
end

local function open_session(dir, with_setup)
  local r, err = sh("rex_session.sh", with_setup and "--setup" or nil, dir)
  if not r or not r.ok then
    say("Couldn't open " .. tilde(dir) .. ": " .. ((r and r.stderr) or err or "unknown error"))
    return
  end
  rex.client.queue("session.select", { session_id = r.stdout:match("%S+") })
end

local function path_items(flag)
  local r = sh("pick_project.sh", flag or "--list", flag and "--list" or nil)
  local items = {}
  for _, path in ipairs(lines(r and r.stdout or "")) do
    if path ~= home .. "/code/worktrees" then
      items[#items + 1] = { id = path, title = tilde(path) }
    end
  end
  return items
end

rex.action{
  name = "project",
  title = "New Session from ~/code…",
  run = function()
    local items = {}
    for _, item in ipairs(path_items()) do
      if item.id:match("^" .. home:gsub("%p", "%%%0") .. "/code/[^/]+$") then
        items[#items + 1] = item
      end
    end
    local dir = rex.ui.pick{ title = "New session from ~/code", items = items }
    if dir then
      open_session(dir)
    end
  end,
}

rex.action{
  name = "worktree_new",
  title = "New Worktree…",
  run = function()
    local src = rex.ui.pick{ title = "New worktree: pick a repo", items = path_items("--repos") }
    if not src then
      return
    end
    local branch = rex.ui.input{ title = "Worktree name", confirm = "Create worktree" }
    if not branch or branch == "" then
      return
    end
    local r, err = sh("wt.sh", "--create", src, branch)
    if not r or not r.ok then
      say("Couldn't create the worktree: " .. ((r and r.stderr) or err or "unknown error"))
      return
    end
    open_session(r.stdout:match("%S+"), true)
  end,
}

rex.action{
  name = "worktree_clean",
  title = "Remove Worktrees…",
  run = function()
    local r = sh("wt_clean.sh", "--list")
    local items, main_of = {}, {}
    for _, line in ipairs(lines(r and r.stdout or "")) do
      local label, path, main = line:match("^([^\t]*)\t([^\t]*)\t([^\t]*)$")
      if path then
        local name = path:sub(#home + 1):gsub("^/code/", ""):gsub("^worktrees/", "⎇ ")
        items[#items + 1] = { id = path, title = name }
        main_of[path] = main
      end
    end
    if #items == 0 then
      say("No worktrees to remove")
      return
    end

    local chosen = rex.ui.pick{ title = "Remove worktrees", items = items, multiple = true }
    if not chosen then
      return
    end

    local removed, failed = 0, 0
    for _, path in ipairs(chosen) do
      local status = rex.exec({ "git", "-C", path, "status", "--porcelain" })
      local force = ""
      local skip = false
      if status and status.stdout ~= "" then
        local answer = rex.ui.pick{
          title = tilde(path) .. " has uncommitted changes",
          items = { { id = "force", title = "Remove anyway" }, { id = "skip", title = "Skip" } },
        }
        if answer == "force" then
          force = "--force"
        else
          skip = true
        end
      end
      if not skip then
        local result = sh("wt_clean.sh", "--remove", path, main_of[path], force)
        if result and result.ok then
          removed = removed + 1
        else
          failed = failed + 1
        end
      end
    end
    if failed > 0 then
      say(failed .. " removal(s) failed, see /tmp/wt_clean.log")
    end
  end,
}

local function session_items(ctx)
  local r = sh("rex_sessions.sh")
  local items = {}
  for _, line in ipairs(lines(r and r.stdout or "")) do
    local id, label, tabs, status = line:match("^([^\t]*)\t([^\t]*)\t([^\t]*)\t?([^\t]*)$")
    if id then
      local name = label:gsub("^code/", ""):gsub("^worktrees/", "⎇ ")
      local detail = tabs .. (tabs == "1" and " tab" or " tabs")
      if status ~= "" then
        local dot = status == "blocked" and "🔴" or "🟡"
        detail = dot .. "  " .. detail
      end
      if id == ctx.session_id then
        detail = detail .. "  (here)"
      end
      items[#items + 1] = { id = id, title = name, detail = detail }
    end
  end
  return items
end

local function close_sessions(ctx)
  local chosen = rex.ui.pick{ title = "Close sessions", items = session_items(ctx), multiple = true }
  if not chosen or #chosen == 0 then
    return
  end
  local answer = rex.ui.pick{
    title = "Close " .. #chosen .. (#chosen == 1 and " session" or " sessions") .. " and everything running in them?",
    items = { { id = "yes", title = "Yes, close" }, { id = "no", title = "Cancel" } },
  }
  if answer == "yes" then
    sh("rex_kill.sh", (table.unpack or unpack)(chosen))
  end
end

rex.action{
  name = "switch_session",
  title = "Switch Session…",
  run = function(ctx)
    local items = session_items(ctx)
    items[#items + 1] = { id = "close_sessions", title = "Close sessions…", icon = "gear" }
    local id = rex.ui.pick{ title = "Switch session", items = items }
    if id == "close_sessions" then
      close_sessions(ctx)
    elseif id then
      rex.client.queue("session.select", { session_id = id })
    end
  end,
}

rex.action{
  name = "close_sessions",
  title = "Close Sessions…",
  run = close_sessions,
}

rex.action{
  name = "session_heal",
  title = "Heal Session (restore missing tabs)",
  run = function(ctx)
    local label
    for _, line in ipairs(lines(sh("rex_sessions.sh").stdout or "")) do
      local id, name = line:match("^([^\t]*)\t([^\t]*)")
      if id == ctx.session_id then
        label = name
      end
    end
    local dir = label and home .. "/" .. label
    if not (dir and rex.exec({ "test", "-d", dir }).ok) then
      local proc = rex.block.call("com.superlogical.terminal", "process", { block_id = ctx.block_id })
      dir = proc and proc.foreground and proc.foreground.cwd
    end
    if not dir then
      say("Couldn't tell which directory this session is for")
      return
    end
    sh("rex_session.sh", "--heal", ctx.session_id, dir)
  end,
}

rex.action{
  name = "session_here",
  title = "New Session Here",
  run = function(ctx)
    local proc = rex.block.call("com.superlogical.terminal", "process", { block_id = ctx.block_id })
    local dir = proc and proc.foreground and proc.foreground.cwd
    if not dir then
      say("Couldn't read this pane's directory")
      return
    end
    open_session(dir)
  end,
}

rex.action{
  name = "next_waiting",
  title = "Go to Session Waiting on Me",
  run = function(ctx)
    local r = sh("rex_next.sh", ctx.session_id or "")
    local session, window = (r and r.stdout or ""):match("(%S+)%s+(%S+)")
    if not session then
      say("No other session is waiting on you")
      return
    end
    rex.client.queue("session.select", { session_id = session, window_id = window })
  end,
}

rex.bind("cmd+k", "switch_session")
rex.bind("shift+cmd+s", "switch_session")
rex.bind("shift+cmd+h", "session_here")
rex.bind("shift+cmd+j", "session_heal")
rex.bind("shift+cmd+f", "project")
rex.bind("shift+cmd+e", "close_sessions")
rex.bind("shift+cmd+a", "next_waiting")
rex.bind("shift+cmd+k", "worktree_new")
rex.bind("shift+cmd+r", "worktree_clean")
