
local mainMod = "SUPER"

local function bind(group, keys, action, description, opts)
    opts = opts or {}
    opts.description = group .. ": " .. description
    hl.bind(keys, action, opts)
end

local pending_close = nil
local close_seq = 0

local function focus_prev_nonempty(cur_id)
    local last = hl.get_last_workspace()
    if last and last.id ~= cur_id and not last.special and last.windows > 0 then
        hl.dispatch(hl.dsp.focus({ workspace = last.id }))
        return
    end
    local below, above = nil, nil
    for _, ws in ipairs(hl.get_workspaces()) do
        if ws.id ~= cur_id and not ws.special and ws.windows > 0 then
            if ws.id < cur_id and (not below or ws.id > below) then
                below = ws.id
            elseif ws.id > cur_id and (not above or ws.id < above) then
                above = ws.id
            end
        end
    end
    local target = below or above
    if target then
        hl.dispatch(hl.dsp.focus({ workspace = target }))
    end
end

hl.on("workspace.active", function()
    pending_close = nil
end)

hl.on("window.close", function(w)
    local p = pending_close
    if not p or not w or w.address ~= p.win or not w.workspace or w.workspace.id ~= p.ws then
        return
    end
    pending_close = nil
    local cur = hl.get_active_workspace()
    if not cur or cur.id ~= p.ws then
        return
    end
    for _, win in ipairs(hl.get_workspace_windows(p.ws)) do
        if win.address ~= w.address then
            return
        end
    end
    focus_prev_nonempty(p.ws)
end)

bind("Window", mainMod .. " + C", function()
    local ws = hl.get_active_workspace()
    if not ws or ws.special then
        hl.dispatch(hl.dsp.window.close())
        return
    end
    local wins = hl.get_workspace_windows(ws.id)
    if #wins == 0 then
        focus_prev_nonempty(ws.id)
        return
    end
    pending_close = nil
    if #wins == 1 then
        local active = hl.get_active_window()
        local win = active and active.workspace and active.workspace.id == ws.id and active or wins[1]
        close_seq = close_seq + 1
        local seq = close_seq
        pending_close = { ws = ws.id, win = win.address, seq = seq }
        hl.timer(function()
            if pending_close and pending_close.seq == seq then
                pending_close = nil
            end
        end, { timeout = 1500, type = "oneshot" })
    end
    hl.dispatch(hl.dsp.window.close())
end, "Close active window")
bind("Window", mainMod .. " + V", hl.dsp.window.float(), "Toggle window floating")
bind("Window", mainMod .. " + J", hl.dsp.window.swap({ next = true }), "Swap with next window")

bind("Window", mainMod .. " + left", hl.dsp.focus({ direction = "left" }), "Focus window to the left")
bind("Window", mainMod .. " + right", hl.dsp.focus({ direction = "right" }), "Focus window to the right")
bind("Window", mainMod .. " + up", hl.dsp.focus({ direction = "up" }), "Focus window above")
bind("Window", mainMod .. " + down", hl.dsp.focus({ direction = "down" }), "Focus window below")

for i = 1, 10 do
    local key = tostring(i % 10)
    bind("Workspace", mainMod .. " + " .. key, hl.dsp.focus({ workspace = i }), "Switch to workspace " .. i)
    bind("Workspace", mainMod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = i, follow = true }),
        "Move active window to workspace " .. i)
end

bind("Workspace", mainMod .. " + S", hl.dsp.workspace.toggle_special("magic"), "Toggle special workspace")
bind("Workspace", mainMod .. " + SHIFT + S", hl.dsp.window.move({ workspace = "special:magic", follow = true }),
    "Move active window to special workspace")

bind("Workspace", mainMod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }), "Next workspace")
bind("Workspace", mainMod .. " + mouse_up", hl.dsp.focus({ workspace = "e-1" }), "Previous workspace")

bind("Window", mainMod .. " + mouse:272", hl.dsp.window.drag(), "Drag to move window", { mouse = true })
bind("Window", mainMod .. " + mouse:273", hl.dsp.window.resize(), "Drag to resize window", { mouse = true })

bind("Window", "ALT + right", hl.dsp.window.resize({ x = 5, y = 0, relative = true }), "Resize window right", { repeating = true })
bind("Window", "ALT + left", hl.dsp.window.resize({ x = -5, y = 0, relative = true }), "Resize window left", { repeating = true })
bind("Window", "ALT + up", hl.dsp.window.resize({ x = 0, y = -5, relative = true }), "Resize window up", { repeating = true })
bind("Window", "ALT + down", hl.dsp.window.resize({ x = 0, y = 5, relative = true }), "Resize window down", { repeating = true })
