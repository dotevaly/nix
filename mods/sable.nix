{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:

let
  cfg = config.my.sable;
in
{
  options.my.sable.enable = lib.mkEnableOption "Sable Matrix desktop client";

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [
      inputs.sable.packages.${pkgs.stdenv.hostPlatform.system}.sable-desktop
    ];
  };
}
