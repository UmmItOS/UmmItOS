-- Fixed-size windows refuse tiling, leaving oversized borders.
hl.window_rule({
    name = "protonvpn-float",
    match = {
        class = "^(protonvpn-app|proton\\.vpn\\.app\\.gtk)$",
    },
    float = true,
    center = true,
})

hl.window_rule({
    name = "zoom-float",
    match = {
        class = "^(zoom|Zoom Workplace)$",
    },
    float = true,
})

hl.window_rule({
    name = "zoom-overlays",
    match = {
        class = "^(zoom|Zoom Workplace)$",
        title = "^(as_toolbar|menu window|cpt_frame_xcb_window)$",
    },
    float = true,
    border_size = 0,
    no_shadow = true,
})

hl.window_rule({
    name = "browser-pip",
    match = {
        title = "^(Picture-in-Picture|Picture in picture)$",
    },
    float = true,
    pin = true,
    no_initial_focus = true,
})

-- Exact meeting-code title avoids matching the main browser tab.
hl.window_rule({
    name = "google-meet-pip",
    match = {
        class = "^(brave-browser|chromium|google-chrome)$",
        title = "^Meet [-–] [a-z]{3}-[a-z]{4}-[a-z]{3}$",
    },
    float = true,
    pin = true,
    no_initial_focus = true,
})

-- Hiding on a special workspace keeps the share active without showing the bar.
hl.window_rule({
    name = "browser-sharing-bar",
    match = {
        title = ".* is sharing (your screen|a window|a tab)\\.$",
    },
    workspace = "special:sharing silent",
    float = true,
    no_initial_focus = true,
    no_blur = true,
    border_size = 0,
    no_shadow = true,
})

-- Settings → Misc keeps "perworkspace=1" in desktop.conf; read on every open, so the switch needs no reload.
local function one_each()
    local base = os.getenv("XDG_CONFIG_HOME") or ((os.getenv("HOME") or "") .. "/.config")
    local file = io.open(base .. "/ummitos/desktop.conf", "r")
    if not file then
        return false
    end
    local text = file:read("*a")
    file:close()
    return text:match("perworkspace=1") ~= nil
end

-- Moves each tiled window past the limit to an empty workspace, naming it so a changed focus cannot redirect the move.
local function relieve(workspace, newest)
    local limit = one_each() and 1 or 2
    local tiled = {}
    for _, win in ipairs(hl.get_workspace_windows(workspace.id)) do
        if not win.floating and win.mapped then
            table.insert(tiled, win)
        end
    end
    for i = limit + 1, #tiled do
        hl.dispatch(hl.dsp.window.move({
            workspace = "empty",
            window = "address:" .. tiled[i].address,
            follow = newest ~= nil and tiled[i].address == newest.address,
        }))
    end
end

-- A window may have no workspace yet when it opens, so look again a moment later as well.
hl.on("window.open", function(w)
    local function check()
        local ws = w and w.workspace
        if ws and not ws.special and not w.floating then
            relieve(ws, w)
        end
    end
    check()
    hl.timer(check, { timeout = 150, type = "oneshot" })
end)
