#!/usr/bin/env bash
set -euo pipefail

WALL_DIR="${WALL_DIR:-$HOME/Nextcloud/Images/Wallpapers}"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/wallpaper"
STATE_FILE="$STATE_DIR/current"
LOCK_FILE="$STATE_DIR/lock"
THEME_HOOK="${XDG_CONFIG_HOME:-$HOME/.config}/mango/scripts/wallpaper-theme.sh"

mkdir -p "$STATE_DIR"
exec 9>"$LOCK_FILE"
flock 9

mapfile -d '' -t wallpapers < <(
  find "$WALL_DIR" -type f \
    \( -iname '*.png' -o -iname '*.jpg' \
    -o -iname '*.jpeg' -o -iname '*.webp' \
    -o -iname '*.gif' \) \
    -print0 | sort -z
)

((${#wallpapers[@]})) || {
  echo "no wallpapers found in $WALL_DIR" >&2
  exit 1
}

current=""
[[ -f "$STATE_FILE" ]] && current=$(cat "$STATE_FILE")

index=-1
for i in "${!wallpapers[@]}"; do
  if [[ "${wallpapers[i]}" == "$current" ]]; then
    index=$i
    break
  fi
done

case "${1:-next}" in
next)
  index=$(((index + 1) % ${#wallpapers[@]}))
  ;;
prev)
  index=$(((index - 1 + ${#wallpapers[@]}) % ${#wallpapers[@]}))
  ;;
random)
  index=$((RANDOM % ${#wallpapers[@]}))
  ;;
restore)
  if ((index < 0)); then
    index=0
  fi
  ;;
set)
  [[ -n "${2:-}" ]] || {
    echo "usage: $0 set /path/to/image" >&2
    exit 1
  }
  target=$(realpath -- "$2")
  index=-1
  for i in "${!wallpapers[@]}"; do
    if [[ "${wallpapers[i]}" == "$target" ]]; then
      index=$i
      break
    fi
  done
  ((index >= 0)) || {
    echo "image not found in wallpaper folder" >&2
    exit 1
  }
  ;;
current)
  printf '%s\n' "$current"
  exit 0
  ;;
*)
  echo "usage: $0 {next|prev|random|restore|set|current}" >&2
  exit 1
  ;;
esac

selected="${wallpapers[index]}"

# Start wallpaper daemon if necessary
if ! pgrep -u "$(id -u)" -x awww-daemon >/dev/null; then
  awww-daemon >/dev/null 2>&1 &
  sleep 0.5
fi

# Apply wallpaper
awww img "$selected" \
  --transition-type fade \
  --transition-duration 0.7

# Persist only after successful application
printf '%s\n' "$selected" >"$STATE_FILE.tmp"
mv -f "$STATE_FILE.tmp" "$STATE_FILE"

# Generate colors without letting pywal set the wallpaper
if command -v wal >/dev/null 2>&1; then
  wal -n -i "$selected" -q
fi

# Optional desktop theme integration
if [[ -x "$THEME_HOOK" ]]; then
  "$THEME_HOOK" "$selected"
fi

echo "wallpaper: $selected"
