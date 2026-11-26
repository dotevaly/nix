{ config, lib, ... }:

let
  cfg = config.my.user;
in
{
  options.my.user = {
    name = lib.mkOption {
      type = lib.types.strMatching "[a-z_][a-z0-9_-]*";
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

    timezone = lib.mkOption {
      type = lib.types.str;
      default = "Europe/Amsterdam";
    };

    locale = lib.mkOption {
      type = lib.types.str;
      default = "en_GB.UTF-8";
    };

    regionalLocale = lib.mkOption {
      type = lib.types.str;
      default = "nl_NL.UTF-8";
    };

    keyboard = {
      layout = lib.mkOption {
        type = lib.types.str;
        default = "us";
      };

      variant = lib.mkOption {
        type = lib.types.str;
        default = "euro";
      };
    };
  };
}
