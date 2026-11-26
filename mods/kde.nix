{ config, lib, ... }:

{
  options.my.kde.enable =
    lib.mkEnableOption "KDE Plasma desktop";

  config = lib.mkIf config.my.kde.enable {
    services.xserver.enable = true;
    services.displayManager.sddm.enable = true;
    services.desktopManager.plasma6.enable = true;

    services.xserver.xkb = {
      layout = "us";
      variant = "euro";
    };
  };
}
