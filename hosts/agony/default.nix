{ pkgs, ... }:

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
  users.users.eva = {
    isNormalUser = true;
    description = "Eva Smits";
    extraGroups = [
      "networkmanager"
      "wheel"
    ];
  };

  # Home Manager
  home-manager.users.eva.home.stateVersion = "26.05";

  # Modules
  my = {
    standard.enable = true;
    shell.enable = true;
    secrets.enable = true;
    audio.enable = true;
    kde.enable = true;
  };

  # Additional services
  services.printing.enable = true;

  system.stateVersion = "26.05";
}
