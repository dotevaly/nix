#!/usr/bin/env bash
set -euo pipefail

old="${1:-}"
new="${2:?Missing target wallpaper}"

effect="${WALLPAPER_EFFECT:-layered}"
fallback="${WALLPAPER_FALLBACK_EFFECT:-fade}"

fps="${WALLPAPER_TRANSITION_FPS:-60}"

out_duration="${WALLPAPER_FOREGROUND_OUT:-0.35}"
bg_duration="${WALLPAPER_BACKGROUND_DURATION:-0.65}"
in_duration="${WALLPAPER_FOREGROUND_IN:-0.45}"

bg_effect="${WALLPAPER_BACKGROUND_EFFECT:-fade}"

apply_image() {
    awww img "$1" \
        --transition-type "$2" \
        --transition-duration "$3" \
        --transition-fps "$fps"
}

fallback_transition() {
    echo "[wallpaper-effects] Using fallback: $fallback" >&2
    apply_image "$new" "$fallback" 0.7
}

if [[ "$effect" != "layered" ]]; then
    apply_image "$new" "$effect" 0.7
    exit
fi

if [[ -z "$old" || ! -f "$old" || "$old" == "$new" ]]; then
    fallback_transition
    exit
fi

if [[ "${old,,}" == *.gif || "${new,,}" == *.gif ]]; then
    fallback_transition
    exit
fi

# Look up cached backgrounds without loading inference models.
if ! old_layers=$(wallpaper-preprocess --lookup "$old"); then
    fallback_transition
    exit
fi

if ! new_layers=$(wallpaper-preprocess --lookup "$new"); then
    fallback_transition
    exit
fi

echo "[wallpaper-effects] Layered transition activated" >&2

# Create intermediate wallpaper with the old subject
# composited onto the new background.

runtime_dir="${XDG_RUNTIME_DIR:-/tmp}"
work_dir=$(mktemp -d "$runtime_dir/wallpaper-effects.XXXXXX")

trap 'rm -rf -- "$work_dir"' EXIT

composite="$work_dir/composite.png"

if ! wallpaper-composite \
    "$old_layers/foreground.png" \
    "$new_layers/background.png" \
    "$composite"; then
    fallback_transition
    exit
fi

# Phase 1: change scenery while retaining the old subject.
echo "[wallpaper-effects] Transitioning background" >&2

apply_image \
    "$composite" \
    "$bg_effect" \
    "$bg_duration" || {
        fallback_transition
        exit
    }

sleep "$bg_duration"

# Phase 2: crossfade the old subject into the new subject.
echo "[wallpaper-effects] Transitioning foreground" >&2

apply_image \
    "$new" \
    fade \
    "$in_duration" || {
        fallback_transition
        exit
    }

sleep "$in_duration"
