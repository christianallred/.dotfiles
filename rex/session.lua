-- Run with `rex do rex/session.lua mode=open label=<label> dir=<dir> [setup=1 wt=<wt.sh>]`
-- or `mode=heal session=<id> dir=<dir>`. One process creates all four tabs in a single server
-- call, which keeps opening a session under 100ms. Prints the session id for open.
--
-- Each tab is a plain shell with the tool typed in, so Rex sees the tool as the foreground
-- program and a tool that exits leaves a prompt instead of closing the tab.

local shell = "com.superlogical.terminal.shell"
local lazygit = "LG_CONFIG_FILE=$HOME/.config/lazygit/config.yml lazygit"
local tabs = {
  { label = "claude", input = "claude\r" },
  { label = "nvim", input = "nvim .\r" },
  { label = "lazygit", input = lazygit .. "\r" },
  { label = "terminal" },
}

local args = rex.args
local dir = args.dir

local function window(label, input, options)
  options = options or {}
  options.cwd = dir
  options.initial_input = input
  return { window_label = label, layout = { block = { flavor = shell, options = options } } }
end

local function fail(message)
  io.stderr:write(message .. "\n")
  rex.stop(1)
end

if args.mode == "heal" then
  local session = args.session
  rex.session.attach{ session_id = session }
  local view = rex.session.view{ session_id = session }
  local have = {}
  for _, w in ipairs(view and view.windows or {}) do
    have[w.label] = w.window_id
  end

  for i, tab in ipairs(tabs) do
    if not have[tab.label] then
      local created = rex.session.new_window{
        session_id = session,
        focus = false,
        window_label = tab.label,
        layout = window(tab.label, tab.input).layout,
      }
      if not created then
        fail("couldn't add the " .. tab.label .. " tab")
      end
      -- keep the usual order: put it before the next tab that exists
      for j = i + 1, #tabs do
        local next_id = have[tabs[j].label]
        if next_id then
          rex.session.move_window{ session_id = session, window_id = created.window_id, before_window_id = next_id }
          break
        end
      end
      have[tab.label] = created.window_id
    end
  end
  return
end

for _, s in ipairs(rex.call("session.list").sessions or {}) do
  if s.label == args.label then
    print(s.session_id)
    return
  end
end

local windows = {}
for _, tab in ipairs(tabs) do
  windows[#windows + 1] = window(tab.label, tab.input)
end
if args.setup == 1 or args.setup == "1" then
  windows[#windows + 1] = window("setup", nil, { command = { args.wt, "--actions", dir }, exit = { on_completion = false } })
end

local created = rex.call("session.create", { label = args.label, initial_windows = windows })
if not created then
  fail("couldn't create the session")
end

-- show the setup tab for a new worktree, otherwise the claude tab
local first = created.initial_windows[#windows > #tabs and #windows or 1]
rex.session.attach{ session_id = created.session_id }
rex.session.focus_window{ session_id = created.session_id, window_id = first.window_id }
print(created.session_id)
