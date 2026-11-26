#!/usr/bin/env bash
set -euo pipefail

ROOT="$(realpath "$(dirname "${BASH_SOURCE[0]}")/..")"
TARGET="/etc/nixos"

if [[ "$EUID" == 0 ]]; then
    echo "Run this as your normal user, not root."
    exit 1
fi

if [[ ! -f "$ROOT/flake.nix" ]]; then
    echo "No flake.nix found in $ROOT"
    exit 1
fi

if [[ "$(realpath -m "$TARGET")" == "$ROOT" ]]; then
    echo "Configuration link already set up."
    exit 0
fi

if [[ "$ROOT" == "$TARGET/"* ]]; then
    echo "Repository must be outside /etc/nixos."
    exit 1
fi

BACKUP="${TARGET}.backup-$(date +%Y%m%d-%H%M%S)"

echo "Repository: $ROOT"
echo "Symlink:    $TARGET"
echo "Backup:     $BACKUP"
echo
echo "Only proceed after validating the new configuration."

read -r -p "Continue? [y/N] " answer
[[ "$answer" =~ ^[Yy]$ ]] || exit 0

sudo -v

if sudo test -e "$BACKUP" || sudo test -L "$BACKUP"; then
    echo "Backup destination already exists."
    exit 1
fi

moved=false

if [[ -e "$TARGET" || -L "$TARGET" ]]; then
    sudo mv -T -- "$TARGET" "$BACKUP"
    moved=true
fi

if ! sudo ln -sT -- "$ROOT" "$TARGET"; then
    echo "Failed to create symlink."

    if [[ "$moved" == true ]]; then
        sudo mv -T -- "$BACKUP" "$TARGET"
    fi

    exit 1
fi

echo
echo "Configuration symlink created:"
ls -ld "$TARGET"

if [[ "$moved" == true ]]; then
    echo "Original configuration preserved at $BACKUP"
fi
