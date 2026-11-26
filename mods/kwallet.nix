{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.my.kwallet;
in
{
  options.my.kwallet = {
    enable = lib.mkEnableOption "KWallet credential storage";

    passwordLogin = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Use password authentication in SDDM for wallet unlocking";
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = with pkgs.kdePackages; [
      kwallet
      kwallet-pam
      kwalletmanager
    ];

    services.dbus.packages = [
      pkgs.kdePackages.kwallet
    ];

    systemd.packages = [
      pkgs.kdePackages.kwallet-pam
    ];

    security.pam.services.sddm = {
      kwallet.enable = true;

      fprintAuth = lib.mkIf cfg.passwordLogin (lib.mkForce false);
    };
  };
}
