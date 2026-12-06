{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:

let
  cfg = config.my.flatpak;
in
{
  imports = [
    inputs.nix-flatpak.nixosModules.nix-flatpak
  ];

  options.my.flatpak = {
    enable = lib.mkEnableOption "Declaratively managed Flatpak applications";

    packages = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Flathub application IDs to install";
    };

    autoUpdate = lib.mkOption {
      type = lib.types.bool;
      default = true;
    };

    updateInterval = lib.mkOption {
      type = lib.types.str;
      default = "daily";
    };

    updateOnActivation = lib.mkOption {
      type = lib.types.bool;
      default = false;
    };

    strict = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Remove unmanaged system Flatpak applications";
    };
  };

  config = lib.mkIf cfg.enable {
    services.flatpak = {
      enable = true;

      remotes = [
        {
          name = "flathub";
          location = "https://dl.flathub.org/repo/flathub.flatpakrepo";
        }
      ];

      packages = cfg.packages;

      uninstallUnmanaged = cfg.strict;

      update = {
        onActivation = cfg.updateOnActivation;

        auto = {
          enable = cfg.autoUpdate;
          onCalendar = cfg.updateInterval;
        };
      };
    };

    xdg.portal.enable = true;

    environment.systemPackages = with pkgs; [
      flatpak
    ];
  };
}
