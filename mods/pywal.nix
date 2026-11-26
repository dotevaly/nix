{ config, lib, pkgs, ... }:

{
  options.my.pywal.enable =
    lib.mkEnableOption "Dynamic wallpaper colour generation";

  config = lib.mkIf config.my.pywal.enable {
    environment.systemPackages = with pkgs; [
      pywal16
      imagemagick
    ];
  };
}
