{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:

let
  cfg = config.my.plymouth;
in
{
  imports = [
    inputs.mikuboot.nixosModules.default
  ];

  options.my.plymouth = {
    enable = lib.mkEnableOption "Graphical Plymouth boot splash";

    theme = lib.mkOption {
      type = lib.types.enum [
        "mikuboot"
        "bgrt"
        "breeze"
        "spinner"
        "solar"
        "fade-in"
        "spinfinity"
        "tribar"
      ];

      default = "mikuboot";
      description = "Plymouth boot animation theme";
    };

    quiet = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Suppress routine boot messages";
    };

    showDelay = lib.mkOption {
      type = lib.types.numbers.nonnegative;
      default = 0;
      description = "Delay before displaying the boot animation";
    };
  };

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {

        boot.plymouth = {
          enable = true;
          theme = cfg.theme;
          showDelay = cfg.showDelay;
        };
      }

      (lib.mkIf (cfg.theme == "mikuboot") {
        boot.plymouth.themePackages = [
          pkgs.mikuboot
        ];
      })

      (lib.mkIf cfg.quiet {
        boot.consoleLogLevel = 3;

        boot.kernelParams = [
          "quiet"
          "rd.udev.log_level=3"
          "rd.systemd.show_status=auto"
        ];
      })
    ]
  );
}
