#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
cd "$ROOT"

NIX=(nix --extra-experimental-features "nix-command flakes")

die() {
    printf 'ERROR: %s\n' "$*" >&2
    exit 1
}

[[ "$EUID" != 0 ]] || die "Run as your regular user."

missing=()

for tool in gum jq lspci lsusb git; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        case "$tool" in
            lspci) missing+=("nixpkgs#pciutils") ;;
            lsusb) missing+=("nixpkgs#usbutils") ;;
            *) missing+=("nixpkgs#$tool") ;;
        esac
    fi
done

if ((${#missing[@]})); then
    exec "${NIX[@]}" shell \
        --inputs-from "$ROOT" \
        "${missing[@]}" \
        -c bash "$ROOT/tools/setup.sh" "$@"
fi

source "$ROOT/tools/hardware.sh"
source "$ROOT/tools/modules.sh"

quote_nix() {
    jq -nr --arg value "$1" '$value | @json' |
        sed 's/\${/\\${/g'
}

has_module() {
    grep -Fxq "$1" <<< "$selected"
}

add_module() {
    if ! has_module "$1"; then
        selected+=$'\n'"$1"
    fi
}

gum style \
    --foreground 141 \
    --border rounded \
    --padding "1 3" \
    "NIX-VER" \
    "New machine onboarding"

hardware_summary

gum confirm "Continue with machine setup?" || exit 0

setup_mode=$(gum choose \
    --header "Setup mode" \
    "Create new machine configuration" \
    "Apply existing host configuration") || exit 0

if [[ "$setup_mode" == "Apply existing host configuration" ]]; then
    registered=$(
        "${NIX[@]}" eval \
            "$ROOT#nixosConfigurations" \
            --apply builtins.attrNames \
            --json
    )

    mapfile -t available_hosts < <(jq -r '.[]' <<< "$registered")
    ((${#available_hosts[@]})) || die "No existing host configurations found."

    host=$(gum choose \
        --header "Select existing host configuration" \
        "${available_hosts[@]}") || exit 0

    directory="${host,,}"
    destination="$ROOT/hosts/$directory"

    [[ -r "$destination/default.nix" ]] ||
        die "Host configuration not found: $destination/default.nix"

    base=$(gum input \
        --header "Existing NixOS configuration directory" \
        --value "/etc/nixos") || exit 0

    base="$(realpath "$base")"

    [[ -r "$base/configuration.nix" ]] ||
        die "Cannot read configuration.nix."

    [[ -r "$base/hardware-configuration.nix" ]] ||
        die "Cannot read hardware-configuration.nix."

    printf '\nExisting installation configuration:\n'
    cat "$base/configuration.nix"

    printf '\n'
    gum confirm "Update $host with hardware and LUKS settings from $base?" || exit 0

    luks_lines=$(
        grep -E '^[[:space:]]*boot\.initrd\.luks\.' "$base/configuration.nix" || true
    )

    state_default=$(
        sed -nE \
            's/^[[:space:]]*system\.stateVersion[[:space:]]*=[[:space:]]*"([^"]+)".*/\1/p' \
            "$base/configuration.nix" |
            head -n1
    )

    temporary="$(mktemp -d)"
    trap 'rm -rf -- "$temporary"' EXIT

    cp "$base/hardware-configuration.nix" "$temporary/hardware-configuration.nix"

    if [[ -n "$luks_lines" ]]; then
        awk -v luks="$luks_lines" '
            /^[[:space:]]*boot\.initrd\.luks\./ {
                if (!replaced) {
                    print luks
                    replaced = 1
                }
                next
            }
            { print }
            END {
                if (!replaced) {
                    # handled below if no existing luks line was found
                }
            }
        ' "$destination/default.nix" > "$temporary/default.nix"

        if ! grep -qE '^[[:space:]]*boot\.initrd\.luks\.' "$temporary/default.nix"; then
            awk -v luks="$luks_lines" '
                { print }
                /^[[:space:]]*networking\.networkmanager\.enable[[:space:]]*=/ && !inserted {
                    print ""
                    print luks
                    inserted = 1
                }
            ' "$destination/default.nix" > "$temporary/default.nix"
        fi
    else
        cp "$destination/default.nix" "$temporary/default.nix"
    fi

    if [[ -n "$state_default" ]] && gum confirm "Update system.stateVersion to $state_default?"; then
        sed -i -E \
            "s|^([[:space:]]*system\.stateVersion[[:space:]]*=[[:space:]]*)\"[^\"]+\";|\1\"$state_default\";|" \
            "$temporary/default.nix"
        sed -i -E \
            "s|^([[:space:]]*home-manager\.users\.[^=]+home\.stateVersion[[:space:]]*=[[:space:]]*)\"[^\"]+\";|\1\"$state_default\";|" \
            "$temporary/default.nix"
    fi

    if command -v nixfmt >/dev/null 2>&1; then
        nixfmt "$temporary/default.nix"
    fi

    printf '\nChanges to %s/default.nix:\n' "$destination"
    diff -u "$destination/default.nix" "$temporary/default.nix" || true

    gum confirm "Apply updated hardware and LUKS configuration to $host?" || exit 0

    cp "$temporary/hardware-configuration.nix" "$destination/hardware-configuration.nix"
    cp "$temporary/default.nix" "$destination/default.nix"

    printf '\nUpdated host configuration at %s\n' "$destination"

    if gum confirm "Stage the updated host configuration?"; then
        git add -- "$destination"
    fi

    "${NIX[@]}" eval --raw \
        "$ROOT#nixosConfigurations.$host.config.system.build.toplevel.drvPath"

    printf '\nEvaluation successful.\n'

    if gum confirm "Build the system?"; then
        nixos-rebuild build --flake "$ROOT#$host"
    else
        exit 0
    fi

    printf '\nBuild successful.\n'

    if gum confirm "Activate this configuration on this machine?"; then
        sudo nixos-rebuild switch --flake "$ROOT#$host"

        if gum confirm "Link /etc/nixos to this repository?"; then
            bash "$ROOT/tools/link-config.sh"
        fi
    fi

    printf '\nExisting host setup finished.\n'
    printf 'Review and commit the updated hardware configuration when ready.\n'
    exit 0
fi

# Deployment type
deployment=$(gum choose \
    --header "Deployment type" \
    "Independent installation" \
    "Personal fleet member") || exit 0

# Identity
host=$(gum input \
    --header "Machine hostname" \
    --value "$(hostname -s)") || exit 0

[[ "$host" =~ ^[a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?$ ]] ||
    die "Invalid hostname."

user=$(gum input \
    --header "Existing local username" \
    --value "$(id -un)") || exit 0

[[ "$user" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]] ||
    die "Invalid username."

account="$(getent passwd "$user")" ||
    die "The selected local user does not exist."

home="$(cut -d: -f6 <<< "$account")"

directory="${host,,}"
destination="$ROOT/hosts/$directory"

[[ ! -e "$destination" ]] ||
    die "Host directory already exists: $destination"

registered=$(
    "${NIX[@]}" eval \
        "$ROOT#nixosConfigurations" \
        --apply builtins.attrNames \
        --json
)

if jq -e --arg host "$host" \
    'index($host) != null' <<< "$registered" >/dev/null; then
    die "Hostname is already registered."
fi

# Preserve existing installation
base=$(gum input \
    --header "Existing NixOS configuration directory" \
    --value "/etc/nixos") || exit 0

base="$(realpath "$base")"

[[ -r "$base/configuration.nix" ]] ||
    die "Cannot read configuration.nix."

[[ -r "$base/hardware-configuration.nix" ]] ||
    die "Cannot read hardware-configuration.nix."

printf '\nExisting installation configuration:\n'
cat "$base/configuration.nix"

printf '\n'
echo "This wizard supports conventional two-file NixOS installations."
echo "Additional imports must be migrated manually."
echo "Review for passwords, tokens and private configuration."
echo "The copied configuration must not contain plaintext secrets."

gum confirm "Use this local installation as the base?" || exit 0

# System preferences
timezone=$(gum input \
    --header "Timezone" \
    --value "$(timedatectl show -p Timezone --value)") ||
    exit 0

[[ -f "/etc/zoneinfo/$timezone" ||
   -f "/usr/share/zoneinfo/$timezone" ||
   -f "/run/current-system/sw/share/zoneinfo/$timezone" ]] ||
    echo "Timezone will be validated during Nix evaluation."

locale=$(gum input \
    --header "Interface locale" \
    --value "en_GB.UTF-8") || exit 0

regional=$(gum input \
    --header "Regional formatting locale" \
    --value "$locale") || exit 0

keyboard=$(gum input \
    --header "Keyboard layout (XKB)" \
    --value "us") || exit 0

variant=$(gum input \
    --header "Keyboard variant (empty for default)" \
    --value "") || exit 0

# Preserve existing system.stateVersion.
state_default=$(
    sed -nE \
        's/^[[:space:]]*system\.stateVersion[[:space:]]*=[[:space:]]*"([^"]+)".*/\1/p' \
        "$base/configuration.nix" |
        head -n1
)

state=$(gum input \
    --header "Existing system.stateVersion (do not upgrade it)" \
    --value "$state_default") || exit 0

[[ "$state" =~ ^[0-9]{2}\.(05|11)$ ]] ||
    die "Invalid system.stateVersion."

# Profile
detected_chassis="$(detect_chassis)"
profile=$(gum choose \
    --header "Machine profile; detected: $detected_chassis" \
    --selected="$detected_chassis" \
    minimal laptop workstation server) || exit 0

defaults="$(profile_default_modules "$profile")"

modules=("${ALL_MODULES[@]}")

selected=$(gum choose \
    --no-limit \
    --selected="$defaults" \
    --header "Select application modules" \
    "${modules[@]}") || exit 0

if has_module music; then
    add_module audio
fi

# Hardware detection
hw_intel=false
hw_amd=false
hw_nvidia=false
hw_thinkpad=false
intel_bus_id=""
amdgpu_bus_id=""
nvidia_bus_id=""

detect_intel_gpu && hw_intel=true
detect_amd_gpu && hw_amd=true
detect_nvidia && hw_nvidia=true
detect_thinkpad && hw_thinkpad=true

if [[ "$hw_nvidia" == true ]]; then
    nvidia_bus_id="$(detect_nvidia_bus_id || true)"
    if [[ "$hw_intel" == true ]]; then
        intel_bus_id="$(detect_intel_bus_id || true)"
    elif [[ "$hw_amd" == true ]]; then
        amdgpu_bus_id="$(detect_amd_bus_id || true)"
    fi
fi

printf '\nDetected hardware modules:\n'
printf '  Intel GPU: %s\n' "$hw_intel"
printf '  AMD GPU: %s\n' "$hw_amd"
printf '  NVIDIA GPU: %s\n' "$hw_nvidia"
printf '  ThinkPad: %s\n' "$hw_thinkpad"

if [[ "$hw_nvidia" == true && ( ( -z "$intel_bus_id" && -z "$amdgpu_bus_id" ) || -z "$nvidia_bus_id" ) ]]; then
    printf '  Note: my.nvidia requires both an iGPU (Intel or AMD) and NVIDIA PCI bus ID (PRIME hybrid).\n'
    printf '        Skipping my.nvidia automatically; configure it later with tools/edit.sh if needed.\n'
fi

# AI configuration
backend=cpu
webui=false

if has_module ai; then
    backend=$(gum choose \
        --header "Strata / LLM backend (accelerated drivers must already work)" \
        cpu cuda rocm vulkan) || exit 0

    if gum confirm "Enable local Open WebUI?"; then
        webui=true
    fi
fi

# Authentication
default_auth="Password only"
if detect_fingerprint; then
    default_auth="Fingerprint"
fi

auth=$(gum choose \
    --header "Biometric authentication" \
    --selected="$default_auth" \
    "Password only" \
    "Fingerprint" \
    "Howdy" \
    "Fingerprint and Howdy") || exit 0

fingerprint=false
howdy=false
camera="/dev/video2"

case "$auth" in
    "Fingerprint")
        fingerprint=true
        ;;
    "Howdy")
        howdy=true
        ;;
    "Fingerprint and Howdy")
        fingerprint=true
        howdy=true
        ;;
esac

if [[ "$howdy" == true ]]; then
    printf '\nAvailable camera devices:\n'
    ls /dev/video* 2>/dev/null || true

    camera=$(gum input \
        --header "Howdy camera device" \
        --value "$camera") || exit 0

    [[ "$camera" == /dev/video* ||
       "$camera" == /dev/v4l/* ]] ||
        die "Invalid camera path."

    echo "Howdy must be enrolled and tested before relying on it."
fi

# Generate configuration in a temporary directory
temporary="$(mktemp -d)"
trap 'rm -rf -- "$temporary"' EXIT

cp "$base/hardware-configuration.nix" \
    "$temporary/hardware-configuration.nix"

# Extract any LUKS disk encryption lines from configuration.nix
luks_lines=$(
    grep -E '^[[:space:]]*boot\.initrd\.luks\.' "$base/configuration.nix" || true
)

if [[ -d /sys/firmware/efi ]]; then
    bootloader_choice=$(gum choose \
        --header "Bootloader (UEFI)" \
        --selected="limine" \
        limine grub systemd-boot) || exit 0
else
    bootloader_choice=$(gum choose \
        --header "Bootloader (Legacy BIOS)" \
        --selected="grub" \
        grub limine) || exit 0
fi

case "$bootloader_choice" in
    limine)
        if [[ -d /sys/firmware/efi ]]; then
            bootloader_nix="  boot.loader.limine.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;"
        else
            bootloader_nix="  boot.loader.limine.enable = true;"
        fi
        ;;
    grub)
        if [[ -d /sys/firmware/efi ]]; then
            bootloader_nix="  boot.loader.grub = {
    enable = true;
    efiSupport = true;
    device = \"nodev\";
    useOSProber = true;
  };
  boot.loader.efi.canTouchEfiVariables = true;"
        else
            bootloader_nix="  boot.loader.grub = {
    enable = true;
    useOSProber = true;
  };"
        fi
        ;;
    systemd-boot)
        bootloader_nix="  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;"
        ;;
esac

{
    cat <<NIXCONF
{ config, lib, ... }:

{
  imports = [
    ./hardware-configuration.nix
  ];

  networking.hostName = $(quote_nix "$host");
  networking.networkmanager.enable = true;

$bootloader_nix

$luks_lines

  time.timeZone = $(quote_nix "$timezone");
  i18n.defaultLocale = $(quote_nix "$locale");

  services.xserver.xkb = {
    layout = $(quote_nix "$keyboard");
    variant = $(quote_nix "$variant");
  };

  users.users.\${config.my.user.name} = {
    isNormalUser = true;
    extraGroups = [
      "networkmanager"
      "wheel"
    ];
  };

  system.stateVersion = $(quote_nix "$state");

  home-manager.users.\${config.my.user.name}.home.stateVersion =
    $(quote_nix "$state");

  my = {
    user = {
      name = $(quote_nix "$user");
      home = $(quote_nix "$home");
      timezone = $(quote_nix "$timezone");
      locale = $(quote_nix "$locale");
      regionalLocale = $(quote_nix "$regional");

      keyboard = {
        layout = $(quote_nix "$keyboard");
        variant = $(quote_nix "$variant");
      };
    };

    secrets.enable = false;
    fingerprint.enable = $fingerprint;

    howdy = {
      enable = $howdy;
      device = $(quote_nix "$camera");
      login.enable = $howdy;
      lockscreen.enable = $howdy;
    };
NIXCONF

    for module in "${modules[@]}"; do
        if has_module "$module"; then
            printf '    %s.enable = true;\n' "$module"
        fi
    done

    if has_module ai; then
        printf '    ai.backend = "%s";\n' "$backend"
        printf '    ai.openWebUI.enable = %s;\n' "$webui"
    fi

    if has_module virtualisation; then
        printf '    virtualisation.libvirt.enable = true;\n'
        printf '    virtualisation.containers.enable = true;\n'
    fi

    if [[ "$hw_intel" == true ]]; then
        printf '    intel.enable = true;\n'
    fi

    if [[ "$hw_amd" == true ]]; then
        printf '    amd.enable = true;\n'
    fi

    if [[ "$hw_nvidia" == true && -n "$intel_bus_id" && -n "$nvidia_bus_id" ]]; then
        printf '    nvidia = {\n      enable = true;\n      intelBusId = "%s";\n      nvidiaBusId = "%s";\n    };\n' \
            "$intel_bus_id" "$nvidia_bus_id"
    elif [[ "$hw_nvidia" == true && -n "$amdgpu_bus_id" && -n "$nvidia_bus_id" ]]; then
        printf '    nvidia = {\n      enable = true;\n      amdgpuBusId = "%s";\n      nvidiaBusId = "%s";\n    };\n' \
            "$amdgpu_bus_id" "$nvidia_bus_id"
    fi

    if [[ "$hw_thinkpad" == true ]]; then
        printf '    thinkpad.enable = true;\n'
    fi

    printf '  };\n}\n'

} > "$temporary/default.nix"

if command -v nixfmt >/dev/null 2>&1; then
    nixfmt "$temporary/default.nix"
fi

printf '\nGenerated host configuration:\n\n'
cat "$temporary/default.nix"

gum confirm "Create host $host in the repository?" || exit 0

# Do not overwrite an existing host.
mkdir -p "$ROOT/hosts"
mkdir "$destination" ||
    die "Host directory already exists."

cp -r "$temporary/." "$destination/"

printf '\nHost generated at %s\n' "$destination"

echo "Review all copied installation files before staging."
echo "Git staging stores their contents in the local repository."
echo "Do not stage plaintext credentials or personal keys."

if ! gum confirm "Stage the reviewed host configuration?"; then
    echo "Host files retained without staging or activation."
    exit 0
fi

git add -- "$destination"

# Evaluate the new host
"${NIX[@]}" eval --raw \
    "$ROOT#nixosConfigurations.$host.config.system.build.toplevel.drvPath"

printf '\nEvaluation successful.\n'

if gum confirm "Build the new system?"; then
    nixos-rebuild build --flake "$ROOT#$host"
else
    exit 0
fi

printf '\nBuild successful.\n'

if gum confirm "Activate this configuration on this machine?"; then
    sudo nixos-rebuild switch --flake "$ROOT#$host"

    if gum confirm "Link /etc/nixos to this repository?"; then
        bash "$ROOT/tools/link-config.sh"
    fi
fi

# Secrets remain disabled until explicitly provisioned.
if [[ "$deployment" == "Personal fleet member" ]]; then
    printf '\nPersonal fleet secrets are not yet provisioned.\n'
    echo "Generate and authorise a machine age key separately."
else
    printf '\nIndependent installation: inherited secrets disabled.\n'
fi

if [[ "$fingerprint" == true ]]; then
    printf '\nFingerprint enrolment:\n'
    echo "  fprintd-enroll"
    echo "  fprintd-verify"
fi

if [[ "$howdy" == true ]]; then
    printf '\nHowdy enrolment (verify camera compatibility first):\n'
    echo "  sudo howdy add"
    echo "  sudo howdy test"
    echo "Keep password authentication available."
fi

if has_module ai; then
    printf '\nStrata setup (one-time inside strata-fhs):\n'
    echo "  strata-fhs"
    echo "  curl -fsSL --connect-timeout 15 --max-time 120 https://github.com/Niko1221/Strata/releases/latest/download/install.sh -o install.sh && sh install.sh && rm install.sh"
    echo "  strata launch"
    echo "Note: default port 8080 conflicts with Open WebUI if both run at once."
fi

printf '\nHost setup finished.\n'
printf 'Review and commit the configuration when ready.\n'
