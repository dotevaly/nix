{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.my.wallpaperEffects;

  python = pkgs.python3.withPackages (
    ps:
    (with ps; [
      rembg
      pillow
      numpy
      opencv4
    ])
    ++ lib.optionals (cfg.inpainting == "lama") [
      ps.simple-lama-inpainting
    ]
  );

  preprocess = pkgs.writeShellApplication {
    name = "wallpaper-preprocess";

    runtimeInputs = [ python ];

    text = ''
      export WALLPAPER_SEGMENTATION_MODEL=${lib.escapeShellArg cfg.model}
      export WALLPAPER_INPAINT_METHOD=${lib.escapeShellArg cfg.inpainting}
      export WALLPAPER_INPAINT_RESOLUTION=${toString cfg.resolution}

      exec python3 ${./wallpaper-effects/preprocess.py} "$@"
    '';
  };

  composite = pkgs.writeShellScriptBin "wallpaper-composite" ''
    exec ${pkgs.python3.withPackages (ps: [ ps.pillow ])}/bin/python3 \
      ${./wallpaper-effects/composite.py} "$@"
  '';

  transition = pkgs.writeShellScriptBin "wallpaper-transition" ''
    export PATH=${
      lib.makeBinPath [
        preprocess
        composite
        pkgs.awww
        pkgs.coreutils
      ]
    }:$PATH

    export WALLPAPER_EFFECT=${lib.escapeShellArg cfg.transition.effect}
    export WALLPAPER_FALLBACK_EFFECT=${lib.escapeShellArg cfg.transition.fallback}
    export WALLPAPER_BACKGROUND_EFFECT=${lib.escapeShellArg cfg.transition.backgroundEffect}

    export WALLPAPER_TRANSITION_FPS=${toString cfg.transition.fps}

    export WALLPAPER_FOREGROUND_OUT=${toString cfg.transition.foregroundOut}
    export WALLPAPER_BACKGROUND_DURATION=${toString cfg.transition.backgroundDuration}
    export WALLPAPER_FOREGROUND_IN=${toString cfg.transition.foregroundIn}

    exec ${pkgs.bash}/bin/bash ${./wallpaper-effects/transition.sh} "$@"
  '';

in
{
  options.my.wallpaperEffects = {
    enable = lib.mkEnableOption "Subject-aware wallpaper transitions";

    model = lib.mkOption {
      type = lib.types.str;
      default = "isnet-anime";
    };

    resolution = lib.mkOption {
      type = lib.types.ints.positive;
      default = 1024;
      description = "Maximum inpainting resolution";
    };

    inpainting = lib.mkOption {
      type = lib.types.enum [
        "opencv"
        "lama"
      ];
      default = "opencv";
    };

    transition = {
      effect = lib.mkOption {
        type = lib.types.str;
        default = "layered";
      };

      fallback = lib.mkOption {
        type = lib.types.str;
        default = "fade";
      };

      backgroundEffect = lib.mkOption {
        type = lib.types.str;
        default = "fade";
      };

      fps = lib.mkOption {
        type = lib.types.ints.between 1 255;
        default = 60;
      };

      foregroundOut = lib.mkOption {
        type = lib.types.float;
        default = 0.35;
      };

      backgroundDuration = lib.mkOption {
        type = lib.types.float;
        default = 0.65;
      };

      foregroundIn = lib.mkOption {
        type = lib.types.float;
        default = 0.45;
      };
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [
      preprocess
      composite
      transition
    ];
  };
}
