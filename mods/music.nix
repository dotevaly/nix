{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.my.music.enable = lib.mkEnableOption "Music production and audio processing";

  config = lib.mkIf config.my.music.enable {

    environment.systemPackages = with pkgs; [
      # Recording and production
      ardour
      reaper
      audacity
      hydrogen
      tuxguitar

      # Guitar processing
      guitarix
      neural-amp-modeler-lv2
      gxplugins-lv2

      # Plugins and hosting
      carla
      lsp-plugins
      calf
      dragonfly-reverb

      # PipeWire routing and controls
      qpwgraph
      pavucontrol
      easyeffects

      # Audio utilities
      ffmpeg
      sox
      playerctl

      # Music players
      feishin
      spotify
      tauon

    ];

    environment.variables = {
      LV2_PATH = "$HOME/.lv2:/run/current-system/sw/lib/lv2";

      VST3_PATH = "$HOME/.vst3:/run/current-system/sw/lib/vst3";

      CLAP_PATH = "$HOME/.clap:/run/current-system/sw/lib/clap";
    };

    environment.pathsToLink = [
      "/lib/lv2"
      "/lib/vst3"
      "/lib/clap"
    ];
  };
}
