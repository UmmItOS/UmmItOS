#!/usr/bin/env lua

local dir = debug.getinfo(1, "S").source:match("@(.*/)") or "./"
local repo = dir .. "../../../../"

local hooks, binds, timers = {}, {}, {}
local state

local function dsp(kind, args)
    return { kind = kind, args = args }
end

hl = {
    bind = function(keys, action) binds[keys] = action end,
    on = function(event, fn)
        hooks[event] = hooks[event] or {}
        table.insert(hooks[event], fn)
    end,
    timer = function(fn, opts) table.insert(timers, { fn = fn, opts = opts }) end,
    dispatch = function(d) table.insert(state.dispatched, d) end,
    get_active_workspace = function() return state.active_ws end,
    get_active_window = function() return state.active_win end,
    get_last_workspace = function() return state.last_ws end,
    get_workspaces = function() return state.workspaces end,
    get_workspace_windows = function(id) return state.ws_windows[id] or {} end,
    dsp = {
        focus = function(a) return dsp("focus", a) end,
        window = {
            close = function() return dsp("close") end,
            float = function() return dsp("float") end,
            move = function(a) return dsp("move", a) end,
            swap = function(a) return dsp("swap", a) end,
            drag = function() return dsp("drag") end,
            resize = function(a) return dsp("resize", a) end,
        },
        workspace = {
            toggle_special = function(n) return dsp("toggle_special", n) end,
        },
    },
}

dofile(repo .. "configs/hypr/hyprland/keybinds.lua")

local function fire(event, arg)
    for _, fn in ipairs(hooks[event] or {}) do
        fn(arg)
    end
end

local function reset(s)
    timers = {}
    state = s
    state.dispatched = state.dispatched or {}
end

local function assert_focus(want, label)
    for _, d in ipairs(state.dispatched) do
        if d.kind == "focus" then
            assert(d.args.workspace == want, label .. ": expected focus " .. tostring(want) .. ", got " .. tostring(d.args.workspace))
            return
        end
    end
    if want ~= nil then
        error(label .. ": expected focus " .. tostring(want) .. ", got none")
    end
end

local function assert_no_focus(label)
    for _, d in ipairs(state.dispatched) do
        if d.kind == "focus" then
            error(label .. ": unexpected focus to " .. tostring(d.args.workspace))
        end
    end
end

local close_bind = assert(binds["SUPER + C"], "SUPER + C bind missing")

-- Normal close of sole window returns to last non-empty workspace (with closing window still in list)
local w2 = { address = "0x2", workspace = { id = 2 } }
reset({
    active_ws = { id = 2, special = false, windows = 1 },
    active_win = w2,
    last_ws = { id = 1, special = false, windows = 1 },
    workspaces = { { id = 1, special = false, windows = 1 }, { id = 2, special = false, windows = 1 } },
    ws_windows = { [2] = { w2 } },
})
close_bind()
fire("window.close", w2)
assert_focus(1, "normal close returns to last workspace")

-- Cancelled close followed by workspace switch must not jump when window closes later
reset({
    active_ws = { id = 2, special = false, windows = 1 },
    active_win = w2,
    last_ws = { id = 1, special = false, windows = 1 },
    workspaces = { { id = 1, special = false, windows = 1 }, { id = 2, special = false, windows = 1 }, { id = 3, special = false, windows = 1 } },
    ws_windows = { [2] = { w2 } },
})
close_bind()
state.active_ws = { id = 3, special = false, windows = 1 }
fire("workspace.active", state.active_ws)
state.dispatched = {}
fire("window.close", w2)
assert_no_focus("close after workspace switch")

-- Cancelled close that times out must not jump when user closes window later on same workspace
reset({
    active_ws = { id = 2, special = false, windows = 1 },
    active_win = w2,
    last_ws = { id = 1, special = false, windows = 1 },
    workspaces = { { id = 1, special = false, windows = 1 }, { id = 2, special = false, windows = 1 } },
    ws_windows = { [2] = { w2 } },
})
close_bind()
assert(#timers > 0, "expected expiry timer for pending close")
for _, t in ipairs(timers) do t.fn() end
state.dispatched = {}
fire("window.close", w2)
assert_no_focus("close after timeout expiry")

-- New window opened on same workspace before close completes must not jump
local w2_other = { address = "0x99", workspace = { id = 2 } }
reset({
    active_ws = { id = 2, special = false, windows = 1 },
    active_win = w2,
    last_ws = { id = 1, special = false, windows = 1 },
    workspaces = { { id = 1, special = false, windows = 1 }, { id = 2, special = false, windows = 2 } },
    ws_windows = { [2] = { w2 } },
})
close_bind()
state.ws_windows[2] = { w2, w2_other }
state.dispatched = {}
fire("window.close", w2)
assert_no_focus("close when another window remains on workspace")

-- Fallback picks smallest workspace > cur_id regardless of get_workspaces() order
reset({
    active_ws = { id = 1, special = false, windows = 0 },
    last_ws = { id = 4, special = false, windows = 0 },
    workspaces = {
        { id = 3, special = false, windows = 1 },
        { id = 2, special = false, windows = 1 },
    },
    ws_windows = { [1] = {} },
})
close_bind()
assert_focus(2, "fallback picks lowest id above cur_id")

print("ok: keybinds SUPER+C close-and-return and fallback ordering")
