{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:

{
  imports = [
    inputs.mangowm.nixosModules.mango
  ];

  options.my.mango.enable = lib.mkEnableOption "Mango Wayland desktop";

  config = lib.mkIf config.my.mango.enable {

    my.fonts.enable = lib.mkDefault true;
    my.audio.enable = lib.mkDefault true;
    my.kitty.enable = lib.mkDefault true;
    my.pywal.enable = lib.mkDefault true;

    services.displayManager.sddm.enable = lib.mkDefault true;

    programs.mango = {
      enable = true;
      addLoginEntry = true;
    };

    security.polkit.enable = true;

    xdg.portal.wlr.settings.screencast = {
      chooser_type = "dmenu";
      chooser_cmd = "${pkgs.rofi}/bin/rofi -dmenu -i -p 'Share screen'";
      max_fps = 60;
    };


    environment.systemPackages = with pkgs; [
      (writeShellScriptBin "mango-monitorctl" ''
        exec ${python3}/bin/python3 ${./mango/rofi/bin/monitorctl.py} "$@"
      '')

      (writeShellScriptBin "mango-audiocontrol" ''
        exec ${python3}/bin/python3 ${./mango/rofi/bin/audiocontrol.py} "$@"
      '')

      # Desktop
      waybar
      (rofi.override {
        plugins = [
          rofi-calc
          rofi-emoji
        ];
      })
      pulseaudio
      python3
      mako
      libnotify
      networkmanagerapplet
      blueman
      pavucontrol
      kdePackages.polkit-kde-agent-1

      # Wallpaper
      awww

      # Lock screen and idle

      # Screenshots and clipboard
      grim
      slurp
      wl-clipboard
      cliphist

      # Hardware controls
      brightnessctl
      playerctl
      pamixer
      wireplumber

      # Wayland utilities
      wlr-randr
      wev
      wayland-utils

      # Utilities
      jq
      procps
      psmisc
      util-linux
    ];

    home-manager.users.${config.my.user.name} = {
      xdg.configFile = {
        "rofi/bin/monitorctl.py" = {
          source = ./mango/rofi/bin/monitorctl.py;
          executable = true;
        };

        "rofi/bin/audiocontrol.py" = {
          source = ./mango/rofi/bin/audiocontrol.py;
          executable = true;
        };

        "mango/scripts/start-desktop.sh" = {
          source = ./mango/scripts/start-desktop.sh;
          executable = true;
        };

        "mango/scripts/wallpaper-theme.sh" = {
          source = ./mango/scripts/wallpaper-theme.sh;
          executable = true;
        };

        "mango/config.conf".text =
          (
            "source_optional=${config.my.user.home}/.config/mango/monitors.conf\n"
            + builtins.readFile ./mango/config.conf
          )
          + ''
            exec_once=${pkgs.kdePackages.polkit-kde-agent-1}/libexec/polkit-kde-authentication-agent-1
          '';

        "mango/scripts/wallpaper.sh" = {
          source = ./mango/scripts/wallpaper.sh;
          executable = true;
        };

        "waybar/config.jsonc".source = ./mango/waybar/config.jsonc;

        "waybar/style.css".source = ./mango/waybar/style.css;

        "waybar/power_menu.xml".source = ./mango/waybar/power_menu.xml;

        "rofi/config.rasi".source = ./mango/rofi/config.rasi;

        "rofi/theme.rasi".source = ./mango/rofi/theme.rasi;

        "mako/config".source = ./mango/mako/config;
      };
    };
  };
}
