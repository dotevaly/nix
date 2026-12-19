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

detect_thinkpad() {
    grep -qi 'thinkpad' /sys/class/dmi/id/product_version /sys/class/dmi/id/sys_vendor 2>/dev/null
}

detect_nvidia() {
    detect_gpus | grep -qiE 'nvidia|\[10de:'
}

detect_intel_gpu() {
    detect_gpus | grep -qiE 'intel|\[8086:'
}

detect_amd_gpu() {
    detect_gpus | grep -qiE '\[1002:|\bamd\b|\bati\b'
}

detect_fingerprint() {
    lsusb 2>/dev/null | grep -qiE 'fingerprint|synaptics|goodix|elan|validity|authentec|fpc|focaltech'
}

pci_to_nix_bus_id() {
    # Convert 0000:01:00.0 -> PCI:1:0:0
    local addr="$1"
    addr="${addr#*:}"
    local bus="${addr%%:*}"
    local rest="${addr#*:}"
    local dev="${rest%%.*}"
    local func="${rest#*.}"
    printf 'PCI:%d:%d:%d\n' "0x$bus" "0x$dev" "0x$func"
}

detect_intel_bus_id() {
    local addr
    addr=$(detect_gpus | grep -iE 'intel|\[8086:' | head -n1 | awk '{print $1}')
    [[ -n "$addr" ]] && pci_to_nix_bus_id "$addr"
}

detect_amd_bus_id() {
    local addr
    addr=$(detect_gpus | grep -iE '\[1002:|\bamd\b|\bati\b' | head -n1 | awk '{print $1}')
    [[ -n "$addr" ]] && pci_to_nix_bus_id "$addr"
}

detect_nvidia_bus_id() {
    local addr
    addr=$(detect_gpus | grep -iE 'nvidia|\[10de:' | head -n1 | awk '{print $1}')
    [[ -n "$addr" ]] && pci_to_nix_bus_id "$addr"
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
