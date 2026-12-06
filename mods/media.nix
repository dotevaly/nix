{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.my.media;
in
{
  options.my.media = {
    enable = lib.mkEnableOption "Media viewing and processing applications";

    video.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
    };

    images.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
    };

    editing.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
    };

    photography.enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
    };

    utilities.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages =
      with pkgs;
      lib.optionals cfg.video.enable [
        mpv
        vlc
        haruna
      ]

      ++ lib.optionals cfg.images.enable [
        kdePackages.gwenview
        imv
        qview
      ]

      ++ lib.optionals cfg.editing.enable [
        krita
        gimp
      ]

      ++ lib.optionals cfg.photography.enable [
        digikam
      ]

      ++ lib.optionals cfg.utilities.enable [
        ffmpeg
        imagemagick
        mediainfo
        exiftool
        yt-dlp
      ];

    home-manager.users.${config.my.user.name} = {
      programs.mpv = lib.mkIf cfg.video.enable {
        enable = true;

        config = {
          hwdec = "auto-safe";
          vo = "gpu-next";
          gpu-context = "wayland";
          keep-open = "yes";
          save-position-on-quit = "yes";
          volume = 70;
          osd-font = "Noto Sans Mono";
          sub-font = "Noto Sans";
          screenshot-format = "png";
        };
      };
    };
  };
}
