{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:

{
  options.my.kde.enable = lib.mkEnableOption "KDE Plasma desktop";

  config = lib.mkIf config.my.kde.enable {

    my.fonts.enable = lib.mkDefault true;
    my.audio.enable = lib.mkDefault true;
    my.kitty.enable = lib.mkDefault true;

    services.xserver.enable = true;
    services.displayManager.sddm.enable = lib.mkDefault true;
    services.desktopManager.plasma6.enable = true;

    services.xserver.xkb = lib.mkDefault {
      layout = "us";
      variant = "euro";
    };

    environment.systemPackages = with pkgs; [
      plasma-overdose-kde-theme
      papirus-icon-theme
    ];

    home-manager.users.${config.my.user.name} = {
      imports = [
        inputs.plasma-manager.homeModules.plasma-manager
      ];

      programs.plasma = {
        enable = true;

        # Preserve settings we don't explicitly manage
        overrideConfig = false;

        workspace = {
          colorScheme = "BreezeDark";
          theme = "breeze-dark";
          iconTheme = "Papirus-Dark";
          widgetStyle = "Breeze";
        };

        fonts = {
          general = {
            family = "Noto Sans";
            pointSize = 10;
          };

          fixedWidth = {
            family = "Noto Sans Mono";
            pointSize = 10;
          };

          windowTitle = {
            family = "Noto Sans Mono";
            pointSize = 10;
          };
        };

        hotkeys.commands."launch-kitty" = {
          name = "Launch Kitty";
          key = "Meta+Return";
          command = "${pkgs.kitty}/bin/kitty";
        };

        shortcuts = {
          kwin = {
            "Window Close" = "Meta+Q";
            "Window Maximize" = [
              "Meta+PgUp"
              "Launch (2)"
            ];
            "Window Fullscreen" = "Meta+F";
            "Window Move Center" = "Meta+X";
          };

          "services/org.kde.konsole.desktop" = {
            "_launch" = [ ];
          };
        };

        configFile = {
          kdeglobals.General = {
            TerminalApplication = "kitty";
            TerminalService = "kitty.desktop";
          };

          kwinrc = {
            Windows = {
              FocusPolicy = "FocusFollowsMouse";
              DelayFocusInterval = 250;
            };

            "org.kde.kdecoration2" = {
              library = "org.kde.kwin.aurorae";
              theme = "Plasma-Overdose-KWinDeco";
              ButtonsOnLeft = "";
              ButtonsOnRight = "IAX";
              BorderSize = "Normal";
            };
          };
        };
      };
    };
  };
}
