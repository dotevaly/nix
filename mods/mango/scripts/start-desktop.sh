#!/usr/bin/env bash

# Complete KWallet PAM initialisation outside Plasma.
if [ -n "${PAM_KWALLET5_LOGIN:-}" ]; then
    dbus-update-activation-environment --systemd \
        WAYLAND_DISPLAY DISPLAY XDG_CURRENT_DESKTOP \
        XDG_SESSION_TYPE 2>/dev/null || true

    systemctl --user import-environment PAM_KWALLET5_LOGIN

    systemctl --user start plasma-kwallet-pam.service || true
fi


THEME="${XDG_CACHE_HOME:-$HOME/.cache}/mango-theme"

mkdir -p "$THEME"

"$HOME/.config/mango/scripts/wallpaper-theme.sh"

waybar &
mako &

"$HOME/.config/mango/scripts/wallpaper.sh" restore || true

wait
