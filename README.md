# nixos config

my modular nixos configuration for managing a few machines from one git repo. runs on `nixos-unstable`, latest linux kernels, home manager, and sops.

> maintained in programming socks. please don't interrupt the rebuild :3

## repo layout

```text
.
├── flake.nix          # inputs, outputs, and shared modules
├── flake.lock         # pinned inputs
├── init.sh            # bootstrapper for fresh installs
├── nix-ver.sh         # interactive tui and cli wrapper
├── .sops.yaml         # age recipients for encrypted secrets
├── lib/
│   └── mk-hosts.nix   # auto-discovers hosts from hosts/
├── hosts/
│   ├── agony/         # thinkpad p16v gen 3 (intel + nvidia)
│   ├── umbreon/       # amd + nvidia hybrid workstation/laptop
│   └── sylveon/       # full amd + rocm machine
├── mods/              # toggleable system and home-manager modules
├── secrets/           # sops-encrypted secrets
└── tools/             # setup, editing, hardware detection, and export scripts
```

hosts are picked up automatically by [`lib/mk-hosts.nix`](lib/mk-hosts.nix). any directory under `hosts/` with a `default.nix` becomes a `nixosConfigurations.<hostName>` output without having to touch `flake.nix`.

## machines

every machine gets `mods/core.nix` automatically: flakes enabled, unfree allowed, locale and timezone defaults, on-demand `sshd`, and `pkgs.linuxPackages_latest` so everything stays on the latest kernel.

| host | hardware / stack | role |
|------|------------------|------|
| `Agony` | intel + nvidia (cuda), thinkpad p16v gen 3, fingerprint | daily driver for engineering, cad, dev, ai, and gaming |
| `Umbreon` | amd + nvidia (cuda), howdy + ir emitter, mikuboot | desktop for ai, media, photography, and dynamic wallpapers |
| `Sylveon` | amd + rocm, mikuboot | all-amd compute, gaming, media, and maximum trans-flag energy |

## modules

all modules live in `mods/` and get imported through `mods/default.nix`. host configs stay small and only define hardware quirks plus whichever `my.*` options they want turned on.

### core & security
- `core` (always on): latest kernel (`linuxPackages_latest`), flakes, unfree packages, locales, timezone, home manager, manual-start `sshd`
- `my.user`: user identity, locale, and keyboard defaults shared across modules
- `my.shell`: zsh, oh my zsh, neovim, hyfetch, fastfetch, ssh integration
- `my.secrets`: sops + age secrets decrypted at activation time
- `my.kwallet`: encrypted credential storage and pam unlocking
- `my.fingerprint`: `fprintd` fingerprint auth
- `my.howdy`: infrared facial recognition for sddm and kde lockscreen

### desktop & visuals
- `my.kde`: plasma 6, sddm, and declarative `plasma-manager` config
- `my.mango`: mangowm wayland compositor with waybar, rofi, and mako
- `my.kitty`: gpu-accelerated terminal
- `my.fonts`: noto, general fonts, and nerd fonts
- `my.pywal`: wallpaper-based color palettes (`pywal16`)
- `my.wallass` & `my.wallpaperEffects`: wallpaper assignment and subject-aware transitions
- `my.lockscreen`: veila lockscreen
- `my.plymouth`: boot splash powered by mikuboot (yes, hatsune miku boots my computers)
- `my.audio`: pipewire, alsa, and pulseaudio compatibility

### apps & daily use
- `my.standard`: libreoffice, dolphin, okular, bitwarden, thunderbird
- `my.librewolf`: hardened browser with declarative extensions and custom css
- `my.nextcloud`: desktop sync client
- `my.sable`: sable matrix client
- `my.flatpak`: declaratively managed flatpaks (with optional update on activation)
- `my.media`: media viewers, processing, and photography tools
- `my.gaming`: steam (with remote play / local transfer firewall options), prism launcher, proton, native games

