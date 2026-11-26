#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

ensure_tools "$ROOT/tools/modules.sh" "$@"

REGISTRY="$ROOT/tools/modules.json"
HOST="${NIX_HOST:-$(hostname)}"

[[ -f "$REGISTRY" ]] ||
    die "Module registry missing: $REGISTRY"

browse_modules() {
    local choice id

    choice=$(
        jq -r '.[] | "\(.id) | \(.name)"' "$REGISTRY" |
            gum filter --placeholder "Search available modules..."
    ) || return 0

    id="${choice%% |*}"

    jq -r --arg id "$id" '
        .[] | select(.id == $id) |
        "\n\(.name)\n" +
        "Category: \(.category)\n\n" +
        "\(.description)\n\n" +
        "Dependencies: " +
        (if (.requires | length) == 0
         then "None"
         else (.requires | join(", "))
         end) +
        "\n\nEnable with:\n" +
        "my.\(.id).enable = true;\n"
    ' "$REGISTRY"
}

current_modules() {
    local config

    config=$(
        "${NIX[@]}" eval \
            "$ROOT#nixosConfigurations.$HOST.config.my" \
            --apply 'mods:
                builtins.mapAttrs
                    (name: value:
                        if builtins.isAttrs value
                        then value.enable or false
                        else false)
                    mods' \
            --json
    ) || {
        warn "Could not evaluate modules for $HOST"
        return 1
    }

    printf '\n=== Modules on %s ===\n\n' "$HOST"

    while IFS=$'\t' read -r id name; do
        if jq -e --arg id "$id" \
            '.[$id] == true' <<< "$config" >/dev/null; then
            printf '\033[32m[ON] \033[0m %s\n' "$name"
        else
            printf '\033[90m[OFF]\033[0m %s\n' "$name"
        fi
    done < <(
        jq -r '.[] | [.id, .name] | @tsv' "$REGISTRY"
    )
}

resolve_dependencies() {
    local selected="$1"
    local id dependency changed

    while true; do
        changed=false

        while IFS= read -r id; do
            [[ -n "$id" ]] || continue

            while IFS= read -r dependency; do
                [[ -n "$dependency" ]] || continue

                if ! grep -Fxq "$dependency" <<< "$selected"; then
                    selected+=$'\n'"$dependency"
                    changed=true
                fi
            done < <(
                jq -r --arg id "$id" '
                    .[] |
                    select(.id == $id) |
                    .requires[]
                ' "$REGISTRY"
            )
        done <<< "$selected"

        [[ "$changed" == true ]] || break
    done

    printf '%s\n' "$selected" |
        sed '/^$/d' |
        sort -u
}

generate_profile() {
    local profile defaults selected resolved id
    local all=()

    profile=$(gum choose \
        --header "Select machine profile" \
        minimal laptop workstation server) || return 0

    defaults=$(
        jq -r --arg profile "$profile" '
            [.[] |
            select(.profiles | index($profile)) |
            .id] | join(",")
        ' "$REGISTRY"
    )

    mapfile -t all < <(
        jq -r '.[].id' "$REGISTRY"
    )

    selected=$(gum choose \
        --no-limit \
        --selected="$defaults" \
        --header "Select application modules" \
        "${all[@]}") || return 0

    resolved=$(resolve_dependencies "$selected")

    printf '\n=== Generated configuration ===\n\n'
    printf 'my = {\n'

    while IFS= read -r id; do
        [[ -n "$id" ]] || continue
        printf '  %s.enable = true;\n' "$id"
    done <<< "$resolved"

    if grep -Fxq virtualisation <<< "$resolved"; then
        printf '  virtualisation.libvirt.enable = true;\n'
        printf '  virtualisation.containers.enable = true;\n'
    fi

    if grep -Fxq ai <<< "$resolved"; then
        printf '  ai.backend = "cpu";\n'
    fi

    printf '};\n\n'

    info "Required module dependencies included."
    info "No configuration files have been modified."
}

while true; do
    choice=$(gum choose \
        --header "NIX-VER | Application modules" \
        "Show current host modules" \
        "Browse available modules" \
        "Generate profile configuration" \
        "Back") || exit 0

    case "$choice" in
        "Show current host modules")
            current_modules || warn "Module inspection failed."
            ;;
        "Browse available modules")
            browse_modules
            ;;
        "Generate profile configuration")
            generate_profile
            ;;
        "Back")
            exit 0
            ;;
    esac

    pause
done
