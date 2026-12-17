-- Cmd+1..8 go to tmux windows (tmux binds M-1..M-8, same as Ghostty's Cmd+digit); overrides Rex's tab switching
for i = 1, 8 do
  rex.bind("cmd+" .. i, "pane.send_key", { key = "alt+" .. i })
end