### dev, engineering & workloads
- `my.engineering`: kicad, qucs-s, ngspice, octave, fpga tools, rnote
- `my.cad`: freecad, blender, openscad, and 3d printing slicers
- `my.development` & `my.vscode`: compilers, embedded toolchains, debuggers, and declarative vs code + extensions
- `my.music`: ardour, reaper, guitarix, audio plugins, easyeffects
- `my.networking`: wireshark, diagnostics, vpn tools, irc
- `my.ai`: strata (`strata-fhs`), `llama.cpp` (+ server), open webui, cuda / rocm / openvino backends
- `my.virtualisation`: qemu, kvm, libvirt, rootless podman, distrobox

### hardware
- `my.intel`: intel graphics (+ optional `xe` driver)
- `my.amd`: amdgpu graphics support
- `my.nvidia`: nvidia prime hybrid graphics (intel or amd igpu + open kernel modules + latest driver)
- `my.thinkpad`: thinkpad tweaks and battery charge thresholds

## usage

### clone

```sh
git clone https://github.com/dotEvaly/nix.git
cd nix
```

### using `nix-ver.sh` (recommended)

there's an interactive tui/cli wrapper included so i don't have to remember flags at 2am:

```sh
./nix-ver.sh              # open interactive menu
./nix-ver.sh rebuild      # build and switch the current host
./nix-ver.sh build        # dry build without activating
./nix-ver.sh update       # update flake inputs
./nix-ver.sh rollback     # undo whatever i just broke
./nix-ver.sh doctor       # system, git, gpu, storage & service diagnostics
./nix-ver.sh audit        # scan for non-portable paths or stray secrets
./nix-ver.sh new-host     # onboard a new machine
```

you can target a different host with `NIX_HOST=Agony ./nix-ver.sh build`.

### raw nixos commands

```sh
# build without activating
nixos-rebuild build --flake .#Agony

# build and activate (auto-detects host when hostname matches)
sudo nixos-rebuild switch --flake .

# update flake inputs
nix flake update
nix flake update nixpkgs

# roll back to the previous generation
sudo nixos-rebuild switch --rollback
```

## setting up a new machine

on a fresh nixos install, you can bootstrap directly with [`init.sh`](init.sh), which clones the repo and runs [`tools/setup.sh`](tools/setup.sh):

```sh
bash init.sh
```

the setup script detects your hardware (gpus, pci bus ids, thinkpad, fingerprint reader), lets you pick a profile and modules, keeps your existing `hardware-configuration.nix`, luks entries, and `system.stateVersion`, and evaluates the new host before activating anything.

### strata setup

on machines with `my.ai` enabled, run the one-time installer inside `strata-fhs` (which includes `$HOME/.local/bin` on `PATH` and wires up cuda / rocm / vulkan based on `my.ai.backend`):

```sh
strata-fhs
curl -fsSL --connect-timeout 15 --max-time 120 \
  https://github.com/Niko1221/Strata/releases/latest/download/install.sh -o install.sh
sh install.sh
rm install.sh
strata launch
```

afterwards you can start it directly with `strata-fhs strata launch`.

> note: strata's default server port (`8080`) conflicts with `services.open-webui` when both run at the same time. on cuda hosts, you can verify gpu visibility inside `strata-fhs` with `echo "$CUDA_PATH"` and `nvidia-smi`.

## secrets

secrets are encrypted with `sops` and `age` so plaintext credentials stay out of git and `/nix/store`.

- personal age key: `~/.config/sops/age/keys.txt`
- machine age key: `/var/lib/sops-nix/key.txt`
- recipients: [`.sops.yaml`](.sops.yaml)

```sh
sops secrets/ssh.yaml
sudo nixos-rebuild switch --flake .
```

ssh private keys live in bitwarden's ssh agent instead of on disk in this repo.

## notes & conventions

- host files only declare what should be enabled; modules handle the actual implementation.
- `core.nix` keeps fleet-wide defaults (like staying on the latest kernel) in one place.
- machine-specific hardware configs and uuids stay inside `hosts/<name>/`.
- `system.stateVersion` is never bumped blindly on existing installs.
- if something breaks, roll back and deal with it after estrogen kicks in.

## disclaimer

this is my personal config tailored to my own hardware and habits. feel free to borrow ideas or modules, just make sure you swap out the hardware configs, pci bus ids, and secrets before applying it to your own machine.
