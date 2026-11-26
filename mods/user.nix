{ config, lib, ... }:

let
  cfg = config.my.user;
in
{
  options.my.user = {
    name = lib.mkOption {
      type = lib.types.str;
      description = "Primary username for this machine";
    };

    home = lib.mkOption {
      type = lib.types.str;
      default = "/home/${cfg.name}";
      description = "Primary user's home directory";
    };

    fullName = lib.mkOption {
      type = lib.types.str;
      default = "";
      description = "Primary user's display name";
    };
  };
}
