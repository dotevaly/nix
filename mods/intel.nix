{ config, lib, pkgs, ... }:

let
  cfg = config.my.intel;
in
{
  options.my.intel = {
    enable = lib.mkEnableOption "Intel graphics support";

    xe = {
      enable = lib.mkEnableOption "Modern Intel Xe kernel driver";

      deviceId = lib.mkOption {
        type = lib.types.str;
        description = "Intel GPU PCI device ID";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    hardware.enableRedistributableFirmware = true;

    hardware.graphics = {
      enable = true;
      enable32Bit = true;

      extraPackages = with pkgs; [
        intel-media-driver
        vpl-gpu-rt
        intel-compute-runtime
      ];
    };

    boot.kernelParams = lib.optionals cfg.xe.enable [
      "i915.force_probe=!${cfg.xe.deviceId}"
      "xe.force_probe=${cfg.xe.deviceId}"
    ];

    boot.initrd.kernelModules =
      lib.optionals cfg.xe.enable [ "xe" ];

    environment.systemPackages = with pkgs; [
      libva-utils
      vulkan-tools
      mesa-demos
      intel-gpu-tools
      clinfo
    ];
  };
}
