{ config, lib, ... }:

let
  cfg = config.my.nvidia;
  hasIntel = cfg.intelBusId != "";
  hasAmd = cfg.amdgpuBusId != "";
in
{
  options.my.nvidia = {
    enable = lib.mkEnableOption "NVIDIA hybrid graphics";

    intelBusId = lib.mkOption {
      type = lib.types.str;
      default = "";
      description = "Intel GPU PCI bus ID (mutually exclusive with amdgpuBusId)";
    };

    amdgpuBusId = lib.mkOption {
      type = lib.types.str;
      default = "";
      description = "AMD GPU PCI bus ID (mutually exclusive with intelBusId)";
    };

    nvidiaBusId = lib.mkOption {
      type = lib.types.str;
      default = "";
      description = "NVIDIA GPU PCI bus ID";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = hasIntel != hasAmd;
        message = "my.nvidia requires exactly one of my.nvidia.intelBusId or my.nvidia.amdgpuBusId to be set.";
      }
      {
        assertion = cfg.nvidiaBusId != "";
        message = "my.nvidia.nvidiaBusId must be set when my.nvidia.enable is true.";
      }
    ];

    hardware.graphics = {
      enable = true;
      enable32Bit = true;
    };

    services.xserver.videoDrivers = [
      (if hasAmd then "amdgpu" else "modesetting")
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

      prime =
        {
          nvidiaBusId = cfg.nvidiaBusId;

          offload = {
            enable = true;
            enableOffloadCmd = true;
          };
        }
        // lib.optionalAttrs hasIntel {
          intelBusId = cfg.intelBusId;
        }
        // lib.optionalAttrs hasAmd {
          amdgpuBusId = cfg.amdgpuBusId;
        };
    };
  };
}
