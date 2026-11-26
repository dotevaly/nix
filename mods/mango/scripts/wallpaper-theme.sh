#!/usr/bin/env bash
set -euo pipefail

WAL="${XDG_CACHE_HOME:-$HOME/.cache}/wal"
THEME="${XDG_CACHE_HOME:-$HOME/.cache}/mango-theme"

mkdir -p "$THEME"

# Read a Pywal colour, falling back to the default palette.
colour() {
    local value
    value=$(jq -r "$1 // empty" "$WAL/colors.json" 2>/dev/null || true)

    if [[ "$value" =~ ^#[0-9a-fA-F]{6}$ ]]; then
        printf '%s' "$value"
    else
        printf '%s' "$2"
    fi
}

background=$(colour '.special.background' '#000000')
foreground=$(colour '.special.foreground' '#dddddd')

color1=$(colour '.colors.color1' '#ff5555')
color2=$(colour '.colors.color2' '#81c995')
color3=$(colour '.colors.color3' '#e5c07b')
color4=$(colour '.colors.color4' '#7eb5e6')
color5=$(colour '.colors.color5' '#bc9ddd')
color6=$(colour '.colors.color6' '#a8c7fa')
color8=$(colour '.colors.color8' '#444444')
color13=$(colour '.colors.color13' '#d6a9f0')

# Mango uses 0xRRGGBBAA instead of CSS hex colours.
rgba() {
    printf '0x%s%s' "${1#\#}" "${2:-ff}"
}

# ========================================
# Mango window borders
# ========================================

cat > "$THEME/mango.conf.tmp" <<MANGO
root_color=0x080808ff
border_color=$(rgba "$color8")
focus_color=$(rgba "$color13")
urgent_color=$(rgba "$color1")
drop_color=$(rgba "$color2" 55)
split_color=$(rgba "$color3")
maximized_screen_color=$(rgba "$color2")
scratchpad_color=$(rgba "$color4")
global_color=$(rgba "$color5")
overlay_color=$(rgba "$color6")
MANGO

mv "$THEME/mango.conf.tmp" "$THEME/mango.conf"

# ========================================
# Waybar colours
# ========================================

cat > "$THEME/waybar.css.tmp" <<WAYBAR
@define-color background #000000;
@define-color foreground $foreground;
@define-color accent $color13;
@define-color muted $color8;
@define-color selected $background;
@define-color critical $color1;
@define-color success $color2;
@define-color warning $color3;
@define-color secondary $color4;
@define-color accent_alt $color6;
WAYBAR

mv "$THEME/waybar.css.tmp" "$THEME/waybar.css"

# ========================================
# Mako notifications
# ========================================

cat > "$THEME/mako.conf.tmp" <<MAKO
background-color=${background}ee
text-color=${foreground}ff
border-color=${color13}ff
progress-color=over ${color5}ff
MAKO

mv "$THEME/mako.conf.tmp" "$THEME/mako.conf"


# ========================================
# Rofi colours
# ========================================

cat > "$THEME/rofi.rasi.tmp" <<ROFI
* {
    background:   #000000;
    foreground:   $foreground;
    accent:       $color13;
    surface:      $background;
    muted:        $color8;
    border-color: $color13;
    urgent:       $color1;
}
ROFI

mv "$THEME/rofi.rasi.tmp" "$THEME/rofi.rasi"

# ========================================
# Reload running applications

# ========================================

if pgrep -u "$(id -u)" -x mango >/dev/null; then
    mmsg dispatch reload_config || true
fi

if pgrep -u "$(id -u)" -x waybar >/dev/null; then
    pkill -USR2 -u "$(id -u)" -x waybar || true
fi

if pgrep -u "$(id -u)" -x mako >/dev/null; then
    makoctl reload || true
fi

echo "Mango desktop theme updated."
