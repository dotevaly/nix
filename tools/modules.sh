#!/usr/bin/env bash
# Shared module definitions for setup.sh and edit.sh.
# Keep in sync with mods/default.nix.

# All toggleable application and desktop modules under options.my.<name>.enable
# (Excludes always-on core/user, secrets, hardware, and biometric auth modules.)
ALL_MODULES=(
    shell
    standard
    fonts
    audio
    kde
    mango
    kitty
    pywal
    librewolf
    nextcloud
    media
    music
    sable
    flatpak
    engineering
    cad
    development
    vscode
    networking
    ai
    virtualisation
    gaming
    lockscreen
    wallpaperEffects
    wallass
    kwallet
    plymouth
)

# Default module selections per machine profile.
profile_default_modules() {
    case "$1" in
        minimal)
            echo "shell"
            ;;
        laptop)
            echo "shell,standard,fonts,audio,kde,kitty,librewolf"
            ;;
        workstation)
            echo "shell,standard,fonts,audio,kde,kitty,librewolf,development,vscode,networking"
            ;;
        server)
            echo "shell,networking"
            ;;
        *)
            echo "shell"
            ;;
    esac
}

# Modules enabled via lib.mkDefault true when another module is enabled.
# Format: "parent:child"
MODULE_IMPLIED_DEFAULTS=(
    "kde:fonts"
    "kde:audio"
    "kde:kitty"
    "mango:fonts"
    "mango:audio"
    "mango:kitty"
    "mango:pywal"
    "cad:flatpak"
)
