#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
cd "$ROOT"

NIX=(nix --extra-experimental-features "nix-command flakes")
NIX_EDIT="$ROOT/tools/lib/nix-edit.py"

die() {
    printf 'ERROR: %s\n' "$*" >&2
    exit 1
}

[[ "$EUID" != 0 ]] || die "Run as your regular user."

missing=()

for tool in gum jq git python3 diff; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        case "$tool" in
            diff) missing+=("nixpkgs#diffutils") ;;
            *) missing+=("nixpkgs#$tool") ;;
        esac
    fi
done

if ((${#missing[@]})); then
    exec "${NIX[@]}" shell \
        --inputs-from "$ROOT" \
        "${missing[@]}" \
        -c bash "$ROOT/tools/edit.sh" "$@"
fi

source "$ROOT/tools/hardware.sh"
source "$ROOT/tools/modules.sh"

# Discover registered hosts from the flake
registered_json=$(
    "${NIX[@]}" eval \
        "$ROOT#nixosConfigurations" \
        --apply builtins.attrNames \
        --json
)

mapfile -t registered_hosts < <(jq -r '.[]' <<< "$registered_json")

if ((${#registered_hosts[@]} == 0)); then
    die "No hosts found in hosts/."
fi

gum style \
    --foreground 141 \
    --border rounded \
    --padding "1 3" \
    "NIX-VER" \
    "Edit existing host configuration"

# Pick target host (from CLI arg or interactive picker)
host=""
if (($# >= 1)); then
    requested="$1"
    for h in "${registered_hosts[@]}"; do
        if [[ "${h,,}" == "${requested,,}" ]]; then
            host="$h"
            break
        fi
    done
    [[ -n "$host" ]] || die "Unknown host: $requested (available: ${registered_hosts[*]})"
else
    current_host="$(hostname -s)"
    default_host="${registered_hosts[0]}"
    for h in "${registered_hosts[@]}"; do
        if [[ "${h,,}" == "${current_host,,}" ]]; then
            default_host="$h"
            break
        fi
    done

    host=$(gum choose \
        --header "Select host to edit" \
        --selected="$default_host" \
        "${registered_hosts[@]}") || exit 0
fi

# Resolve hosts/<dir>/default.nix for the chosen hostname
resolve_host_file() {
    local target="$1"
    local candidate="$ROOT/hosts/${target,,}/default.nix"
    if [[ -f "$candidate" ]]; then
        printf '%s\n' "$candidate"
        return 0
    fi

    local f
    for f in "$ROOT"/hosts/*/default.nix; do
        [[ -f "$f" ]] || continue
        if grep -Eq "^[[:space:]]*networking\.hostName[[:space:]]*=[[:space:]]*\"${target}\"[[:space:]]*;" "$f"; then
            printf '%s\n' "$f"
            return 0
        fi
    done

    return 1
}

host_file="$(resolve_host_file "$host")" ||
    die "Could not locate default.nix for host $host under $ROOT/hosts/"

workdir="$(mktemp -d)"
trap 'rm -rf -- "$workdir"' EXIT

backup_nix="$workdir/original.nix"
work_nix="$workdir/working.nix"
state_file="$workdir/state.json"

cp "$host_file" "$backup_nix"
cp "$host_file" "$work_nix"

load_state() {
    "${NIX[@]}" eval --json \
        "$ROOT#nixosConfigurations.$host.config.my" \
        --apply '
          my: {
            user = {
              inherit (my.user) name home fullName timezone locale regionalLocale;
              keyboard = { inherit (my.user.keyboard) layout variant; };
            };
            modules = {
              shell = my.shell.enable;
              standard = my.standard.enable;
              fonts = my.fonts.enable;
              audio = my.audio.enable;
              kde = my.kde.enable;
              mango = my.mango.enable;
              kitty = my.kitty.enable;
              pywal = my.pywal.enable;
              librewolf = my.librewolf.enable;
              nextcloud = my.nextcloud.enable;
              media = my.media.enable;
              music = my.music.enable;
              sable = my.sable.enable;
              flatpak = my.flatpak.enable;
              engineering = my.engineering.enable;
              cad = my.cad.enable;
              development = my.development.enable;
              vscode = my.vscode.enable;
              networking = my.networking.enable;
              ai = my.ai.enable;
              virtualisation = my.virtualisation.enable;
              gaming = my.gaming.enable;
              lockscreen = my.lockscreen.enable;
              wallpaperEffects = my.wallpaperEffects.enable;
              wallass = my.wallass.enable;
              kwallet = my.kwallet.enable;
              plymouth = my.plymouth.enable;
            };
            vscode = { inherit (my.vscode) mutableExtensions; };
            ai = {
              backend = my.ai.backend;
              strata = my.ai.strata.enable;
              llamaCpp = my.ai.llamaCpp.enable;
              llamaCppBackend = if my.ai.llamaCpp.backend == null then "inherit" else my.ai.llamaCpp.backend;
              llamaCppServer = my.ai.llamaCpp.server.enable;
              openWebUI = my.ai.openWebUI.enable;
              intelNpu = my.ai.intelNpu.enable;
              cudaToolkit = my.ai.cudaToolkit.enable;
            };
            virtualisation = {
              libvirt = my.virtualisation.libvirt.enable;
              containers = my.virtualisation.containers.enable;
            };
            plymouth = {
              inherit (my.plymouth) theme quiet showDelay;
            };
            media = {
              video = my.media.video.enable;
              images = my.media.images.enable;
              editing = my.media.editing.enable;
              photography = my.media.photography.enable;
              utilities = my.media.utilities.enable;
            };
            gaming = {
              steam = my.gaming.steam.enable;
              protonGE = my.gaming.steam.protonGE;
              remotePlay = my.gaming.steam.remotePlay;
              localTransfer = my.gaming.steam.localTransfer;
              dedicatedServer = my.gaming.steam.dedicatedServer;
              launchers = my.gaming.launchers.enable;
              performance = my.gaming.performance.enable;
              native = my.gaming.native.enable;
              casual = my.gaming.casual.enable;
              controllers = my.gaming.controllers.enable;
            };
            lockscreen = {
              inherit (my.lockscreen) fingerprint idleTimeout lockBeforeSleep;
              wallpaper = my.lockscreen.wallpaper.enable;
            };
            kwallet = { inherit (my.kwallet) passwordLogin; };
            flatpak = {
              inherit (my.flatpak) autoUpdate updateInterval updateOnActivation strict;
            };
            wallpaperEffects = {
              inherit (my.wallpaperEffects) model resolution inpainting;
            };
            auth = {
              fingerprint = my.fingerprint.enable;
              howdy = my.howdy.enable;
              device = my.howdy.device;
              login = my.howdy.login.enable;
              lockscreen = my.howdy.lockscreen.enable;
              irEmitter = my.howdy.irEmitter.enable;
            };
            hardware = {
              intel = my.intel.enable;
              intelXe = my.intel.xe.enable;
              intelXeDeviceId = if my.intel.xe.enable then my.intel.xe.deviceId else "";
              amd = my.amd.enable;
              nvidia = my.nvidia.enable;
              intelBusId = if my.nvidia.enable then my.nvidia.intelBusId else "";
              amdgpuBusId = if my.nvidia.enable then my.nvidia.amdgpuBusId else "";
              nvidiaBusId = if my.nvidia.enable then my.nvidia.nvidiaBusId else "";
              thinkpad = my.thinkpad.enable;
              thinkpadBattery = my.thinkpad.battery.enable;
              thinkpadBatteryStart = my.thinkpad.battery.start;
              thinkpadBatteryStop = my.thinkpad.battery.stop;
            };
          }
        ' > "$state_file"
}

printf 'Loading current configuration for %s...\n' "$host"
load_state

apply_ops() {
    python3 "$NIX_EDIT" "$work_nix" --ops-stdin <<< "$1"
}

update_state() {
    local tmp="$workdir/state.tmp.json"
    jq "$@" "$state_file" > "$tmp"
    mv "$tmp" "$state_file"
}

state_get() {
    jq -r "$1" "$state_file"
}

bool_confirm() {
    local prompt="$1"
    local current="$2"
    local default_val="false"
    [[ "$current" == "true" ]] && default_val="true"

    local rc=0
    gum confirm --default="$default_val" "$prompt" || rc=$?
    if ((rc == 0)); then
        echo "true"
    elif ((rc == 1)); then
        echo "false"
    else
        return "$rc"
    fi
}

is_implied_by_selected() {
    local child="$1"
    local selected_list="$2"
    local pair parent implied
    for pair in "${MODULE_IMPLIED_DEFAULTS[@]}"; do
        parent="${pair%%:*}"
        implied="${pair#*:}"
        if [[ "$implied" == "$child" ]] && grep -Fxq "$parent" <<< "$selected_list"; then
            return 0
        fi
    done
    return 1
}

edit_modules() {
    local current_csv=""
    local mod
    for mod in "${ALL_MODULES[@]}"; do
        if [[ "$(state_get ".modules.$mod")" == "true" ]]; then
            if [[ -n "$current_csv" ]]; then
                current_csv+=",$mod"
            else
                current_csv="$mod"
            fi
        fi
    done

    local gum_args=(
        --no-limit
        --header "Toggle modules for $host (Space to toggle, Enter to apply)"
    )
    [[ -n "$current_csv" ]] && gum_args+=(--selected="$current_csv")

    local selected
    selected=$(gum choose "${gum_args[@]}" "${ALL_MODULES[@]}") || return 0

    if grep -Fxq "music" <<< "$selected" && ! grep -Fxq "audio" <<< "$selected"; then
        selected+=$'\n'"audio"
        printf 'Note: enabled audio (required by music).\n'
    fi

    local ops="[]"
    local was_enabled now_enabled force_false
    for mod in "${ALL_MODULES[@]}"; do
        was_enabled="$(state_get ".modules.$mod")"
        if grep -Fxq "$mod" <<< "$selected"; then
            now_enabled="true"
        else
            now_enabled="false"
        fi

        if [[ "$now_enabled" == "$was_enabled" ]]; then
            continue
        fi

        if [[ "$now_enabled" == "true" ]]; then
            ops=$(jq --arg m "$mod" \
                '. + [{op: "set", path: ["my", $m, "enable"], value: true}]' <<< "$ops")
            update_state --arg m "$mod" '.modules[$m] = true'
        else
            force_false="false"
            if is_implied_by_selected "$mod" "$selected"; then
                force_false="true"
            fi
            ops=$(jq --arg m "$mod" --argjson ff "$force_false" \
                '. + [{op: "disable_module", module: $m, force_false: $ff}]' <<< "$ops")
            update_state --arg m "$mod" '.modules[$m] = false'
        fi
    done

    if [[ "$(jq 'length' <<< "$ops")" -gt 0 ]]; then
        apply_ops "$ops"
    fi
}

edit_vscode_options() {
    local cur_mut new_mut
    cur_mut="$(state_get '.vscode.mutableExtensions')"
    new_mut="$(bool_confirm "Allow manually installed VS Code extensions (mutableExtensions)?" "$cur_mut")" || return 0

    if [[ "$new_mut" != "$cur_mut" ]]; then
        local ops
        ops=$(jq -n --argjson v "$new_mut" \
            '[{op: "set", path: ["my", "vscode", "mutableExtensions"], value: $v}]')
        apply_ops "$ops"
        update_state --argjson v "$new_mut" '.vscode.mutableExtensions = $v'
    fi
}

edit_ai_options() {
    local cur_backend cur_strata cur_llama cur_llama_backend cur_llama_server cur_webui cur_npu cur_cuda
    cur_backend="$(state_get '.ai.backend')"
    cur_strata="$(state_get '.ai.strata')"
    cur_llama="$(state_get '.ai.llamaCpp')"
    cur_llama_backend="$(state_get '.ai.llamaCppBackend')"
    cur_llama_server="$(state_get '.ai.llamaCppServer')"
    cur_webui="$(state_get '.ai.openWebUI')"
    cur_npu="$(state_get '.ai.intelNpu')"
    cur_cuda="$(state_get '.ai.cudaToolkit')"

    local new_backend
    new_backend=$(gum choose \
        --header "Default LLM acceleration backend" \
        --selected="$cur_backend" \
        cpu cuda rocm vulkan) || return 0

    local new_strata new_llama new_llama_backend="$cur_llama_backend" new_llama_server="$cur_llama_server"
    new_strata="$(bool_confirm "Enable Strata FHS environment (strata-fhs)?" "$cur_strata")" || return 0
    new_llama="$(bool_confirm "Enable llama.cpp runtime?" "$cur_llama")" || return 0
    if [[ "$new_llama" == "true" ]]; then
        new_llama_backend=$(gum choose \
            --header "llama.cpp acceleration backend ('inherit' uses default backend)" \
            --selected="$cur_llama_backend" \
            inherit cpu cuda rocm vulkan) || return 0
        new_llama_server="$(bool_confirm "Enable llama.cpp background HTTP server (llama-server on port 8081)?" "$cur_llama_server")" || return 0
    else
        new_llama_server="false"
    fi

    local new_webui new_npu new_cuda
    new_webui="$(bool_confirm "Enable local Open WebUI?" "$cur_webui")" || return 0
    new_npu="$(bool_confirm "Enable Intel NPU / OpenVINO support?" "$cur_npu")" || return 0
    new_cuda="$(bool_confirm "Enable CUDA development toolkit?" "$cur_cuda")" || return 0

    local ops="[]"
    [[ "$new_backend" != "$cur_backend" ]] && ops=$(jq --arg v "$new_backend" '. + [{op: "set", path: ["my", "ai", "backend"], value: $v}]' <<< "$ops")
    [[ "$new_strata" != "$cur_strata" ]] && ops=$(jq --argjson v "$new_strata" '. + [{op: "set", path: ["my", "ai", "strata", "enable"], value: $v}]' <<< "$ops")
    [[ "$new_llama" != "$cur_llama" ]] && ops=$(jq --argjson v "$new_llama" '. + [{op: "set", path: ["my", "ai", "llamaCpp", "enable"], value: $v}]' <<< "$ops")
    if [[ "$new_llama_backend" != "$cur_llama_backend" ]]; then
        if [[ "$new_llama_backend" == "inherit" ]]; then
            ops=$(jq '. + [{op: "unset", path: ["my", "ai", "llamaCpp", "backend"]}]' <<< "$ops")
        else
            ops=$(jq --arg v "$new_llama_backend" '. + [{op: "set", path: ["my", "ai", "llamaCpp", "backend"], value: $v}]' <<< "$ops")
        fi
    fi
    [[ "$new_llama_server" != "$cur_llama_server" ]] && ops=$(jq --argjson v "$new_llama_server" '. + [{op: "set", path: ["my", "ai", "llamaCpp", "server", "enable"], value: $v}]' <<< "$ops")
    [[ "$new_webui" != "$cur_webui" ]] && ops=$(jq --argjson v "$new_webui" '. + [{op: "set", path: ["my", "ai", "openWebUI", "enable"], value: $v}]' <<< "$ops")
    [[ "$new_npu" != "$cur_npu" ]] && ops=$(jq --argjson v "$new_npu" '. + [{op: "set", path: ["my", "ai", "intelNpu", "enable"], value: $v}]' <<< "$ops")
    [[ "$new_cuda" != "$cur_cuda" ]] && ops=$(jq --argjson v "$new_cuda" '. + [{op: "set", path: ["my", "ai", "cudaToolkit", "enable"], value: $v}]' <<< "$ops")

    if [[ "$(jq 'length' <<< "$ops")" -gt 0 ]]; then
        apply_ops "$ops"
        update_state \
            --arg b "$new_backend" \
            --argjson s "$new_strata" \
            --argjson l "$new_llama" \
            --arg lb "$new_llama_backend" \
            --argjson ls "$new_llama_server" \
            --argjson w "$new_webui" \
            --argjson n "$new_npu" \
            --argjson c "$new_cuda" \
            '.ai = {backend: $b, strata: $s, llamaCpp: $l, llamaCppBackend: $lb, llamaCppServer: $ls, openWebUI: $w, intelNpu: $n, cudaToolkit: $c}'
    fi
}

edit_virtualisation_options() {
    local cur_libvirt cur_containers new_libvirt new_containers
    cur_libvirt="$(state_get '.virtualisation.libvirt')"
    cur_containers="$(state_get '.virtualisation.containers')"

    new_libvirt="$(bool_confirm "Enable QEMU, KVM and libvirt?" "$cur_libvirt")" || return 0
    new_containers="$(bool_confirm "Enable rootless Podman containers?" "$cur_containers")" || return 0

    local ops="[]"
    [[ "$new_libvirt" != "$cur_libvirt" ]] && ops=$(jq --argjson v "$new_libvirt" '. + [{op: "set", path: ["my", "virtualisation", "libvirt", "enable"], value: $v}]' <<< "$ops")
    [[ "$new_containers" != "$cur_containers" ]] && ops=$(jq --argjson v "$new_containers" '. + [{op: "set", path: ["my", "virtualisation", "containers", "enable"], value: $v}]' <<< "$ops")

    if [[ "$(jq 'length' <<< "$ops")" -gt 0 ]]; then
        apply_ops "$ops"
        update_state --argjson l "$new_libvirt" --argjson c "$new_containers" \
            '.virtualisation = {libvirt: $l, containers: $c}'
    fi
}

edit_plymouth_options() {
    local cur_theme cur_quiet new_theme new_quiet
    cur_theme="$(state_get '.plymouth.theme')"
    cur_quiet="$(state_get '.plymouth.quiet')"

    new_theme=$(gum choose \
        --header "Plymouth boot splash theme" \
        --selected="$cur_theme" \
        mikuboot bgrt breeze spinner solar fade-in spinfinity tribar) || return 0

    new_quiet="$(bool_confirm "Suppress routine boot messages (quiet)?" "$cur_quiet")" || return 0

    local ops="[]"
    [[ "$new_theme" != "$cur_theme" ]] && ops=$(jq --arg v "$new_theme" '. + [{op: "set", path: ["my", "plymouth", "theme"], value: $v}]' <<< "$ops")
    [[ "$new_quiet" != "$cur_quiet" ]] && ops=$(jq --argjson v "$new_quiet" '. + [{op: "set", path: ["my", "plymouth", "quiet"], value: $v}]' <<< "$ops")

    if [[ "$(jq 'length' <<< "$ops")" -gt 0 ]]; then
        apply_ops "$ops"
        update_state --arg t "$new_theme" --argjson q "$new_quiet" \
            '.plymouth.theme = $t | .plymouth.quiet = $q'
    fi
}

edit_media_options() {
    local categories=(video images editing photography utilities)
    local cur_csv="" cat
    for cat in "${categories[@]}"; do
        if [[ "$(state_get ".media.$cat")" == "true" ]]; then
            cur_csv="${cur_csv:+$cur_csv,}$cat"
        fi
    done

    local gum_args=(--no-limit --header "Media sub-modules")
    [[ -n "$cur_csv" ]] && gum_args+=(--selected="$cur_csv")

    local selected
    selected=$(gum choose "${gum_args[@]}" "${categories[@]}") || return 0

    local ops="[]" was now
    for cat in "${categories[@]}"; do
        was="$(state_get ".media.$cat")"
        if grep -Fxq "$cat" <<< "$selected"; then now="true"; else now="false"; fi
        if [[ "$now" != "$was" ]]; then
            ops=$(jq --arg c "$cat" --argjson v "$now" \
                '. + [{op: "set", path: ["my", "media", $c, "enable"], value: $v}]' <<< "$ops")
            update_state --arg c "$cat" --argjson v "$now" '.media[$c] = $v'
        fi
    done

    if [[ "$(jq 'length' <<< "$ops")" -gt 0 ]]; then
        apply_ops "$ops"
    fi
}

edit_gaming_options() {
    local items=(steam protonGE remotePlay localTransfer dedicatedServer launchers performance native casual controllers)
    local cur_csv="" item
    for item in "${items[@]}"; do
        if [[ "$(state_get ".gaming.$item")" == "true" ]]; then
            cur_csv="${cur_csv:+$cur_csv,}$item"
        fi
    done

    local gum_args=(--no-limit --header "Gaming sub-modules")
    [[ -n "$cur_csv" ]] && gum_args+=(--selected="$cur_csv")

    local selected
    selected=$(gum choose "${gum_args[@]}" "${items[@]}") || return 0

    local ops="[]" was now
    for item in "${items[@]}"; do
        was="$(state_get ".gaming.$item")"
        if grep -Fxq "$item" <<< "$selected"; then now="true"; else now="false"; fi
        if [[ "$now" == "$was" ]]; then
            continue
        fi

        case "$item" in
            steam)
                ops=$(jq --argjson v "$now" '. + [{op: "set", path: ["my", "gaming", "steam", "enable"], value: $v}]' <<< "$ops")
                ;;
            protonGE|remotePlay|localTransfer|dedicatedServer)
                ops=$(jq --arg k "$item" --argjson v "$now" '. + [{op: "set", path: ["my", "gaming", "steam", $k], value: $v}]' <<< "$ops")
                ;;
            *)
                ops=$(jq --arg k "$item" --argjson v "$now" '. + [{op: "set", path: ["my", "gaming", $k, "enable"], value: $v}]' <<< "$ops")
                ;;
        esac
        update_state --arg k "$item" --argjson v "$now" '.gaming[$k] = $v'
    done

    if [[ "$(jq 'length' <<< "$ops")" -gt 0 ]]; then
        apply_ops "$ops"
    fi
}

edit_lockscreen_options() {
    local cur_fp cur_timeout cur_sleep cur_wall
    cur_fp="$(state_get '.lockscreen.fingerprint')"
    cur_timeout="$(state_get '.lockscreen.idleTimeout')"
    cur_sleep="$(state_get '.lockscreen.lockBeforeSleep')"
    cur_wall="$(state_get '.lockscreen.wallpaper')"

    local new_timeout
    new_timeout=$(gum input \
        --header "Idle lock timeout (seconds)" \
        --value "$cur_timeout") || return 0
    if [[ ! "$new_timeout" =~ ^[1-9][0-9]*$ ]]; then
        printf 'Invalid timeout (must be a positive integer).\n'
        return 0
    fi

    local new_fp new_sleep new_wall
    new_fp="$(bool_confirm "Enable Veila fingerprint support?" "$cur_fp")" || return 0
    new_sleep="$(bool_confirm "Lock screen before sleep?" "$cur_sleep")" || return 0
    new_wall="$(bool_confirm "Follow desktop wallpaper?" "$cur_wall")" || return 0

    local ops="[]"
    [[ "$new_timeout" != "$cur_timeout" ]] && ops=$(jq --argjson v "$new_timeout" '. + [{op: "set", path: ["my", "lockscreen", "idleTimeout"], value: $v}]' <<< "$ops")
    [[ "$new_fp" != "$cur_fp" ]] && ops=$(jq --argjson v "$new_fp" '. + [{op: "set", path: ["my", "lockscreen", "fingerprint"], value: $v}]' <<< "$ops")
    [[ "$new_sleep" != "$cur_sleep" ]] && ops=$(jq --argjson v "$new_sleep" '. + [{op: "set", path: ["my", "lockscreen", "lockBeforeSleep"], value: $v}]' <<< "$ops")
    [[ "$new_wall" != "$cur_wall" ]] && ops=$(jq --argjson v "$new_wall" '. + [{op: "set", path: ["my", "lockscreen", "wallpaper", "enable"], value: $v}]' <<< "$ops")

    if [[ "$(jq 'length' <<< "$ops")" -gt 0 ]]; then
        apply_ops "$ops"
        update_state \
            --argjson t "$new_timeout" \
            --argjson fp "$new_fp" \
            --argjson s "$new_sleep" \
            --argjson w "$new_wall" \
            '.lockscreen = {idleTimeout: $t, fingerprint: $fp, lockBeforeSleep: $s, wallpaper: $w}'
    fi
}

edit_kwallet_options() {
    local cur_pw new_pw
    cur_pw="$(state_get '.kwallet.passwordLogin')"
    new_pw="$(bool_confirm "Use password login in SDDM to unlock KWallet (passwordLogin)?" "$cur_pw")" || return 0

    if [[ "$new_pw" != "$cur_pw" ]]; then
        local ops
        ops=$(jq -n --argjson v "$new_pw" \
            '[{op: "set", path: ["my", "kwallet", "passwordLogin"], value: $v}]')
        apply_ops "$ops"
        update_state --argjson v "$new_pw" '.kwallet.passwordLogin = $v'
    fi
}

edit_flatpak_options() {
    local cur_auto cur_act cur_strict new_auto new_act new_strict
    cur_auto="$(state_get '.flatpak.autoUpdate')"
    cur_act="$(state_get '.flatpak.updateOnActivation')"
    cur_strict="$(state_get '.flatpak.strict')"

    new_auto="$(bool_confirm "Enable automatic scheduled Flatpak updates?" "$cur_auto")" || return 0
    new_act="$(bool_confirm "Update Flatpaks during nixos-rebuild activation?" "$cur_act")" || return 0
    new_strict="$(bool_confirm "Remove unmanaged system Flatpak apps (strict)?" "$cur_strict")" || return 0

    local ops="[]"
    [[ "$new_auto" != "$cur_auto" ]] && ops=$(jq --argjson v "$new_auto" '. + [{op: "set", path: ["my", "flatpak", "autoUpdate"], value: $v}]' <<< "$ops")
    [[ "$new_act" != "$cur_act" ]] && ops=$(jq --argjson v "$new_act" '. + [{op: "set", path: ["my", "flatpak", "updateOnActivation"], value: $v}]' <<< "$ops")
    [[ "$new_strict" != "$cur_strict" ]] && ops=$(jq --argjson v "$new_strict" '. + [{op: "set", path: ["my", "flatpak", "strict"], value: $v}]' <<< "$ops")

    if [[ "$(jq 'length' <<< "$ops")" -gt 0 ]]; then
        apply_ops "$ops"
        update_state --argjson a "$new_auto" --argjson u "$new_act" --argjson s "$new_strict" \
            '.flatpak.autoUpdate = $a | .flatpak.updateOnActivation = $u | .flatpak.strict = $s'
    fi
}

edit_wallpaper_effects_options() {
    local cur_inp cur_model cur_res new_inp new_model new_res
    cur_inp="$(state_get '.wallpaperEffects.inpainting')"
    cur_model="$(state_get '.wallpaperEffects.model')"
    cur_res="$(state_get '.wallpaperEffects.resolution')"

    new_inp=$(gum choose \
        --header "Wallpaper inpainting method" \
        --selected="$cur_inp" \
        opencv lama) || return 0

    new_model=$(gum input \
        --header "Segmentation model" \
        --value "$cur_model") || return 0

    new_res=$(gum input \
        --header "Maximum inpainting resolution" \
        --value "$cur_res") || return 0
    if [[ ! "$new_res" =~ ^[1-9][0-9]*$ ]]; then
        printf 'Invalid resolution (must be a positive integer).\n'
        return 0
    fi

    local ops="[]"
    [[ "$new_inp" != "$cur_inp" ]] && ops=$(jq --arg v "$new_inp" '. + [{op: "set", path: ["my", "wallpaperEffects", "inpainting"], value: $v}]' <<< "$ops")
    [[ "$new_model" != "$cur_model" ]] && ops=$(jq --arg v "$new_model" '. + [{op: "set", path: ["my", "wallpaperEffects", "model"], value: $v}]' <<< "$ops")
    [[ "$new_res" != "$cur_res" ]] && ops=$(jq --argjson v "$new_res" '. + [{op: "set", path: ["my", "wallpaperEffects", "resolution"], value: $v}]' <<< "$ops")

    if [[ "$(jq 'length' <<< "$ops")" -gt 0 ]]; then
        apply_ops "$ops"
        update_state --arg i "$new_inp" --arg m "$new_model" --argjson r "$new_res" \
            '.wallpaperEffects = {inpainting: $i, model: $m, resolution: $r}'
    fi
}

edit_module_options_menu() {
    while true; do
        local choice
        choice=$(gum choose \
            --header "Configure module options" \
            "vscode" \
            "ai" \
            "virtualisation" \
            "plymouth" \
            "media" \
            "gaming" \
            "lockscreen" \
            "kwallet" \
            "flatpak" \
            "wallpaperEffects" \
            "Back") || return 0

        case "$choice" in
            vscode) edit_vscode_options ;;
            ai) edit_ai_options ;;
            virtualisation) edit_virtualisation_options ;;
            plymouth) edit_plymouth_options ;;
            media) edit_media_options ;;
            gaming) edit_gaming_options ;;
            lockscreen) edit_lockscreen_options ;;
            kwallet) edit_kwallet_options ;;
            flatpak) edit_flatpak_options ;;
            wallpaperEffects) edit_wallpaper_effects_options ;;
            Back) return 0 ;;
        esac
    done
}

edit_auth() {
    local cur_fp cur_howdy cur_dev cur_login cur_lock cur_ir
    cur_fp="$(state_get '.auth.fingerprint')"
    cur_howdy="$(state_get '.auth.howdy')"
    cur_dev="$(state_get '.auth.device')"
    cur_login="$(state_get '.auth.login')"
    cur_lock="$(state_get '.auth.lockscreen')"
    cur_ir="$(state_get '.auth.irEmitter')"

    local new_fp new_howdy new_dev="$cur_dev" new_login="$cur_login" new_lock="$cur_lock" new_ir="$cur_ir"
    new_fp="$(bool_confirm "Enable fingerprint reader support?" "$cur_fp")" || return 0
    new_howdy="$(bool_confirm "Enable Howdy facial recognition?" "$cur_howdy")" || return 0

    if [[ "$new_howdy" == "true" ]]; then
        new_dev=$(gum input \
            --header "Howdy camera device" \
            --value "$cur_dev") || return 0
        if [[ "$new_dev" != /dev/video* && "$new_dev" != /dev/v4l/* ]]; then
            printf 'Invalid camera path (expected /dev/video* or /dev/v4l/*).\n'
            return 0
        fi
        new_login="$(bool_confirm "Enable Howdy for SDDM login?" "$cur_login")" || return 0
        new_lock="$(bool_confirm "Enable Howdy for KDE lockscreen?" "$cur_lock")" || return 0
        new_ir="$(bool_confirm "Enable IR emitter service?" "$cur_ir")" || return 0
    else
        new_login="false"
        new_lock="false"
        new_ir="false"
    fi

    local ops="[]"
    [[ "$new_fp" != "$cur_fp" ]] && ops=$(jq --argjson v "$new_fp" '. + [{op: "set", path: ["my", "fingerprint", "enable"], value: $v}]' <<< "$ops")
    [[ "$new_howdy" != "$cur_howdy" ]] && ops=$(jq --argjson v "$new_howdy" '. + [{op: "set", path: ["my", "howdy", "enable"], value: $v}]' <<< "$ops")
    [[ "$new_dev" != "$cur_dev" ]] && ops=$(jq --arg v "$new_dev" '. + [{op: "set", path: ["my", "howdy", "device"], value: $v}]' <<< "$ops")
    [[ "$new_login" != "$cur_login" ]] && ops=$(jq --argjson v "$new_login" '. + [{op: "set", path: ["my", "howdy", "login", "enable"], value: $v}]' <<< "$ops")
    [[ "$new_lock" != "$cur_lock" ]] && ops=$(jq --argjson v "$new_lock" '. + [{op: "set", path: ["my", "howdy", "lockscreen", "enable"], value: $v}]' <<< "$ops")
    [[ "$new_ir" != "$cur_ir" ]] && ops=$(jq --argjson v "$new_ir" '. + [{op: "set", path: ["my", "howdy", "irEmitter", "enable"], value: $v}]' <<< "$ops")

    if [[ "$(jq 'length' <<< "$ops")" -gt 0 ]]; then
        apply_ops "$ops"
        update_state \
            --argjson fp "$new_fp" \
            --argjson h "$new_howdy" \
            --arg d "$new_dev" \
            --argjson l "$new_login" \
            --argjson lk "$new_lock" \
            --argjson ir "$new_ir" \
            '.auth = {fingerprint: $fp, howdy: $h, device: $d, login: $l, lockscreen: $lk, irEmitter: $ir}'
    fi
}

edit_hardware() {
    while true; do
        local choice
        choice=$(gum choose \
            --header "Configure hardware modules" \
            "Intel GPU" \
            "AMD GPU" \
            "NVIDIA hybrid GPU" \
            "ThinkPad" \
            "Back") || return 0

        case "$choice" in
            "Intel GPU")
                local cur_en cur_xe cur_id new_en new_xe new_id
                cur_en="$(state_get '.hardware.intel')"
                cur_xe="$(state_get '.hardware.intelXe')"
                cur_id="$(state_get '.hardware.intelXeDeviceId')"

                new_en="$(bool_confirm "Enable Intel graphics support (my.intel.enable)?" "$cur_en")" || continue
                new_xe="$cur_xe"
                new_id="$cur_id"
                if [[ "$new_en" == "true" ]]; then
                    new_xe="$(bool_confirm "Enable Intel Xe kernel driver (my.intel.xe.enable)?" "$cur_xe")" || continue
                    if [[ "$new_xe" == "true" ]]; then
                        new_id=$(gum input \
                            --header "Intel GPU PCI device ID (e.g. 7d55)" \
                            --value "$cur_id") || continue
                        if [[ -z "$new_id" ]]; then
                            printf 'deviceId is required when intel.xe.enable is true.\n'
                            continue
                        fi
                    fi
                else
                    new_xe="false"
                fi

                local ops="[]"
                if [[ "$new_en" == "true" ]]; then
                    [[ "$cur_en" != "true" ]] && ops=$(jq '. + [{op: "set", path: ["my", "intel", "enable"], value: true}]' <<< "$ops")
                elif [[ "$cur_en" == "true" ]]; then
                    ops=$(jq '. + [{op: "disable_module", module: "intel", force_false: false}]' <<< "$ops")
                fi
                [[ "$new_xe" != "$cur_xe" ]] && ops=$(jq --argjson v "$new_xe" '. + [{op: "set", path: ["my", "intel", "xe", "enable"], value: $v}]' <<< "$ops")
                [[ "$new_xe" == "true" && "$new_id" != "$cur_id" ]] && ops=$(jq --arg v "$new_id" '. + [{op: "set", path: ["my", "intel", "xe", "deviceId"], value: $v}]' <<< "$ops")

                if [[ "$(jq 'length' <<< "$ops")" -gt 0 ]]; then
                    apply_ops "$ops"
                    update_state --argjson e "$new_en" --argjson x "$new_xe" --arg id "$new_id" \
                        '.hardware.intel = $e | .hardware.intelXe = $x | .hardware.intelXeDeviceId = $id'
                fi
                ;;

            "AMD GPU")
                local cur_en new_en
                cur_en="$(state_get '.hardware.amd')"
                new_en="$(bool_confirm "Enable AMD graphics support (my.amd.enable)?" "$cur_en")" || continue

                local ops="[]"
                if [[ "$new_en" == "true" ]]; then
                    [[ "$cur_en" != "true" ]] && ops=$(jq '. + [{op: "set", path: ["my", "amd", "enable"], value: true}]' <<< "$ops")
                elif [[ "$cur_en" == "true" ]]; then
                    ops=$(jq '. + [{op: "disable_module", module: "amd", force_false: false}]' <<< "$ops")
                fi

                if [[ "$(jq 'length' <<< "$ops")" -gt 0 ]]; then
                    apply_ops "$ops"
                    update_state --argjson e "$new_en" '.hardware.amd = $e'
                fi
                ;;

            "NVIDIA hybrid GPU")
                local cur_en cur_ib cur_ab cur_nb new_en new_ib new_ab new_nb igpu_default igpu_vendor
                cur_en="$(state_get '.hardware.nvidia')"
                cur_ib="$(state_get '.hardware.intelBusId')"
                cur_ab="$(state_get '.hardware.amdgpuBusId')"
                cur_nb="$(state_get '.hardware.nvidiaBusId')"

                new_en="$(bool_confirm "Enable NVIDIA hybrid PRIME graphics (my.nvidia.enable)?" "$cur_en")" || continue
                new_ib="$cur_ib"
                new_ab="$cur_ab"
                new_nb="$cur_nb"

                if [[ "$new_en" == "true" ]]; then
                    igpu_default="Intel"
                    if [[ -n "$cur_ab" && -z "$cur_ib" ]]; then
                        igpu_default="AMD"
                    elif [[ -z "$cur_ib" && -z "$cur_ab" ]] && command -v lspci >/dev/null 2>&1 && detect_amd_gpu; then
                        igpu_default="AMD"
                    fi

                    igpu_vendor=$(gum choose \
                        --header "Integrated GPU vendor for PRIME hybrid" \
                        --selected="$igpu_default" \
                        "Intel" \
                        "AMD") || continue

                    if [[ -z "$new_nb" ]] && command -v lspci >/dev/null 2>&1; then
                        new_nb="$(detect_nvidia_bus_id || true)"
                    fi

                    if [[ "$igpu_vendor" == "Intel" ]]; then
                        new_ab=""
                        if [[ -z "$new_ib" ]] && command -v lspci >/dev/null 2>&1; then
                            new_ib="$(detect_intel_bus_id || true)"
                        fi
                        new_ib=$(gum input \
                            --header "Intel GPU PCI bus ID (required, e.g. PCI:0:2:0)" \
                            --value "$new_ib") || continue
                    else
                        new_ib=""
                        if [[ -z "$new_ab" ]] && command -v lspci >/dev/null 2>&1; then
                            new_ab="$(detect_amd_bus_id || true)"
                        fi
                        new_ab=$(gum input \
                            --header "AMD GPU PCI bus ID (required, e.g. PCI:6:0:0)" \
                            --value "$new_ab") || continue
                    fi

                    new_nb=$(gum input \
                        --header "NVIDIA GPU PCI bus ID (required, e.g. PCI:1:0:0)" \
                        --value "$new_nb") || continue

                    if [[ ( -z "$new_ib" && -z "$new_ab" ) || -z "$new_nb" ]]; then
                        printf 'Both an iGPU bus ID (intelBusId or amdgpuBusId) and nvidiaBusId are required by mods/nvidia.nix.\n'
                        continue
                    fi
                fi

                local ops="[]"
                if [[ "$new_en" == "true" ]]; then
                    if [[ "$cur_en" != "true" || "$new_ib" != "$cur_ib" || "$new_ab" != "$cur_ab" || "$new_nb" != "$cur_nb" ]]; then
                        ops=$(jq --arg nb "$new_nb" \
                            '. + [
                              {op: "set", path: ["my", "nvidia", "enable"], value: true},
                              {op: "set", path: ["my", "nvidia", "nvidiaBusId"], value: $nb}
                            ]' <<< "$ops")
                        if [[ -n "$new_ib" ]]; then
                            ops=$(jq --arg ib "$new_ib" \
                                '. + [
                                  {op: "set", path: ["my", "nvidia", "intelBusId"], value: $ib},
                                  {op: "unset", path: ["my", "nvidia", "amdgpuBusId"]}
                                ]' <<< "$ops")
                        else
                            ops=$(jq --arg ab "$new_ab" \
                                '. + [
                                  {op: "set", path: ["my", "nvidia", "amdgpuBusId"], value: $ab},
                                  {op: "unset", path: ["my", "nvidia", "intelBusId"]}
                                ]' <<< "$ops")
                        fi
                    fi
                elif [[ "$cur_en" == "true" ]]; then
                    ops=$(jq '. + [{op: "disable_module", module: "nvidia", force_false: false}]' <<< "$ops")
                fi

                if [[ "$(jq 'length' <<< "$ops")" -gt 0 ]]; then
                    apply_ops "$ops"
                    update_state --argjson e "$new_en" --arg ib "$new_ib" --arg ab "$new_ab" --arg nb "$new_nb" \
                        '.hardware.nvidia = $e | .hardware.intelBusId = $ib | .hardware.amdgpuBusId = $ab | .hardware.nvidiaBusId = $nb'
                fi
                ;;

            "ThinkPad")
                local cur_en cur_bat cur_start cur_stop new_en new_bat new_start new_stop
                cur_en="$(state_get '.hardware.thinkpad')"
                cur_bat="$(state_get '.hardware.thinkpadBattery')"
                cur_start="$(state_get '.hardware.thinkpadBatteryStart')"
                cur_stop="$(state_get '.hardware.thinkpadBatteryStop')"

                new_en="$(bool_confirm "Enable ThinkPad support (my.thinkpad.enable)?" "$cur_en")" || continue
                new_bat="$cur_bat"
                new_start="$cur_start"
                new_stop="$cur_stop"

                if [[ "$new_en" == "true" ]]; then
                    new_bat="$(bool_confirm "Enable battery charge thresholds?" "$cur_bat")" || continue
                    if [[ "$new_bat" == "true" ]]; then
                        new_start=$(gum input \
                            --header "Battery charge start threshold (0-99)" \
                            --value "$cur_start") || continue
                        new_stop=$(gum input \
                            --header "Battery charge stop threshold (1-100)" \
                            --value "$cur_stop") || continue

                        if [[ ! "$new_start" =~ ^[0-9]+$ || ! "$new_stop" =~ ^[0-9]+$ ]] ||
                           ((new_start < 0 || new_stop > 100 || new_start >= new_stop)); then
                            printf 'Invalid thresholds (require 0 <= start < stop <= 100).\n'
                            continue
                        fi
                    fi
                else
                    new_bat="false"
                fi

                local ops="[]"
                if [[ "$new_en" == "true" ]]; then
                    [[ "$cur_en" != "true" ]] && ops=$(jq '. + [{op: "set", path: ["my", "thinkpad", "enable"], value: true}]' <<< "$ops")
                elif [[ "$cur_en" == "true" ]]; then
                    ops=$(jq '. + [{op: "disable_module", module: "thinkpad", force_false: false}]' <<< "$ops")
                fi
                [[ "$new_bat" != "$cur_bat" ]] && ops=$(jq --argjson v "$new_bat" '. + [{op: "set", path: ["my", "thinkpad", "battery", "enable"], value: $v}]' <<< "$ops")
                [[ "$new_bat" == "true" && "$new_start" != "$cur_start" ]] && ops=$(jq --argjson v "$new_start" '. + [{op: "set", path: ["my", "thinkpad", "battery", "start"], value: $v}]' <<< "$ops")
                [[ "$new_bat" == "true" && "$new_stop" != "$cur_stop" ]] && ops=$(jq --argjson v "$new_stop" '. + [{op: "set", path: ["my", "thinkpad", "battery", "stop"], value: $v}]' <<< "$ops")

                if [[ "$(jq 'length' <<< "$ops")" -gt 0 ]]; then
                    apply_ops "$ops"
                    update_state \
                        --argjson e "$new_en" \
                        --argjson b "$new_bat" \
                        --argjson s "$new_start" \
                        --argjson t "$new_stop" \
                        '.hardware.thinkpad = $e | .hardware.thinkpadBattery = $b | .hardware.thinkpadBatteryStart = $s | .hardware.thinkpadBatteryStop = $t'
                fi
                ;;

            Back)
                return 0
                ;;
        esac
    done
}

edit_user_preferences() {
    local cur_full cur_tz cur_loc cur_reg cur_kb cur_var
    cur_full="$(state_get '.user.fullName')"
    cur_tz="$(state_get '.user.timezone')"
    cur_loc="$(state_get '.user.locale')"
    cur_reg="$(state_get '.user.regionalLocale')"
    cur_kb="$(state_get '.user.keyboard.layout')"
    cur_var="$(state_get '.user.keyboard.variant')"

    local new_full new_tz new_loc new_reg new_kb new_var
    new_full=$(gum input --header "Display name (my.user.fullName)" --value "$cur_full") || return 0
    new_tz=$(gum input --header "Timezone" --value "$cur_tz") || return 0
    new_loc=$(gum input --header "Interface locale" --value "$cur_loc") || return 0
    new_reg=$(gum input --header "Regional formatting locale" --value "$cur_reg") || return 0
    new_kb=$(gum input --header "Keyboard layout (XKB)" --value "$cur_kb") || return 0
    new_var=$(gum input --header "Keyboard variant (empty for default)" --value "$cur_var") || return 0

    local ops="[]"
    [[ "$new_full" != "$cur_full" ]] && ops=$(jq --arg v "$new_full" '. + [{op: "set", path: ["my", "user", "fullName"], value: $v}]' <<< "$ops")
    if [[ "$new_tz" != "$cur_tz" ]]; then
        ops=$(jq --arg v "$new_tz" '. + [
          {op: "set", path: ["my", "user", "timezone"], value: $v},
          {op: "set_if_present", path: ["time", "timeZone"], value: $v}
        ]' <<< "$ops")
    fi
    if [[ "$new_loc" != "$cur_loc" ]]; then
        ops=$(jq --arg v "$new_loc" '. + [
          {op: "set", path: ["my", "user", "locale"], value: $v},
          {op: "set_if_present", path: ["i18n", "defaultLocale"], value: $v}
        ]' <<< "$ops")
    fi
    [[ "$new_reg" != "$cur_reg" ]] && ops=$(jq --arg v "$new_reg" '. + [{op: "set", path: ["my", "user", "regionalLocale"], value: $v}]' <<< "$ops")
    if [[ "$new_kb" != "$cur_kb" ]]; then
        ops=$(jq --arg v "$new_kb" '. + [
          {op: "set", path: ["my", "user", "keyboard", "layout"], value: $v},
          {op: "set_if_present", path: ["services", "xserver", "xkb", "layout"], value: $v}
        ]' <<< "$ops")
    fi
    if [[ "$new_var" != "$cur_var" ]]; then
        ops=$(jq --arg v "$new_var" '. + [
          {op: "set", path: ["my", "user", "keyboard", "variant"], value: $v},
          {op: "set_if_present", path: ["services", "xserver", "xkb", "variant"], value: $v}
        ]' <<< "$ops")
    fi

    if [[ "$(jq 'length' <<< "$ops")" -gt 0 ]]; then
        apply_ops "$ops"
        update_state \
            --arg fn "$new_full" \
            --arg tz "$new_tz" \
            --arg lo "$new_loc" \
            --arg rg "$new_reg" \
            --arg kb "$new_kb" \
            --arg vr "$new_var" \
            '.user.fullName = $fn | .user.timezone = $tz | .user.locale = $lo | .user.regionalLocale = $rg | .user.keyboard = {layout: $kb, variant: $vr}'
    fi
}

open_in_editor() {
    local ed="${EDITOR:-nvim}"
    if ! command -v "$ed" >/dev/null 2>&1; then
        for fallback in nvim vim vi nano; do
            if command -v "$fallback" >/dev/null 2>&1; then
                ed="$fallback"
                break
            fi
        done
    fi
    "$ed" "$work_nix"
    printf 'Note: manual edits are preserved in the working copy and validated on save.\n'
}

show_diff() {
    if cmp -s "$backup_nix" "$work_nix"; then
        printf '\nNo pending changes.\n\n'
    else
        printf '\nPending changes to %s:\n\n' "${host_file#"$ROOT/"}"
        diff -u --label "a/${host_file#"$ROOT/"}" --label "b/${host_file#"$ROOT/"}" \
            "$backup_nix" "$work_nix" || true
        printf '\n'
    fi
}

save_and_validate() {
    if cmp -s "$backup_nix" "$work_nix"; then
        printf '\nNo changes to save.\n'
        return 1
    fi

    show_diff

    gum confirm "Write changes to ${host_file#"$ROOT/"}?" || return 1

    cp "$work_nix" "$host_file"

    printf '\nEvaluating %s...\n' "$host"
    if ! "${NIX[@]}" eval --raw \
        "$ROOT#nixosConfigurations.$host.config.system.build.toplevel.drvPath"; then
        printf '\nEvaluation failed.\n' >&2
        if gum confirm --default=true "Revert ${host_file#"$ROOT/"} to previous contents?"; then
            cp "$backup_nix" "$host_file"
            printf 'Reverted %s. Your working copy is still open in the editor menu.\n' "${host_file#"$ROOT/"}"
        fi
        return 1
    fi

    printf '\nEvaluation successful.\n'
    cp "$host_file" "$backup_nix"

    if gum confirm "Build the updated configuration?"; then
        nixos-rebuild build --flake "$ROOT#$host"
        printf '\nBuild successful.\n'

        local current_host
        current_host="$(hostname -s)"
        local switch_prompt="Activate this configuration on this machine?"
        if [[ "${current_host,,}" != "${host,,}" ]]; then
            switch_prompt="Host '$host' differs from this machine ('$current_host'). Activate anyway?"
        fi

        if gum confirm --default=false "$switch_prompt"; then
            sudo nixos-rebuild switch --flake "$ROOT#$host"
        fi
    fi

    printf '\nDone. Review with `git diff` and commit when ready.\n'
    return 0
}

# Main interactive loop
while true; do
    status="clean"
    if ! cmp -s "$backup_nix" "$work_nix"; then
        status="unsaved changes"
    fi

    action=$(gum choose \
        --header "Editing $host (${host_file#"$ROOT/"}) [$status]" \
        "Modules" \
        "Module options" \
        "Authentication (Fingerprint / Howdy)" \
        "Hardware (Intel / AMD / NVIDIA / ThinkPad)" \
        "User & locale" \
        "Open in \$EDITOR" \
        "Show diff" \
        "Save & validate" \
        "Discard & quit") || {
            if [[ "$status" == "unsaved changes" ]]; then
                if gum confirm "Discard unsaved changes and quit?"; then
                    exit 0
                fi
                continue
            fi
            exit 0
        }

    case "$action" in
        "Modules") edit_modules ;;
        "Module options") edit_module_options_menu ;;
        "Authentication (Fingerprint / Howdy)") edit_auth ;;
        "Hardware (Intel / AMD / NVIDIA / ThinkPad)") edit_hardware ;;
        "User & locale") edit_user_preferences ;;
        "Open in \$EDITOR") open_in_editor ;;
        "Show diff") show_diff ;;
        "Save & validate")
            if save_and_validate; then
                exit 0
            fi
            ;;
        "Discard & quit")
            if [[ "$status" == "unsaved changes" ]]; then
                if gum confirm "Discard unsaved changes and quit?"; then
                    exit 0
                fi
            else
                exit 0
            fi
            ;;
    esac
done
