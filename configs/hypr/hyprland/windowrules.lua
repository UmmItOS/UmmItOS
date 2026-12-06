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

-- Avoid crowding a workspace past two tiled windows.
hl.on("window.open", function(w)
    if not w or w.floating or not w.workspace or w.workspace.special then
        return
    end

    local tiled = 0
    for _, win in ipairs(hl.get_workspace_windows(w.workspace.id)) do
        if not win.floating then
            tiled = tiled + 1
        end
    end

    if tiled > 2 then
        hl.dispatch(hl.dsp.window.move({ workspace = "empty", follow = true }))
    end
end)
