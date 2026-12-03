-- Migrated from tmux (~/.config/tmux/tmux.conf)
rex.bind("ctrl+b>shift+'", "pane.split", { direction = "down" })
rex.bind("ctrl+b>shift+5", "pane.split", { direction = "right" })

-- ctrl+b now starts a sequence; pass it through to programs that use it.
rex.bind("ctrl+b>ctrl+b", "pane.send_key", { key = "ctrl+b" })

-- Agent navigation. Every terminal whose program reports a status (Claude
-- Code, Codex) is an agent. Both jumps cycle: press again for the next one.
local function agents()
  local T, out = "com.superlogical.terminal", {}
  local list = rex.call("session.list")
  for si, s in ipairs((list and list.sessions) or {}) do
    local view = rex.call("session.view", { session_id = s.session_id })
    view = view and (view.view or view)
    local labels, order, has_orchestrator = {}, {}, false
    for i, w in ipairs((view and view.windows) or {}) do
      labels[w.window_id], order[w.window_id] = w.label or "", i
      if (w.label or ""):find("^🤖") then has_orchestrator = true end
    end
    local bl = rex.session.list_blocks{ session_id = s.session_id }
    for _, b in ipairs((bl and bl.blocks) or {}) do
      if b.creator_name == T and b.block_id and b.window_id then
        local st = rex.block.call(T, "program_status",
          { session_id = s.session_id, block_id = b.block_id })
        local r = st and st.records and st.records[1]
        if r and r.state then
          out[#out + 1] = {
            session_id = s.session_id, window_id = b.window_id, block_id = b.block_id,
            state = r.state, at = r.updated_at or "",
            pos = si * 1000 + (order[b.window_id] or 0),
            orchestrator = (labels[b.window_id] or ""):find("^🤖") ~= nil,
            in_feature = has_orchestrator,
          }
        end
      end
    end
  end
  return out
end

local function go_step(ctx, found, back)
  if #found == 0 then return "none" end
  local pick = back and found[#found] or found[1]
  for i, f in ipairs(found) do
    if f.block_id == ctx.block_id then
      pick = found[((i - 1 + (back and -1 or 1)) % #found) + 1]
      break
    end
  end
  rex.session.focus_block{ session_id = pick.session_id, block_id = pick.block_id }
  rex.client.queue("session.select", { session_id = pick.session_id, window_id = pick.window_id })
  return pick.block_id
end

local function attention_list()
  local rank = { blocked = 1, error = 2, done = 3 }
  local found = {}
  for _, a in ipairs(agents()) do
    local r = rank[a.state]
    if a.state == "done" and a.in_feature and not a.orchestrator then r = nil end
    if r then a.rank = r; found[#found + 1] = a end
  end
  table.sort(found, function(a, b)
    if a.rank ~= b.rank then return a.rank < b.rank end
    if a.at ~= b.at then return a.at < b.at end
    return a.block_id < b.block_id
  end)
  return found
end

local function working_list()
  local found = {}
  for _, a in ipairs(agents()) do
    if a.state == "working" then found[#found + 1] = a end
  end
  table.sort(found, function(a, b)
    if a.pos ~= b.pos then return a.pos < b.pos end
    return a.block_id < b.block_id
  end)
  return found
end

local function orchestrator_list()
  local found = {}
  for _, a in ipairs(agents()) do
    if a.orchestrator then found[#found + 1] = a end
  end
  table.sort(found, function(a, b)
    if a.pos ~= b.pos then return a.pos < b.pos end
    return a.block_id < b.block_id
  end)
  return found
end

-- The next/previous orchestrator (🤖 tab), in session and tab order.
rex.action{
  name = "orchestrator_next",
  title = "Go to Next Orchestrator",
  keywords = "agent orchestrator feature next",
  run = function(ctx) return go_step(ctx, orchestrator_list(), false) end,
}
rex.action{
  name = "orchestrator_prev",
  title = "Go to Previous Orchestrator",
  keywords = "agent orchestrator feature previous back",
  run = function(ctx) return go_step(ctx, orchestrator_list(), true) end,
}

-- The next/previous agent that needs me. Blocked first, then errors, then
-- finished orchestrators (🤖 tabs) and finished agents outside a feature
-- session. A finished sub-agent is its orchestrator's to handle.
rex.action{
  name = "attention_next",
  title = "Go to Next Agent Needing Attention",
  keywords = "agent blocked waiting attention next activity",
  run = function(ctx) return go_step(ctx, attention_list(), false) end,
}
rex.action{
  name = "attention_prev",
  title = "Go to Previous Agent Needing Attention",
  keywords = "agent blocked waiting attention previous back activity",
  run = function(ctx) return go_step(ctx, attention_list(), true) end,
}

-- The next/previous agent that's working, in session and tab order.
rex.action{
  name = "working_next",
  title = "Go to Next Working Agent",
  keywords = "agent working busy running next check in",
  run = function(ctx) return go_step(ctx, working_list(), false) end,
}
rex.action{
  name = "working_prev",
  title = "Go to Previous Working Agent",
  keywords = "agent working busy running previous back check in",
  run = function(ctx) return go_step(ctx, working_list(), true) end,
}

-- Sessions: ctrl+cmd+[ / ] (tabs: shift+cmd+[ / ]; panes: cmd+[ / ]).
rex.bind("ctrl+cmd+[", "session.previous")
rex.bind("ctrl+cmd+]", "session.next")
-- Agents needing me: cmd+j / shift+cmd+j. In progress: cmd+i / shift+cmd+i.
rex.bind("cmd+j", "attention_next")
rex.bind("shift+cmd+j", "attention_prev")
rex.bind("cmd+i", "working_next")
rex.bind("shift+cmd+i", "working_prev")
-- Orchestrators: cmd+o / shift+cmd+o.
rex.bind("cmd+o", "orchestrator_next")
rex.bind("shift+cmd+o", "orchestrator_prev")
