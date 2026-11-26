{ config, lib, pkgs, ... }:

let
  cfg = config.my.thinkpad;
in
{
  options.my.thinkpad = {
    enable = lib.mkEnableOption "ThinkPad laptop support";

    battery = {
      enable = lib.mkEnableOption "Battery charging thresholds";

      start = lib.mkOption {
        type = lib.types.ints.between 0 100;
        default = 75;
      };

      stop = lib.mkOption {
        type = lib.types.ints.between 0 100;
        default = 95;
      };
    };
  };

  config = lib.mkIf cfg.enable {
    services.power-profiles-daemon.enable = true;
    services.thermald.enable = true;
    services.fwupd.enable = true;
    services.hardware.bolt.enable = true;

    hardware.bluetooth = {
      enable = true;
      powerOnBoot = false;
    };

    environment.systemPackages = with pkgs; [
      powertop
      lm_sensors
      pciutils
      usbutils
      nvme-cli
      smartmontools
      brightnessctl
    ];

    assertions = [
      {
        assertion = !cfg.battery.enable
          || cfg.battery.start < cfg.battery.stop;
        message = "Battery start threshold must be below stop threshold.";
      }
    ];

    systemd.tmpfiles.rules =
      lib.optionals cfg.battery.enable [
        "w /sys/class/power_supply/BAT0/charge_control_start_threshold - - - - ${toString cfg.battery.start}"
        "w /sys/class/power_supply/BAT0/charge_control_end_threshold - - - - ${toString cfg.battery.stop}"
      ];
  };
}
