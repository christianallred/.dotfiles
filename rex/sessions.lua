-- Run with `rex do rex/sessions.lua mode=list` or `mode=next current=<session id>`.
-- One process asks the server about every session in-process, which keeps the Rex switcher and
-- "next waiting" under 100ms. Prints, per session, "<id>\t<label>\t<tabs>\t<status>\t<worktree>"
-- (list), or "<session id> <window id>" of the session waiting longest (next).

local home = os.getenv("HOME")

-- A git worktree has a .git file; reading a byte fails on a directory
local function is_file(path)
  local f = io.open(path, "r")
  if not f then
    return false
  end
  local ok = f:read(1)
  f:close()
  return ok ~= nil
end

-- session_label turns dots into underscores, so try a leading "_" as "." too
local function is_worktree_label(label)
  return is_file(home .. "/" .. label .. "/.git") or is_file(home .. "/." .. label:gsub("^_", "") .. "/.git")
end

local sessions = rex.call("session.list").sessions or {}
local rows = {}
local oldest

for _, s in ipairs(sessions) do
  rex.session.attach{ session_id = s.session_id }
  local view = rex.session.view{ session_id = s.session_id }
  local blocks = rex.session.list_blocks{ session_id = s.session_id }
  local status = ""

  for _, b in ipairs(blocks and blocks.blocks or {}) do
    local r = rex.call("block.method", {
      session_id = s.session_id,
      block_id = b.block_id,
      method = "program_status",
      args = {},
    })
    for _, rec in ipairs(r and r.records or {}) do
      if rec.state == "blocked" then
        status = "blocked"
      elseif rec.state == "done" and status == "" then
        status = "done"
      end
      local waiting = rec.state == "blocked" or rec.state == "done"
      if waiting and s.session_id ~= rex.args.current and (not oldest or rec.updated_at < oldest.at) then
        oldest = { at = rec.updated_at, session = s.session_id, window = b.window_id }
      end
    end
  end

  local tabs = view and view.windows and #view.windows or 0
  rows[#rows + 1] = table.concat(
    { s.session_id, s.label, tostring(tabs), status, is_worktree_label(s.label) and "1" or "" },
    "\t"
  )
end

if rex.args.mode == "next" then
  if oldest then
    print(oldest.session .. " " .. oldest.window)
  end
else
  print(table.concat(rows, "\n"))
end
