#!/usr/bin/env bash

# Import the Wayland session environment.
dbus-update-activation-environment --systemd \
    WAYLAND_DISPLAY DISPLAY XDG_CURRENT_DESKTOP \
    XDG_SESSION_TYPE XDG_SESSION_ID

# Complete KWallet PAM initialisation outside Plasma.
if [ -n "${PAM_KWALLET5_LOGIN:-}" ]; then
    systemctl --user import-environment PAM_KWALLET5_LOGIN
    systemctl --user start plasma-kwallet-pam.service || true
fi

# Restore the lockscreen wallpaper configuration.
if command -v veila-wallpaper-sync >/dev/null 2>&1; then
    veila-wallpaper-sync
fi

# Start Veila's idle and sleep watcher.
if command -v veila >/dev/null 2>&1; then
    systemctl --user restart veila.service
fi

THEME="${XDG_CACHE_HOME:-$HOME/.cache}/mango-theme"

mkdir -p "$THEME"

"$HOME/.config/mango/scripts/wallpaper-theme.sh"

waybar &
mako &

# Start display power management.
if command -v desktop-idle >/dev/null 2>&1; then
    desktop-idle &
fi

"$HOME/.config/mango/scripts/wallpaper.sh" restore || true

wait
