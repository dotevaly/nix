{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.my.nextcloud.enable = lib.mkEnableOption "Nextcloud desktop integration";

  config = lib.mkIf config.my.nextcloud.enable {
    environment.systemPackages = with pkgs; [
      nextcloud-client
    ];

    home-manager.users.eva = {
      xdg.configFile."autostart/nextcloud.desktop".source =
        "${pkgs.nextcloud-client}/share/applications/com.nextcloud.desktopclient.nextcloud.desktop";
    };
  };
}
