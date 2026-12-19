# nixos fleet configuration ✦

my personal, modular nixos configuration for orchestrating multiple machines from a single git repository. built for reproducibility, declarative chaos, and mild world domination — all on `nixos-unstable`, latest linux kernels, home manager, and sops.

> carefully engineered in programming socks. do not attempt to stop the rebuild.

---

## repository layout

```text
.
├── flake.nix          # inputs, flake outputs, and common modules
├── flake.lock         # pinned reality
├── init.sh            # one-shot bootstrapper for fresh victims (machines)
├── nix-ver.sh         # interactive tui & cli fleet manager
├── .sops.yaml         # age recipients for encrypted secrets
├── lib/
│   └── mk-hosts.nix   # automatic host discovery from hosts/
├── hosts/
│   ├── agony/         # thinkpad p16v gen 3 (intel + nvidia)
│   ├── umbreon/       # amd + nvidia hybrid workstation/laptop
│   └── sylveon/       # full amd + rocm machine
├── mods/              # toggleable system & home-manager modules
├── secrets/           # sops-encrypted secrets (no plaintext crimes here)
└── tools/             # onboarding, editing, hardware detection & export scripts
```

hosts are discovered automatically by [`lib/mk-hosts.nix`](lib/mk-hosts.nix) — any directory under `hosts/` containing a `default.nix` becomes a `nixosConfigurations.<hostName>` output without touching `flake.nix`.

---

## the fleet

every machine inherits `mods/core.nix` automatically: flakes enabled, unfree allowed, locales/timezone configured, manual-start `sshd`, and `pkgs.linuxPackages_latest` so the whole fleet always runs the latest kernel.

| host | stack | vibes & role |
|------|-------|--------------|
| `Agony` | intel + nvidia (cuda), thinkpad p16v gen 3, fingerprint | engineering, cad, dev, ai, gaming — daily driver of questionable sanity |
| `Umbreon` | amd + nvidia (cuda), howdy + ir emitter, mikuboot | full desktop + ai + media + photography + dynamic wallpapers |
| `Sylveon` | amd + rocm, mikuboot | all-red compute, gaming, media, and maximum trans-flag energy |

---

## modules

all modules live in `mods/` and are imported via `mods/default.nix`. hosts stay tiny and declarative — they only declare hardware quirks and which `my.*` switches to flip on.

### core & security
- **`core`** *(always enabled)* — latest kernel (`linuxPackages_latest`), flakes, unfree packages, locales, timezone, home manager, on-demand `sshd`
- **`my.user`** — user identity, locale, and keyboard defaults shared across modules
- **`my.shell`** — zsh, oh my zsh, neovim, hyfetch, fastfetch, ssh integration
- **`my.secrets`** — sops + age encrypted secrets decrypted at activation time
- **`my.kwallet`** — encrypted credential storage and pam unlocking
- **`my.fingerprint`** — `fprintd` fingerprint auth
- **`my.howdy`** — infrared facial recognition for sddm & kde lockscreen

### desktop & aesthetics
- **`my.kde`** — plasma 6, sddm, and declarative `plasma-manager` tweaks
- **`my.mango`** — mangowm wayland compositor with waybar, rofi, and mako
- **`my.kitty`** — gpu-accelerated terminal
- **`my.fonts`** — noto, general-purpose fonts, and nerd fonts
- **`my.pywal`** — wallpaper-derived color palettes (`pywal16`)
- **`my.wallass`** & **`my.wallpaperEffects`** — wallpaper assignment and subject-aware transitions
- **`my.lockscreen`** — veila lockscreen
- **`my.plymouth`** — graphical boot splash powered by mikuboot
- **`my.audio`** — pipewire, alsa, and pulseaudio compatibility

### apps & productivity
- **`my.standard`** — libreoffice, dolphin, okular, bitwarden
- **`my.librewolf`** — hardened browser with declarative extensions and custom css
- **`my.nextcloud`** — desktop sync client
- **`my.sable`** — sable matrix client
- **`my.flatpak`** — declaratively managed flatpaks (with optional update on activation)
- **`my.media`** — media viewing, processing, and photography tools
- **`my.gaming`** — steam (with remote play / local transfer firewall options), prism launcher, proton, native games

