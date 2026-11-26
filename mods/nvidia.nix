{ config, lib, ... }:

let
  cfg = config.my.nvidia;
in
{
  options.my.nvidia = {
    enable = lib.mkEnableOption "NVIDIA hybrid graphics";

    intelBusId = lib.mkOption {
      type = lib.types.str;
      description = "Intel GPU PCI bus ID";
    };

    nvidiaBusId = lib.mkOption {
      type = lib.types.str;
      description = "NVIDIA GPU PCI bus ID";
    };
  };

  config = lib.mkIf cfg.enable {
    hardware.graphics = {
      enable = true;
      enable32Bit = true;
    };

    services.xserver.videoDrivers = [
      "modesetting"
      "nvidia"
    ];

    hardware.nvidia = {
      open = true;
      modesetting.enable = true;
      nvidiaSettings = true;

      package =
        config.boot.kernelPackages.nvidiaPackages.latest;

      powerManagement = {
        enable = true;
        finegrained = true;
      };

      prime = {
        intelBusId = cfg.intelBusId;
        nvidiaBusId = cfg.nvidiaBusId;

        offload = {
          enable = true;
          enableOffloadCmd = true;
        };
      };
    };
  };
}
