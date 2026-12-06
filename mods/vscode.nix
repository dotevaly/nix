{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:

let
  cfg = config.my.vscode;
in
{
  options.my.vscode = {
    enable = lib.mkEnableOption "Declarative Visual Studio Code";

    mutableExtensions = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Allow manually installed VS Code extensions";
    };
  };

  config = lib.mkIf cfg.enable {
    nixpkgs.overlays = [
      inputs.nix-vscode-extensions.overlays.default
    ];

    environment.systemPackages = with pkgs; [
      nil
      nixfmt
      clang-tools
    ];

    programs.direnv = {
      enable = true;
      nix-direnv.enable = true;
    };

    home-manager.users.${config.my.user.name} = {
      programs.vscode = {
        enable = true;
        package = pkgs.vscode.fhsWithPackages (
          ps: with ps; [
            openssl
            openssl.dev
            cacert
            zlib
            stdenv.cc.cc.lib
            pkg-config
          ]
        );

        mutableExtensionsDir = cfg.mutableExtensions;

        profiles.default = {
          extensions = import ./vscode/extensions.nix {
            inherit pkgs;
          };

          mutableUserSettings = true;
        };
      };
    };
  };
}
