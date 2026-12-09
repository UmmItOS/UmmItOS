# Meetings & Screen Sharing on Hyprland

The installer already provides these config files:

- `~/.config/hypr/hyprland.lua` — loads `hyprland.windowrules`
- `~/.config/hypr/hyprland/windowrules.lua` — floats Proton VPN, Zoom (and its overlays), and PiP windows; hides the screen-sharing banner on `special:sharing silent`; moves a third tiled window to an empty workspace
- `~/.config/hypr/xdph.conf` — sets `allow_token_by_default = true`, `max_fps = 30`, and `force_shm = false`
- `~/.config/brave-flags.conf` — enables VA-API hardware video encoding (`--enable-features=AcceleratedVideoEncoder,VaapiIgnoreDriverChecks`)

The manual steps below cover checks and in-app settings that config files cannot set.

## 1. Oversized borders on fixed-size or popup apps

To inspect a window's `class` and `title` (for Proton VPN, Zoom, or another app that refuses tiling), check its `.desktop` file or run:

```bash
hyprctl clients | grep -E "class:|title:"
```

## 2. Google Meet auto picture-in-picture

Disable Auto PiP in Brave using any one of these:

1. **Browser-wide**: open `brave://settings/content/autoPictureInPicture` and select **Don't allow sites to automatically enter picture-in-picture**.
2. **Per-site**: click the settings icon to the left of `meet.google.com` in the address bar → **Site settings** → set **Automatic picture-in-picture** to **Block**.
3. **In Google Meet**: click **`⋮` → Settings → General** → turn off **Automatically open picture-in-picture when switching tabs**.

## 3. Hidden screen-sharing banner

The `is sharing your screen.` bar is moved to `special:sharing silent` so it stays out of view without ending the share. To stop sharing, click **Stop sharing** directly in the Google Meet tab.

## 4. Moving a third tiled window to an empty workspace

A workspace keeps at most two tiled windows. To give every window a workspace of its own, switch on Settings → Misc → **One window per workspace**; it takes effect with the next window you open.

To move the window without switching to the new workspace, change `follow = true` to `follow = false` in `~/.config/hypr/hyprland/windowrules.lua`.

After editing Hyprland Lua files, reload and verify there are no config errors:

```bash
hyprctl reload && hyprctl configerrors
```

## Updating an existing install

The installer copies `configs/hypr` once. Later changes in this repository do not reach `~/.config/hypr`, so a new rule, or the **One window per workspace** switch, only works after your copy is updated. Until then the switch does nothing.

1. Back it up: `cp ~/.config/hypr/hyprland/windowrules.lua ~/.config/hypr/hyprland/windowrules.lua.bak`
2. If you never edited that file, copy `configs/hypr/hyprland/windowrules.lua` from this repository over it. If you did, replace only the old `hl.on("window.open", ...)` handler with the block that starts at the comment `-- Settings → Misc keeps` and runs to the end of the repository file.
3. Check that `~/.config/hypr/hyprland.lua` has `require("hyprland.windowrules")`.
4. Reload and check: `hyprctl reload && hyprctl configerrors`.

The rule only moves windows opened after the reload.

## 5. Repeated share prompts and choppy screen sharing

Check `xdg-desktop-portal-hyprland` logs when troubleshooting repeated `Select what to share` prompts:

```bash
journalctl --user -n 30 --no-pager -u xdg-desktop-portal-hyprland
```

Restart the portal after editing `~/.config/hypr/xdph.conf` (raise `max_fps` to `60` if you frequently share video):

```bash
systemctl --user restart xdg-desktop-portal-hyprland
```

Verify Brave hardware encoding after restarting Brave:

- Open `brave://gpu` and confirm **Video Encode** reads `Hardware accelerated`.

Network and meeting settings:

- **Google Meet**: click **`⋮` → Settings → Video → Send resolution (maximum)** and set it to `720p` or `1080p`.
- **VPN**: WebRTC (UDP) over a distant VPN node can drop packets and cause stutter; switch to the lowest-latency node or exclude the browser from the VPN during calls.
