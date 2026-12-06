{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:

let
  cfg = config.my.lockscreen;

  wallpaperSync = pkgs.writeShellScriptBin "veila-wallpaper-sync" ''
    exec ${pkgs.python3}/bin/python3 \
      ${./lockscreen/wallpaper.py} \
      ${toString cfg.wallpaper.blurStrength} \
      ${toString cfg.wallpaper.dimStrength} \
      ${lib.escapeShellArg cfg.wallpaper.tint} \
      ${lib.escapeShellArg cfg.wallpaper.scaling} \
      "$@"
  '';

in
{
  imports = [
    inputs.veila.nixosModules.default
  ];

  options.my.lockscreen = {

    wallpaper = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Follow the desktop wallpaper";
      };

      blurStrength = lib.mkOption {
        type = lib.types.ints.between 0 255;
        default = 12;
      };

      dimStrength = lib.mkOption {
        type = lib.types.ints.between 0 100;
        default = 30;
      };

      tint = lib.mkOption {
        type = lib.types.str;
        default = "#30104022";
      };

      scaling = lib.mkOption {
        type = lib.types.enum [
          "fill"
          "fit"
          "center"
          "tile"
          "stretch"
        ];
        default = "fill";
      };
    };

    enable = lib.mkEnableOption "Veila lockscreen";

    fingerprint = lib.mkOption {
      type = lib.types.bool;
      default = false;
    };

    idleTimeout = lib.mkOption {
      type = lib.types.ints.positive;
      default = 300;
    };

    lockBeforeSleep = lib.mkOption {
      type = lib.types.bool;
      default = true;
    };
  };

  config = lib.mkIf cfg.enable {

    fonts.packages = with pkgs; [
      orbitron
      (google-fonts.override {
        fonts = [ "Rajdhani" ];
      })
    ];

    programs.veila = {
      enable = true;
      service.enable = true;

      idle = {
        enable = true;
        lockAfter = cfg.idleTimeout;
        lockBeforeSleep = cfg.lockBeforeSleep;
      };
    };

    services.fprintd.enable = lib.mkIf cfg.fingerprint true;

    security.pam.services.veila.fprintAuth = false;

    environment.systemPackages = [
      pkgs.swayidle
      pkgs.wlopm
      pkgs.brightnessctl

      (pkgs.writeShellScriptBin "desktop-idle" ''
        exec ${pkgs.swayidle}/bin/swayidle -w \\
          timeout 240 '${pkgs.brightnessctl}/bin/brightnessctl -s; ${pkgs.brightnessctl}/bin/brightnessctl set 20%' \\
            resume '${pkgs.brightnessctl}/bin/brightnessctl -r' \\
          timeout 600 'desktop-lock --wait-ready && ${pkgs.wlopm}/bin/wlopm --off "*"' \\
            resume '${pkgs.wlopm}/bin/wlopm --on "*"'
      '')

      (pkgs.writeShellScriptBin "desktop-lock" ''
        exec veila lock "$@"
      '')
    ]
    ++ lib.optional cfg.wallpaper.enable wallpaperSync;

    home-manager.users.${config.my.user.name} = { lib, ... }: {

      home.activation.veilaWallpaper = lib.mkIf cfg.wallpaper.enable (
        lib.hm.dag.entryAfter [ "writeBoundary" ] ''
          run ${wallpaperSync}/bin/veila-wallpaper-sync
        ''
      );

      xdg.configFile."veila/config.toml".source = (pkgs.formats.toml { }).generate "veila.toml" {
        theme = "neon";
        include = lib.optionals cfg.wallpaper.enable [
          "~/.cache/mango-theme/veila-wallpaper.toml"
        ];

        idle = {
          enabled = true;
          lock_after_seconds = cfg.idleTimeout;
          lock_before_sleep = cfg.lockBeforeSleep;
        };

        fingerprint = {
          enabled = cfg.fingerprint;
        };
      };
    };
  };
}
