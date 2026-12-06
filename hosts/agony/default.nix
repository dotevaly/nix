{ config, pkgs, ... }:

{
  imports = [
    ./hardware-configuration.nix
  ];

  # Host identity
  networking.hostName = "Agony";
  networking.networkmanager.enable = true;

  # Bootloader
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
  boot.kernelPackages = pkgs.linuxPackages_latest;

  # Encrypted swap
  boot.initrd.luks.devices."luks-2efca210-ed98-414d-a05b-6a5e9b3eeefb".device =
    "/dev/disk/by-uuid/2efca210-ed98-414d-a05b-6a5e9b3eeefb";

  # User
  users.users.${config.my.user.name} = {
    isNormalUser = true;
    description = "Eva Smits";
    extraGroups = [
      "networkmanager"
      "wheel"
    ];
  };

  # Home Manager
  home-manager.users.${config.my.user.name}.home.stateVersion = "26.05";

  # Modules
  my = {
    media.enable = true;
    lockscreen = {
      enable = true;
      fingerprint = true;
      idleTimeout = 300;
      lockBeforeSleep = true;
    };

    vscode = {
      enable = true;
      mutableExtensions = true;
    };

    sable.enable = true;
    gaming = {
      enable = true;
      steam.localTransfer = true;
    };

    kwallet = {
      enable = true;
      passwordLogin = true;
    };

    plymouth = {
      enable = true;
      theme = "mikuboot";
      quiet = true;
      showDelay = 0;
    };

    user.name = "eva";
    ai = {
      enable = true;
      backend = "cuda";
      openWebUI.enable = true;
      intelNpu.enable = true;
      cudaToolkit.enable = true;
    };

    virtualisation = {
      enable = true;
      libvirt.enable = true;
      containers.enable = true;
    };

    networking.enable = true;
    music.enable = true;
    development.enable = true;
    cad.enable = true;
    engineering.enable = true;
    pywal.enable = true;
    nextcloud.enable = true;
    mango.enable = true;
    kitty.enable = true;
    fonts.enable = true;
    librewolf.enable = true;
    intel = {
      enable = true;
      xe = {
        enable = true;
        deviceId = "7d51";
      };
    };

    nvidia = {
      enable = true;
      intelBusId = "PCI:0:2:0";
      nvidiaBusId = "PCI:1:0:0";
    };

    thinkpad = {
      enable = true;
      battery = {
        enable = true;
        start = 75;
        stop = 95;
      };
    };

    fingerprint.enable = true;

    standard.enable = true;
    shell.enable = true;
    secrets.enable = true;
    secrets.sshFile = ../../secrets/ssh.yaml;
    audio.enable = true;
    kde.enable = true;
  };

  # Additional services
  services.printing.enable = true;

  system.stateVersion = "26.05";

  my.wallass.enable = true;

  my.wallpaperEffects = {
    enable = true;

    model = "isnet-anime";
    inpainting = "opencv";
    resolution = 1024;

    transition = {
      effect = "layered";
      backgroundEffect = "wave";
      fallback = "fade";

      fps = 60;

      foregroundOut = 0.35;
      backgroundDuration = 0.65;
      foregroundIn = 0.45;
    };
  };

  my.flatpak = {
    enable = true;
    autoUpdate = true;
    updateInterval = "daily";
    strict = false;

    packages = [
      "org.vinegarhq.Sober"
    ];
  };

}
