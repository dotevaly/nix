{ config, lib, ... }:

{
  options.my.fingerprint.enable =
    lib.mkEnableOption "Fingerprint reader support";

  config = lib.mkIf config.my.fingerprint.enable {
    services.fprintd = {
      enable = true;
      enablePam = false;
    };

    security.pam.services = {
      sudo.fprintAuth = true;
      polkit-1.fprintAuth = true;
      sddm.fprintAuth = true;
      kde-fingerprint.fprintAuth = true;
    };
  };
}
