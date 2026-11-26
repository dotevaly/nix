#!/usr/bin/env bash

detect_cpu() {
    case "$(grep -m1 vendor_id /proc/cpuinfo)" in
        *GenuineIntel*) echo intel ;;
        *AuthenticAMD*) echo amd ;;
        *) echo unknown ;;
    esac
}

detect_chassis() {
    local chassis

    chassis="$(cat /sys/class/dmi/id/chassis_type 2>/dev/null || true)"

    case "$chassis" in
        8|9|10|11|14|30|31|32) echo laptop ;;
        17|23|28|29) echo server ;;
        *) echo workstation ;;
    esac
}

detect_gpus() {
    lspci -Dnn 2>/dev/null |
        grep -Ei 'VGA compatible|3D controller|Display controller' ||
        true
}

hardware_summary() {
    printf 'Hostname:     %s\n' "$(hostname)"
    printf 'Architecture: %s\n' "$(uname -m)"
    printf 'CPU vendor:   %s\n' "$(detect_cpu)"
    printf 'Machine type: %s\n' "$(detect_chassis)"

    if [[ -d /sys/firmware/efi ]]; then
        printf 'Boot mode:    UEFI\n'
    else
        printf 'Boot mode:    Legacy BIOS\n'
    fi

    printf '\nGraphics devices:\n'
    detect_gpus

    printf '\nMemory:\n'
    free -h

    printf '\nStorage:\n'
    lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS

    printf '\nUSB devices:\n'
    lsusb 2>/dev/null || true

    printf '\nCamera devices:\n'
    ls /dev/video* 2>/dev/null || true
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    hardware_summary
fi
