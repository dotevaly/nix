{ config, lib, ... }:

{
  imports = [
    ./hardware-configuration.nix
  ];

  networking.hostName = "Sylveon";
  networking.networkmanager.enable = true;

  boot.loader.limine.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;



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
      timezone = "Europe/Amsterdam";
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
      enable = false;
      device = "/dev/video2";
      login.enable = false;
      lockscreen.enable = false;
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
    ai.enable = true;
    virtualisation.enable = true;
    gaming.enable = true;
    lockscreen.enable = true;
    wallpaperEffects.enable = true;
    wallass.enable = true;
    kwallet.enable = true;
    plymouth.enable = true;
    ai.backend = "rocm";
    ai.openWebUI.enable = true;
    virtualisation.libvirt.enable = true;
    virtualisation.containers.enable = true;
    amd.enable = true;
    ai.llamaCpp.enable = true;
    ai.llamaCpp.server.enable = true;
  };
}
