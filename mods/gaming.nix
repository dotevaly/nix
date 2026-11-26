{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.my.gaming;

  defaultEnabled =
    description:
    lib.mkOption {
      type = lib.types.bool;
      default = true;
      inherit description;
    };
in
{
  options.my.gaming = {
    enable = lib.mkEnableOption "Gaming applications and utilities";

    steam = {
      enable = defaultEnabled "Steam gaming platform";
      protonGE = defaultEnabled "GE-Proton compatibility tool";

      remotePlay = lib.mkEnableOption "Steam Remote Play firewall rules";
      localTransfer = lib.mkEnableOption "Steam local network game transfers";
      dedicatedServer = lib.mkEnableOption "Steam dedicated server firewall rules";
    };

    launchers.enable = defaultEnabled "Additional game launchers";
    performance.enable = defaultEnabled "Gaming performance tools";
    native.enable = defaultEnabled "Native Linux games";
    casual.enable = defaultEnabled "Casual desktop games";
    controllers.enable = defaultEnabled "Game controller utilities";
  };

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      # Graphics support
      {
        hardware.graphics = {
          enable = true;
          enable32Bit = true;
        };
      }

      # Steam and Proton
      (lib.mkIf cfg.steam.enable {
        programs.steam = {
          enable = true;

          remotePlay.openFirewall = cfg.steam.remotePlay;
          dedicatedServer.openFirewall = cfg.steam.dedicatedServer;
          localNetworkGameTransfers.openFirewall = cfg.steam.localTransfer;

          extraCompatPackages = lib.optionals cfg.steam.protonGE [
            pkgs.proton-ge-bin
          ];
        };

        environment.systemPackages = with pkgs; [
          steam-run
          protontricks
          protonup-qt
        ];
      })

      # Game launchers
      (lib.mkIf cfg.launchers.enable {
        environment.systemPackages = with pkgs; [
          prismlauncher
          heroic
          lutris
        ];
      })

      # Performance and monitoring
      (lib.mkIf cfg.performance.enable {
        programs.gamemode.enable = true;
        programs.gamescope.enable = true;

        environment.systemPackages = with pkgs; [
          mangohud
        ];
      })

      # Native Linux games
      (lib.mkIf cfg.native.enable {
        environment.systemPackages = with pkgs; [
          # Shooters
          xonotic
          openarena

          # Racing
          supertuxkart

          # Platformers
          supertux

          # Strategy and simulation
          openttd
          mindustry

          # Sandbox
          luanti
        ];
      })

      # Classic desktop games
      (lib.mkIf cfg.casual.enable {
        environment.systemPackages = with pkgs.kdePackages; [
          kmines
          kpat
          kblocks
          kbreakout
          ksudoku
          kmahjongg
          kreversi
          kgoldrunner
          ksnakeduel
          knavalbattle
          kfourinline
          klines
          kblackbox
          katomic
          kubrick
          klickety
          kiriki
          kshisen
          ksquares
        ];
      })

      # Controller support
      (lib.mkIf cfg.controllers.enable {
        hardware.steam-hardware.enable = true;

        environment.systemPackages = with pkgs; [
          sdl-jstest
        ];
      })
    ]
  );
}
