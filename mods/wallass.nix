{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:

let
  cfg = config.my.wallass;
in
{
  options.my.wallass = {
    enable = lib.mkEnableOption "WallAss wallpaper assigner";

    package = lib.mkOption {
      type = lib.types.package;
      default = inputs.wallass.packages.${pkgs.stdenv.hostPlatform.system}.default;
      description = "WallAss package to install.";
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [
      cfg.package
    ];
  };
}
