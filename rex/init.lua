-- Rex setup: Cmd+1..9 switch tabs (Rex default, bound here so it stays put) and Cmd+Shift+<letter>
-- opens the project, worktree and session flows. A session is a project or worktree, a tab is one
-- of its tools. Everything a key press waits on goes through `rex do` scripts or small shell
-- scripts that finish in well under 100ms; only creating and removing worktrees take longer.

local home = os.getenv("HOME")
local scripts = home .. "/.dotfiles/scripts"
local rex_dir = home .. "/.dotfiles/rex"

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

local function exists(path)
  local f = io.open(path, "r")
  if f then
    f:close()
  end
  return f ~= nil
end

-- Rex.app doesn't put the CLI on PATH, so use the copy in the bundle when it is there
local bundled = "/Applications/Rex.app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex"
local rex_cli = exists(bundled) and bundled or "rex"

-- Run a command directly, skipping nil arguments
local function run(argv, ...)
  for i = 1, select("#", ...) do
    local arg = select(i, ...)
    if arg ~= nil then
      argv[#argv + 1] = arg
    end
  end
  return rex.exec(argv, { timeout = 120 })
end

-- Run a Lua script from rex/ with `rex do`
local function rex_do(script, ...)
  return run({ rex_cli, "do", rex_dir .. "/" .. script }, ...)
end

-- Run a script through a login zsh so it sees the same PATH as a terminal (git, fnm, pnpm)
local function sh(script, ...)
  return run({ "zsh", "-lc", 'exec "$0" "$@"', scripts .. "/" .. script }, ...)
end

local function say(message)
  rex.ui.pick{ title = message, items = { "OK" } }
end

-- Same name as session_label in rex_bin.sh: the path with $HOME stripped, ":.?" as "_"
local function session_label(dir)
  local label = dir:sub(1, #home + 1) == home .. "/" and dir:sub(#home + 2) or dir
  return (label:gsub("[:.?]", "_"))
end

local function open_session(dir, with_setup)
  local r, err = rex_do(
    "session.lua",
    "mode=open",
    "label=" .. session_label(dir),
    "dir=" .. dir,
    with_setup and "setup=1" or nil,
    "wt=" .. scripts .. "/wt.sh"
  )
  if not r or not r.ok then
    say("Couldn't open " .. tilde(dir) .. ": " .. ((r and r.stderr) or err or "unknown error"))
    return
  end
  rex.client.queue("session.select", { session_id = r.stdout:match("%S+") })
end

-- "⎇ name" and a branch icon for worktrees, a folder icon for everything else
local function mark(name, worktree)
  if worktree then
    return "⎇ " .. name, "branch"
  end
  return name, "folder"
end

local function session_rows()
  local r = rex_do("sessions.lua", "mode=list")
  local rows = {}
  for _, line in ipairs(lines(r and r.stdout or "")) do
    local id, label, tabs, status, worktree = line:match("^([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)$")
    if id then
      rows[#rows + 1] = { id = id, label = label, tabs = tabs, status = status, worktree = worktree == "1" }
    end
  end
  return rows
end

local function session_items(ctx)
  local items = {}
  for _, row in ipairs(session_rows()) do
    local name = row.label:gsub("^code/", ""):gsub("^worktrees/", "")
    local title, icon = mark(name, row.worktree)
    local detail = row.tabs .. (row.tabs == "1" and " tab" or " tabs")
    if row.status ~= "" then
      detail = (row.status == "blocked" and "🔴" or "🟡") .. "  " .. detail
    end
    if row.id == ctx.session_id then
      detail = detail .. "  (here)"
    end
    items[#items + 1] = { id = row.id, title = title, detail = detail, icon = icon }
  end
  return items
end

rex.action{
  name = "allred_project",
  category = "allred",
  title = "allred: New Session from ~/code…",
  run = function()
    local open = {}
    for _, row in ipairs(session_rows()) do
      open[row.label] = true
    end

    local r = run({ scripts .. "/pick_project.sh", "--marked" })
    local items = {}
    for _, line in ipairs(lines(r and r.stdout or "")) do
      local kind, path = line:match("^(.)\t(.*)$")
      if path and path ~= home .. "/code/worktrees" then
        local name = path:sub(#home + 7):gsub("^worktrees/", "")
        local title, icon = mark(name, kind == "w")
        items[#items + 1] = {
          id = path,
          title = title,
          icon = icon,
          detail = open[session_label(path)] and "open" or nil,
        }
      end
    end

    local dir = rex.ui.pick{ title = "New session from ~/code", items = items }
    if dir then
      open_session(dir)
    end
  end,
}

rex.action{
  name = "allred_worktree_new",
  category = "allred",
  title = "allred: New Worktree…",
  run = function()
    local r = run({ scripts .. "/pick_project.sh", "--repos", "--list" })
    local items = {}
    for _, path in ipairs(lines(r and r.stdout or "")) do
      items[#items + 1] = { id = path, title = path:sub(#home + 7), icon = "folder" }
    end
    local src = rex.ui.pick{ title = "New worktree: pick a repo", items = items }
    if not src then
      return
    end
    local branch = rex.ui.input{ title = "Worktree name", confirm = "Create worktree" }
    if not branch or branch == "" then
      return
    end
    local created, err = sh("wt.sh", "--create", src, branch)
    if not created or not created.ok then
      say("Couldn't create the worktree: " .. ((created and created.stderr) or err or "unknown error"))
      return
    end
    open_session(created.stdout:match("%S+"), true)
  end,
}

rex.action{
  name = "allred_worktree_clean",
  category = "allred",
  title = "allred: Remove Worktrees…",
  run = function()
    local r = run({ scripts .. "/wt_clean.sh", "--list" })
    local items, main_of = {}, {}
    for _, line in ipairs(lines(r and r.stdout or "")) do
      local _, path, main = line:match("^([^\t]*)\t([^\t]*)\t([^\t]*)$")
      if path then
        local name = path:sub(#home + 1):gsub("^/code/", ""):gsub("^worktrees/", "")
        items[#items + 1] = { id = path, title = "⎇ " .. name, icon = "branch" }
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

    -- Removing a worktree can take a while (node_modules), longer than an action may run,
    -- so the removal runs detached; failures are logged to /tmp/wt_clean.log
    local job = { "zsh", "-lc", 'script=$1; shift; while [ $# -ge 3 ]; do "$script" --remove "$1" "$2" "$3" >> /tmp/wt_clean.log 2>&1; shift 3; done', "_", scripts .. "/wt_clean.sh" }
    for _, path in ipairs(chosen) do
      local status = run({ "git", "-C", path, "status", "--porcelain" })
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
        job[#job + 1] = path
        job[#job + 1] = main_of[path]
        job[#job + 1] = force
      end
    end
    if #job > 5 then
      rex.exec.start(job, { detach = true })
    end
  end,
}

rex.action{
  name = "allred_switch_session",
  category = "allred",
  title = "allred: Switch Session…",
  run = function(ctx)
    local id = rex.ui.pick{ title = "Switch session", items = session_items(ctx) }
    if id then
      rex.client.queue("session.select", { session_id = id })
    end
  end,
}

rex.action{
  name = "allred_close_sessions",
  category = "allred",
  title = "allred: Close Sessions…",
  run = function(ctx)
    local chosen = rex.ui.pick{ title = "Close sessions", items = session_items(ctx), multiple = true }
    if not chosen or #chosen == 0 then
      return
    end
    local answer = rex.ui.pick{
      title = "Close " .. #chosen .. (#chosen == 1 and " session" or " sessions") .. " and everything running in them?",
      items = { { id = "yes", title = "Yes, close" }, { id = "no", title = "Cancel" } },
    }
    if answer == "yes" then
      run({ rex_cli, "kill" }, (table.unpack or unpack)(chosen))
    end
  end,
}

rex.action{
  name = "allred_session_heal",
  category = "allred",
  title = "allred: Heal Session (restore missing tabs)",
  run = function(ctx)
    local dir
    for _, row in ipairs(session_rows()) do
      if row.id == ctx.session_id then
        dir = home .. "/" .. row.label
      end
    end
    if not (dir and exists(dir)) then
      local proc = rex.block.call("com.superlogical.terminal", "process", { block_id = ctx.block_id })
      dir = proc and proc.foreground and proc.foreground.cwd
    end
    if not dir then
      say("Couldn't tell which directory this session is for")
      return
    end
    rex_do("session.lua", "mode=heal", "session=" .. ctx.session_id, "dir=" .. dir)
  end,
}

rex.action{
  name = "allred_session_here",
  category = "allred",
  title = "allred: New Session Here",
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
  name = "allred_next_waiting",
  category = "allred",
  title = "allred: Go to Session Waiting on Me",
  run = function(ctx)
    local r = rex_do("sessions.lua", "mode=next", "current=" .. (ctx.session_id or ""))
    local session, window = (r and r.stdout or ""):match("(%S+)%s+(%S+)")
    if not session then
      say("No other session is waiting on you")
      return
    end
    rex.client.queue("session.select", { session_id = session, window_id = window })
  end,
}

rex.bind("shift+cmd+s", "allred_switch_session")
rex.bind("shift+cmd+h", "allred_session_here")
rex.bind("shift+cmd+j", "allred_session_heal")
rex.bind("shift+cmd+f", "allred_project")
rex.bind("shift+cmd+e", "allred_close_sessions")
rex.bind("shift+cmd+a", "allred_next_waiting")
rex.bind("shift+cmd+k", "allred_worktree_new")
rex.bind("shift+cmd+r", "allred_worktree_clean")
