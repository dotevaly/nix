{ config, lib, pkgs, ... }:

let
  cfg = config.my.amd;
in
{
  options.my.amd = {
    enable = lib.mkEnableOption "AMD graphics support";
  };

  config = lib.mkIf cfg.enable {
    hardware.enableRedistributableFirmware = true;

    hardware.graphics = {
      enable = true;
      enable32Bit = true;
    };

    boot.initrd.kernelModules = [ "amdgpu" ];

    environment.systemPackages = with pkgs; [
      libva-utils
      vulkan-tools
      mesa-demos
      radeontop
      clinfo
    ];
  };
}
