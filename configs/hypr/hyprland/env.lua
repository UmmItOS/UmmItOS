local home = os.getenv("HOME")

hl.env("GTK_THEME", "Orchis-Dark")
hl.env("XCURSOR_THEME", "Bibata-Modern-Ice")
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")
hl.env("XCURSOR_SIZE", "24")

hl.env("GDK_BACKEND", "wayland,x11,*")
hl.env("QT_QPA_PLATFORM", "wayland;xcb")
hl.env("SDL_VIDEODRIVER", "wayland")
hl.env("CLUTTER_BACKEND", "wayland")

hl.env("XDG_CURRENT_DESKTOP", "Hyprland")
hl.env("XDG_SESSION_TYPE", "wayland")
hl.env("XDG_SESSION_DESKTOP", "Hyprland")

hl.env("MOZ_ENABLE_WAYLAND", "1")

hl.env("HYPRSHOT_DIR", home .. "/Pictures")

hl.env("EDITOR", "nvim")
hl.env("VISUAL", "nvim")
hl.env("TERM", "xterm-kitty")

hl.env("GTK_USE_PORTAL", "1")
