{ config, lib, pkgs, ... }:

{
  imports = [
    ./hardware-configuration.nix
  ];

  networking.hostName = "Umbreon";
  networking.networkmanager.enable = true;

  boot.kernelPackages = pkgs.linuxPackages_latest;

  boot.loader.limine.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  boot.initrd.luks.devices."luks-bb6c6b12-f739-4e7c-b96c-c7a8a479934f".device = "/dev/disk/by-uuid/bb6c6b12-f739-4e7c-b96c-c7a8a479934f";

  time.timeZone = "Europe/Amsterdam";
  i18n.defaultLocale = "en_GB.UTF-8";

  services.xserver.xkb = {
    layout = "us";
    variant = "";
  };

  users.users.${config.my.user.name} = {
    isNormalUser = true;
    extraGroups = [
      "networkmanager"
      "wheel"
    ];
  };

  system.stateVersion = "26.11";

  home-manager.users.${config.my.user.name}.home.stateVersion =
    "26.11";

  my = {
    user = {
      name = "eva";
      home = "/home/eva";
      timezone = "";
      locale = "en_GB.UTF-8";
      regionalLocale = "en_GB.UTF-8";

      keyboard = {
        layout = "us";
        variant = "";
      };
    };

    secrets.enable = false;
    fingerprint.enable = false;

    howdy = {
      enable = true;
      device = "/dev/video2";
      login.enable = true;
      lockscreen.enable = true;
      irEmitter.enable = true;
    };
    shell.enable = true;
    standard.enable = true;
    fonts.enable = true;
    audio.enable = true;
    kde.enable = true;
    mango.enable = true;
    kitty.enable = true;
    pywal.enable = true;
    librewolf.enable = true;
    nextcloud.enable = true;
    media.enable = true;
    music.enable = true;
    sable.enable = true;
    flatpak.enable = true;
    engineering.enable = true;
    cad.enable = true;
    development.enable = true;
    vscode.enable = true;
    networking.enable = true;
    amd.enable = true;
    nvidia = {
      enable = true;
      amdgpuBusId = "PCI:6:0:0";
      nvidiaBusId = "PCI:5:0:0";
    };
    virtualisation.enable = true;
    gaming.enable = true;
    lockscreen.enable = true;
    wallpaperEffects.enable = true;
    wallass.enable = true;
    kwallet.enable = true;
    plymouth.enable = true;
    ai.backend = "cuda";
    ai.openWebUI.enable = true;
    ai.llamaCpp.enable = true;
    ai.llamaCpp.server.enable = true;
    ai.intelNpu.enable = true;
    ai.cudaToolkit.enable = true;
    virtualisation.libvirt.enable = true;
    virtualisation.containers.enable = true;
    media.photography.enable = true;
    gaming.steam.remotePlay = true;
    gaming.steam.localTransfer = true;
    lockscreen.fingerprint = true;
    flatpak.updateOnActivation = true;
    ai.enable = true;
  };
}
