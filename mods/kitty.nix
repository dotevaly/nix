{ config, lib, ... }:

{
  options.my.kitty.enable = lib.mkEnableOption "Kitty terminal emulator";

  config = lib.mkIf config.my.kitty.enable {

    home-manager.users.${config.my.user.name} = {
      home.sessionVariables.TERMINAL = "kitty";

      programs.kitty = {
        enable = true;

        font = {
          name = "Noto Sans Mono";
          size = 11;
        };

        settings = {
	  cursor_trail = "50";
	  progress_bar = "top";
	  visual_bell_duration = "0.2";
	  tab_bar_edge = "top";
	  background_blur = "32";
          background = "#000000";
          foreground = "#dddddd";

          background_opacity = "0.9";

          cursor = "#ffffff";
          cursor_shape = "block";
          cursor_blink_interval = 0;

          window_padding_width = 6;

          enable_audio_bell = false;
          confirm_os_window_close = 0;

          scrollback_lines = 10000;

          tab_bar_style = "separator";
          active_tab_background = "#222222";
          active_tab_foreground = "#ffffff";
          inactive_tab_background = "#000000";
          inactive_tab_foreground = "#888888";

          color0 = "#000000";
          color1 = "#ff5555";
          color2 = "#50fa7b";
          color3 = "#f1fa8c";
          color4 = "#6272ff";
          color5 = "#ff79c6";
          color6 = "#8be9fd";
          color7 = "#dddddd";

          color8 = "#555555";
          color9 = "#ff7777";
          color10 = "#69ff94";
          color11 = "#ffffa5";
          color12 = "#8490ff";
          color13 = "#ffa0d7";
          color14 = "#a4ffff";
          color15 = "#ffffff";
        };
      };
    };
  };
}
