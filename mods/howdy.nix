{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.my.howdy;
in
{
  options.my.howdy = {
    enable = lib.mkEnableOption "Howdy facial recognition";

    device = lib.mkOption {
      type = lib.types.str;
      default = "/dev/video2";
      description = "Camera device used for facial recognition";
    };

    login.enable = lib.mkEnableOption "Howdy authentication for SDDM";

    lockscreen.enable = lib.mkEnableOption "Howdy authentication for KDE lockscreen";

    irEmitter.enable = lib.mkEnableOption "Infrared camera emitter";
  };

  config = lib.mkIf cfg.enable {
    services.howdy = {
      enable = true;
      control = "sufficient";

      settings = {
        video = {
          device_path = cfg.device;
          timeout = 4;
        };

        core = {
          abort_if_ssh = true;
          abort_if_lid_closed = true;
        };

        snapshots = {
          save_failed = false;
          save_successful = false;
        };
      };
    };

    # Do not implicitly enable facial recognition everywhere.
    security.pam.howdy.enable = false;

    security.pam.services = {
      sddm.howdy.enable = cfg.login.enable;
      kde.howdy.enable = cfg.lockscreen.enable;
    };

    services.linux-enable-ir-emitter.enable = cfg.irEmitter.enable;

    environment.systemPackages = with pkgs; [
      v4l-utils
    ];
  };
}
