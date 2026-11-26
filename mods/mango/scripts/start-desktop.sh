#!/usr/bin/env bash

THEME="${XDG_CACHE_HOME:-$HOME/.cache}/mango-theme"

mkdir -p "$THEME"

"$HOME/.config/mango/scripts/wallpaper-theme.sh"

waybar &
mako &

"$HOME/.config/mango/scripts/wallpaper.sh" restore || true

wait
