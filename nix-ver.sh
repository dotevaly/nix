#!/usr/bin/env bash
set -euo pipefail

VERSION="0.1.0"

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
HOST="${NIX_HOST:-$(hostname)}"

cd "$ROOT"

NIX=(nix --extra-experimental-features "nix-command flakes")

die() {
    printf 'ERROR: %s\n' "$*" >&2
    exit 1
}

confirm() {
    if command -v gum >/dev/null 2>&1; then
        gum confirm "$*"
    else
        read -r -p "$* [y/N] " answer
        [[ "$answer" =~ ^[Yy]$ ]]
    fi
}

ensure_gum() {
    if ! command -v gum >/dev/null 2>&1; then
        exec "${NIX[@]}" shell \
            --inputs-from "$ROOT" \
            nixpkgs#gum \
            -c bash "$ROOT/nix-ver.sh" "$@"
    fi
}

check_host() {
    "${NIX[@]}" eval \
        "$ROOT#nixosConfigurations" \
        --apply builtins.attrNames \
        --json |
        grep -Fq "\"$HOST\"" ||
        die "Host '$HOST' is not registered."
}

rebuild() {
    local action="$1"

    check_host

    if [[ "$action" == "build" ]]; then
        nixos-rebuild build --flake "$ROOT#$HOST"
        return
    fi

    confirm "Run '$action' for $HOST?" || return 0

    sudo nixos-rebuild "$action" \
        --flake "$ROOT#$HOST"
}

doctor() {
    printf '\n=== NIX-VER DIAGNOSTICS ===\n\n'

    printf 'Version:    %s\n' "$VERSION"
    printf 'Hostname:   %s\n' "$HOST"
    printf 'User:       %s\n' "$(id -un)"
    printf 'Repository: %s\n' "$ROOT"
    printf 'Kernel:     %s\n' "$(uname -r)"
    printf 'Platform:   %s\n' "$(uname -m)"

    printf '\n=== Git ===\n'
    git status --short --branch

    printf '\n=== Registered hosts ===\n'
    "${NIX[@]}" eval \
        "$ROOT#nixosConfigurations" \
        --apply builtins.attrNames \
        --json

    printf '\n\n=== Storage ===\n'
    df -h / /nix/store

    printf '\n=== Graphics hardware ===\n'
    if command -v lspci >/dev/null 2>&1; then
        lspci | grep -Ei 'VGA|3D|Display|Processing accelerators' || true
    fi

    printf '\n=== Failed services ===\n'
    systemctl --failed --no-pager

    printf '\n=== System generations ===\n'
    nixos-rebuild list-generations
}

audit() {
    printf '\n=== Personal configuration references ===\n'

    git grep -nE \
        '(/home/eva|users\.eva|owner = "eva"|user = "eva")' \
        -- '*.nix' '*.conf' '*.rasi' '*.py' '*.sh' \
        ':!nix-ver.sh' || true

    printf '\n=== Tracked secret-related files ===\n'

    git ls-files |
        grep -Ei '(^|/)(secrets|private|keys)(/|$)|\.sops\.yaml$|\.pem$|\.key$' ||
        true

    printf '\n=== Untracked files ===\n'
    git ls-files --others --exclude-standard
}

update() {
    confirm "Update all flake inputs?" || return 0

    "${NIX[@]}" flake update

    printf '\nReview the lockfile changes before rebuilding.\n'
    git diff --stat
}

rollback() {
    confirm "Activate the previous system generation?" || return 0
    sudo nixos-rebuild switch --rollback
}

help_menu() {
    cat <<HELP
NIX-VER $VERSION

Usage: ./nix-ver.sh [command]

Commands:
  menu          Open interactive management interface
  build         Build current host without activating
  rebuild       Build and activate current host
  boot          Build and activate on next boot
  test          Activate without changing boot default
  update        Update flake inputs
  rollback      Restore previous system generation
  generations   List system generations
  hosts         List registered hosts
  doctor        Show system diagnostics
  audit         Find non-portable configuration references
  new-host      Run machine onboarding wizard
  secrets       Configure encrypted secrets
  export        Create clean public configuration
  help          Show this help

Environment:
  NIX_HOST      Override the selected flake hostname

Examples:
  ./nix-ver.sh rebuild
  NIX_HOST=Agony ./nix-ver.sh build
  ./nix-ver.sh doctor

HELP
}

run_tool() {
    local tool="$1"
    shift

    [[ -f "$ROOT/tools/$tool.sh" ]] ||
        die "The $tool module has not been implemented yet."

    bash "$ROOT/tools/$tool.sh" "$@"
}

menu() {
    ensure_gum menu

    while true; do
        clear

        gum style \
            --foreground 141 \
            --border rounded \
            --padding "1 3" \
            "NIX-VER $VERSION" \
            "Host: $HOST" \
            "Repository: $ROOT"

        choice="$(gum choose \
            --header "Configuration management" \
            "Rebuild current system" \
            "Build without activating" \
            "Update flake inputs" \
            "System generations" \
            "Rollback system" \
            "Register new machine" \
            "Configure encrypted secrets" \
            "Export public configuration" \
            "Portability audit" \
            "System diagnostics" \
            "Help" \
            "Exit")" || return 0

        case "$choice" in
            "Rebuild current system") rebuild switch ;;
            "Build without activating") rebuild build ;;
            "Update flake inputs") update ;;
            "System generations") nixos-rebuild list-generations ;;
            "Rollback system") rollback ;;
            "Register new machine") run_tool setup ;;
            "Configure encrypted secrets") run_tool secrets ;;
            "Export public configuration") run_tool export ;;
            "Portability audit") audit ;;
            "System diagnostics") doctor ;;
            "Help") help_menu ;;
            "Exit") return 0 ;;
        esac

        printf '\n'
        gum input --placeholder "Press Enter to return" >/dev/null || true
    done
}

case "${1:-menu}" in
    menu) menu ;;
    build) rebuild build ;;
    rebuild|switch) rebuild switch ;;
    boot) rebuild boot ;;
    test) rebuild test ;;
    update) update ;;
    rollback) rollback ;;
    generations) nixos-rebuild list-generations ;;
    hosts)
        "${NIX[@]}" eval \
            "$ROOT#nixosConfigurations" \
            --apply builtins.attrNames \
            --json
        ;;
    doctor) doctor ;;
    audit) audit ;;
    new-host) run_tool setup ;;
    secrets) run_tool secrets ;;
    export) run_tool export ;;
    help|-h|--help) help_menu ;;
    *) die "Unknown command: $1" ;;
esac
