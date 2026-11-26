{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.my.secrets;
in
{
  options.my.secrets = {
    enable = lib.mkEnableOption "SOPS encrypted secrets";

    sshFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = "Encrypted SOPS YAML file containing ssh_config";
    };

    keyFile = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/sops-nix/key.txt";
      description = "Location of the machine's private age key";
    };
  };

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        environment.systemPackages = with pkgs; [
          sops
          age
        ];

        sops = {
          age = {
            keyFile = cfg.keyFile;
            generateKey = false;
            sshKeyPaths = [ ];
          };

          gnupg.sshKeyPaths = [ ];
        };
      }

      (lib.mkIf (cfg.sshFile != null) {
        sops.secrets.ssh_config = {
          sopsFile = cfg.sshFile;
          owner = config.my.user.name;
          group = "users";
          mode = "0600";
        };

        home-manager.users.${config.my.user.name} = { config, ... }: {
          home.file.".ssh/config".source = config.lib.file.mkOutOfStoreSymlink "/run/secrets/ssh_config";
        };
      })
    ]
  );
}
