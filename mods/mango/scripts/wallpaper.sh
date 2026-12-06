#!/usr/bin/env bash
set -euo pipefail

# Ensure consistent execution from GUI applications and keybinds.
export PATH="/run/current-system/sw/bin:/etc/profiles/per-user/$(id -un)/bin:$PATH"


# Read the shared WallAss wallpaper directory.
if [[ -z "${WALL_DIR:-}" ]]; then
  WALLASS_CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}/wallass/config.toml"

  if [[ -f "$WALLASS_CONFIG" ]]; then
    WALL_DIR=$(python3 - "$WALLASS_CONFIG" <<'PYTHON'
import os
import sys
import tomllib

with open(sys.argv[1], "rb") as file:
    config = tomllib.load(file)

directory = config.get(
    "wallpaper_dir",
    "~/Nextcloud/Images/Wallpapers"
)

print(os.path.abspath(os.path.expanduser(directory)))
PYTHON
    )
  else
    WALL_DIR="$HOME/Nextcloud/Images/Wallpapers"
  fi
fi

if [[ ! -d "$WALL_DIR" ]]; then
  echo "Wallpaper directory not found: $WALL_DIR" >&2
  exit 1
fi

WALL_DIR=$(realpath -- "$WALL_DIR")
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
    -print0 | xargs -0 -r realpath -z -- | sort -zu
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

# Start wallpaper daemon only if IPC is unavailable.
if ! awww query >/dev/null 2>&1; then
  LOG_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/awww"
  mkdir -p "$LOG_DIR"

  awww-daemon 9>&- >"$LOG_DIR/daemon.log" 2>&1 &

  for attempt in {1..30}; do
    if awww query >/dev/null 2>&1; then
      break
    fi

    sleep 0.1
  done

  if ! awww query >/dev/null 2>&1; then
    echo "Awww daemon unavailable" >&2
    cat "$LOG_DIR/daemon.log" >&2
    exit 1
  fi
fi

# Apply wallpaper
if [[ -x /run/current-system/sw/bin/wallpaper-transition ]] &&
   [[ "${1:-next}" != "restore" ]]; then
  /run/current-system/sw/bin/wallpaper-transition "$current" "$selected" || \
    awww img "$selected" \
      --transition-type fade \
      --transition-duration 0.7
else
  awww img "$selected" \
    --transition-type fade \
    --transition-duration 0.7
fi

# Persist only after successful application
printf '%s\n' "$selected" >"$STATE_FILE.tmp"
mv -f "$STATE_FILE.tmp" "$STATE_FILE"

# Synchronise the lockscreen wallpaper.
if command -v veila-wallpaper-sync >/dev/null 2>&1; then
  veila-wallpaper-sync "$selected" || {
    echo "Veila wallpaper synchronisation failed" >&2
  }
fi


# Generate colors without letting pywal set the wallpaper
if command -v wal >/dev/null 2>&1; then
  wal -n -s -t -e -i "$selected" -q
fi

# Optional desktop theme integration
if [[ -x "$THEME_HOOK" ]]; then
  "$THEME_HOOK" "$selected"
fi

echo "wallpaper: $selected"
