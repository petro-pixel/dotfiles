hl.env("XCURSOR_THEME", "Adwaita")        -- той самий курсор, що в GNOME/GTK
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_THEME", "Adwaita")
hl.env("HYPRCURSOR_SIZE", "24")
hl.env("QT_QPA_PLATFORM", "wayland;xcb")
hl.env("QT_WAYLAND_DISABLE_WINDOWDECORATION", "1")
hl.env("GDK_BACKEND", "wayland,x11,*")
hl.env("SDL_VIDEODRIVER", "wayland,x11")
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")
hl.env("MOZ_ENABLE_WAYLAND", "1")
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")     -- Qt-програми в кольорах теми (лише в Hyprland)

-- ~/.config/hypr/shim першим у PATH: там лише `fuzzel` (меню Quickshell у режимі quickshell) і `qs`
do
    local shim = os.getenv("HOME") .. "/.config/hypr/shim"
    local path = os.getenv("PATH") or "/usr/local/bin:/usr/bin:/bin"
    if not path:find(shim, 1, true) then hl.env("PATH", shim .. ":" .. path) end
end
