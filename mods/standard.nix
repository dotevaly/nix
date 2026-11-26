{ config, lib, pkgs, ... }:

{
  options.my.standard.enable =
    lib.mkEnableOption "Standard desktop applications";

  config = lib.mkIf config.my.standard.enable {

    environment.systemPackages = with pkgs; [
      librewolf
      libreoffice-qt
      kdePackages.okular
      kdePackages.dolphin
      bitwarden-desktop
    ];

  };
}