### evil genius workloads
- **`my.engineering`** — kicad, qucs-s, ngspice, octave, fpga tools, rnote
- **`my.cad`** — freecad, blender, openscad, and 3d printing slicers
- **`my.development`** & **`my.vscode`** — compilers, embedded toolchains, debuggers, and declarative vs code + extensions
- **`my.music`** — ardour, reaper, guitarix, audio plugins, easyeffects
- **`my.networking`** — wireshark, diagnostics, vpn tools, irc
- **`my.ai`** — ollama, `llama.cpp` (+ server), open webui, cuda / rocm / openvino backends
- **`my.virtualisation`** — qemu, kvm, libvirt, rootless podman, distrobox

### hardware
- **`my.intel`** — intel graphics (+ optional modern `xe` driver)
- **`my.amd`** — amdgpu graphics support
- **`my.nvidia`** — nvidia prime hybrid graphics (intel or amd igpu + open kernel modules + latest driver)
- **`my.thinkpad`** — thinkpad-specific tweaks and battery charge thresholds

---

## usage

### clone

```sh
git clone https://github.com/dotEvaly/nix.git
cd nix
```

### using `nix-ver.sh` (recommended)

the repo ships with an interactive tui/cli wrapper so you don't have to memorize flags while half-asleep:

```sh
./nix-ver.sh              # open interactive menu
./nix-ver.sh rebuild      # build and switch the current host
./nix-ver.sh build        # dry build without activating
./nix-ver.sh update       # update flake inputs
./nix-ver.sh rollback     # undo your latest hubris
./nix-ver.sh doctor       # system, git, gpu, storage & service diagnostics
./nix-ver.sh audit        # scan for non-portable paths or stray secrets
./nix-ver.sh new-host     # onboard a new machine
```

override the target host with `NIX_HOST=Agony ./nix-ver.sh build`.

### raw nixos commands

```sh
# build without activating
nixos-rebuild build --flake .#Agony

# build and activate (auto-detects host when hostname matches)
sudo nixos-rebuild switch --flake .

# update flake inputs
nix flake update
nix flake update nixpkgs

# emergency time travel
sudo nixos-rebuild switch --rollback
```

---

## onboarding a new machine

on a fresh nixos install, you can bootstrap directly with [`init.sh`](init.sh) (clones the repo and launches [`tools/setup.sh`](tools/setup.sh)):

```sh
bash init.sh
```

the wizard detects your hardware (gpus, pci bus ids, thinkpad, fingerprint reader), lets you pick a profile and modules, preserves your existing `hardware-configuration.nix`, luks entries, and `system.stateVersion`, and evaluates the new host before activating anything.

---

## secrets management

secrets are encrypted with `sops` and `age`, keeping plaintext credentials out of git and out of `/nix/store`.

- personal age key: `~/.config/sops/age/keys.txt`
- machine age key: `/var/lib/sops-nix/key.txt`
- recipients: [`.sops.yaml`](.sops.yaml)

```sh
sops secrets/ssh.yaml
sudo nixos-rebuild switch --flake .
```

ssh private keys stay in bitwarden's ssh agent rather than on disk in this repo.

---

## design principles

- hosts declare *what* is enabled; modules implement *how*.
- `core.nix` keeps fleet-wide invariants (like running the latest kernel) in one place.
- machine-specific hardware config and uuids stay isolated inside `hosts/<name>/`.
- `system.stateVersion` is never bumped blindly on existing installs.
- if something breaks, roll back and pretend it was all part of the plan.

---

## disclaimer

this is my personal fleet configuration tailored to my own hardware and questionable desktop habits. feel free to steal ideas, modules, or chaos — just remember to swap out the hardware configs, pci bus ids, and secrets before deploying it onto your own machine.
