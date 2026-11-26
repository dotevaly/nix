#!/usr/bin/env bash

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
NIX=(nix --extra-experimental-features "nix-command flakes")

cd "$ROOT" || exit 1

info() {
    printf '\033[1;36m[INFO]\033[0m %s\n' "$*"
}

success() {
    printf '\033[1;32m[OK]\033[0m %s\n' "$*"
}

warn() {
    printf '\033[1;33m[WARN]\033[0m %s\n' "$*" >&2
}

die() {
    printf '\033[1;31m[ERROR]\033[0m %s\n' "$*" >&2
    exit 1
}

ensure_tools() {
    local missing=()

    for tool in gum jq; do
        command -v "$tool" >/dev/null 2>&1 ||
            missing+=("nixpkgs#$tool")
    done

    if ((${#missing[@]})); then
        exec "${NIX[@]}" shell \
            --inputs-from "$ROOT" \
            "${missing[@]}" \
            -c bash "$@"
    fi
}

confirm() {
    gum confirm "$*"
}

valid_hostname() {
    [[ "$1" =~ ^[a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?$ ]]
}

valid_username() {
    [[ "$1" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]]
}

require_nonroot() {
    [[ "$EUID" != 0 ]] ||
        die "Run this as a regular user, not root."
}

nix_string() {
    jq -nr --arg value "$1" '$value | @json' |
        sed 's/\${/\\${/g'
}

registered_hosts() {
    "${NIX[@]}" eval \
        "$ROOT#nixosConfigurations" \
        --apply builtins.attrNames \
        --json |
        jq -r '.[]'
}

validate_host() {
    valid_hostname "$1" ||
        die "Invalid hostname: $1"

    info "Evaluating host $1"

    "${NIX[@]}" eval \
        "$ROOT#nixosConfigurations.$1.config.system.build.toplevel.drvPath" \
        --raw

    printf '\n'
}

build_host() {
    valid_hostname "$1" ||
        die "Invalid hostname: $1"

    nixos-rebuild build --flake "$ROOT#$1"
}

pause() {
    printf '\n'
    read -r -p "Press Enter to continue..." _ || true
}
