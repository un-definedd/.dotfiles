-- Cursor
hl.env("XCURSOR_SIZE", "24")

-- XDG Desktop Portal
hl.env("XDG_CURRENT_DESKTOP", "Hyprland")
hl.env("XDG_SESSION_TYPE", "wayland")
hl.env("XDG_SESSION_DESKTOP", "Hyprland")

-- GTK
-- TODO: manual review — malformed env on line 24: GDK_BACKEND,wayland,x11,*

-- QT
hl.env("QT_QPA_PLATFORM", "wayland;xcb")
hl.env("QT_AUTO_SCREEN_SCALE_FACTOR", "1")
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")
hl.env("QT_WAYLAND_DISABLE_WINDOWDECORATION", "1")

-- OZONE
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")
hl.env("OZONE_PLATFORM", "wayland")

-- NVIDIA
-- env = NVD_BACKEND,direct
-- env = GBM_BACKEND,nvidia-drm
-- env = LIBVA_DRIVER_NAME,nvidia
-- env = __GLX_VENDOR_LIBRARY_NAME,nvidia
-- env = __GL_VRR_ALLOWED,1
-- env = AQ_DRM_DEVICES,/dev/dri/card0:/dev/dri/card1
