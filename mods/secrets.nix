{ config, lib, pkgs, ... }:

{
  options.my.secrets.enable =
    lib.mkEnableOption "SOPS encrypted secrets";

  config = lib.mkIf config.my.secrets.enable {

    environment.systemPackages = with pkgs; [
      sops
      age
    ];

    sops = {
      age = {
        keyFile = "/var/lib/sops-nix/key.txt";
        generateKey = false;
        sshKeyPaths = [];
      };

      gnupg.sshKeyPaths = [];

      secrets.ssh_config = {
        sopsFile = ../secrets/ssh.yaml;
        owner = "eva";
        group = "users";
        mode = "0600";
      };
    };

    home-manager.users.eva = { config, ... }: {
      home.file.".ssh/config".source =
        config.lib.file.mkOutOfStoreSymlink
          "/run/secrets/ssh_config";
    };

  };
}
