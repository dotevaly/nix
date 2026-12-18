#!/usr/bin/env bash
set -euo pipefail

REPO_URL="${NIX_REPO_URL:-https://github.com/dotevaly/nix.git}"
REPO_DIR="${NIX_REPO_DIR:-$HOME/nix}"

if [[ "$EUID" == 0 ]]; then
    printf 'ERROR: Run this as your regular user, not root.\n' >&2
    exit 1
fi

run_git() {
    if command -v git >/dev/null 2>&1; then
        git "$@"
    else
        nix --extra-experimental-features "nix-command flakes" \
            shell nixpkgs#git -c git "$@"
    fi
}

if [[ ! -d "$REPO_DIR/.git" ]]; then
    if [[ -e "$REPO_DIR" ]]; then
        printf 'ERROR: %s already exists and is not a git repository.\n' "$REPO_DIR" >&2
        exit 1
    fi

    printf 'Cloning %s into %s...\n' "$REPO_URL" "$REPO_DIR"
    run_git clone "$REPO_URL" "$REPO_DIR"
else
    printf 'Using existing repository at %s\n' "$REPO_DIR"
fi

exec bash "$REPO_DIR/tools/setup.sh" "$@"
