# NixOS Fleet Configuration

My personal, modular NixOS configuration for managing multiple
machines through a single Git repository.

Built around Nix Flakes, nixos-unstable, Home Manager and
SOPS, with an emphasis on reproducibility, modularity,
privacy and declarative system management.

## Repository structure

```text
.
├── flake.nix
├── flake.lock
├── .sops.yaml
├── .gitignore
├── README.md
├── hosts/
│   └── agony/
│       ├── default.nix
│       └── hardware-configuration.nix
├── mods/
│   ├── default.nix
│   ├── core.nix
│   ├── standard.nix
│   ├── shell.nix
│   ├── audio.nix
│   ├── kde.nix
│   └── secrets.nix
└── secrets/
    └── ssh.yaml
```

## Hosts

| Host | Hardware | Purpose |
|------|----------|---------|
| Agony | Lenovo ThinkPad P16v Gen 3 | Engineering, development and daily use |

Additional hosts can be added without modifying existing
machine configurations.

## Modules

| Module | Option | Description |
|--------|--------|-------------|
| Core | Always enabled | Locales, timezone, Nix and Home Manager settings |
| Standard | `my.standard.enable` | LibreWolf, LibreOffice, Okular, Dolphin and Bitwarden |
| Shell | `my.shell.enable` | Zsh, Oh My Zsh, Neovim, Hyfetch, Fastfetch and SSH |
| Audio | `my.audio.enable` | PipeWire, ALSA and PulseAudio compatibility |
| KDE | `my.kde.enable` | KDE Plasma 6 and SDDM |
| Secrets | `my.secrets.enable` | SOPS and age encrypted secrets |

Modules are imported through `mods/default.nix` and enabled
individually in each host's configuration.

### Example

```nix
my = {
  standard.enable = true;
  shell.enable = true;
  audio.enable = true;
  kde.enable = true;
  secrets.enable = true;
};
```

## Usage

### Clone

```sh
git clone https://codeberg.org/evaly/nix.git
cd nix
```

### Build

Build the configuration without activating it:

```sh
sudo nixos-rebuild build --flake .#Agony
```

### Apply

Build and activate the configuration:

```sh
sudo nixos-rebuild switch --flake .#Agony
```

When the hostname matches the flake output, the host can
be selected automatically:

```sh
sudo nixos-rebuild switch --flake .
```

### Update

Update all flake inputs:

```sh
nix flake update
```

Update only nixpkgs:

```sh
nix flake update nixpkgs
```

Apply the updated configuration:

```sh
sudo nixos-rebuild switch --flake .
```

### Rollback

```sh
sudo nixos-rebuild switch --rollback
```

Previous system generations can also be selected from
the bootloader.

## Secrets management

Secrets are encrypted using SOPS and age.

Each machine has its own age identity, while a separate
personal identity allows secrets to be edited and recovered.

- Personal identity: `~/.config/sops/age/keys.txt`
- Machine identity: `/var/lib/sops-nix/key.txt`
- Recipient configuration: `.sops.yaml`
- Encrypted secrets: `secrets/`

Private age identities are never committed to this repository.

Decryption takes place during system activation, keeping
plaintext secrets outside the Nix store.

### Editing secrets

```sh
sops secrets/ssh.yaml
sudo nixos-rebuild switch --flake .
```

### SSH

The complete SSH host configuration is encrypted using SOPS.
Home Manager links the decrypted configuration into
`~/.ssh/config`.

SSH private keys are managed independently through Bitwarden's
SSH agent.

```sh
ssh-add -L
```

The repository does not contain SSH private keys, disk
encryption credentials or plaintext server configurations.

## Adding a host

1. Create a directory under `hosts/`.
2. Add the machine's hardware configuration.
3. Define its hostname, bootloader, users and enabled modules.
4. Register the host in `flake.nix`.
5. Provision a machine-specific age identity if required.
6. Add its public age recipient to `.sops.yaml`.
7. Update the recipient list of relevant encrypted secrets.
8. Build and test the configuration before activation.

Hardware configurations and filesystem UUIDs are
machine-specific and should not be reused blindly.

Keep `system.stateVersion` at the version corresponding
to the machine's initial NixOS installation.

## Roadmap

- [x] Flake-based NixOS unstable
- [x] Multi-host architecture
- [x] Modular system configuration
- [x] Home Manager integration
- [x] Standard application suite
- [x] Declarative shell environment
- [x] Bitwarden SSH agent
- [x] SOPS and age
- [x] Encrypted SSH configuration
- [ ] Declarative Wi-Fi credentials
- [ ] Custom Neovim configuration
- [ ] LibreWolf preferences and extensions
- [ ] Declarative Hyfetch configuration
- [ ] NVIDIA hybrid graphics
- [ ] Laptop power management
- [ ] Secure Boot with Lanzaboote
- [ ] MangoWM
- [ ] Engineering suite
- [ ] Development suite
- [ ] Music production suite
- [ ] AI and compute suite
- [ ] Gaming and VR suites
- [ ] Custom version management script (nix-ver.sh)

## Design principles

- Hosts describe what is enabled.
- Modules describe how functionality is implemented.
- Home Manager manages the user environment.
- SOPS manages sensitive configuration.
- Git manages configuration history.
- NixOS generations manage deployment history.
- Machine-specific configuration stays within its host directory.

## Resources

- [NixOS](https://nixos.org/)
- [NixOS Wiki](https://wiki.nixos.org/)
- [NixOS Options](https://search.nixos.org/options)
- [Home Manager](https://github.com/nix-community/home-manager)
- [sops-nix](https://github.com/Mic92/sops-nix)
- [SOPS](https://github.com/getsops/sops)
- [age](https://github.com/FiloSottile/age)

## Disclaimer

This repository contains my personal system configurations.
It is primarily intended for my own hardware and requirements.

A fresh installation requires machine-specific hardware
configuration and separately provisioned secrets.
