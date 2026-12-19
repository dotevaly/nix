{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.my.ai;

  ollamaPackages = {
    cpu = pkgs.ollama-cpu;
    cuda = pkgs.ollama-cuda;
    rocm = pkgs.ollama-rocm;
    vulkan = pkgs.ollama-vulkan;
  };
in
{
  options.my.ai = {
    enable = lib.mkEnableOption "AI and compute applications";

    backend = lib.mkOption {
      type = lib.types.enum [
        "cpu"
        "cuda"
        "rocm"
        "vulkan"
      ];
      default = "cpu";
      description = "Ollama hardware acceleration backend";
    };

    openWebUI.enable = lib.mkEnableOption "Local Open WebUI interface";

    intelNpu.enable = lib.mkEnableOption "Intel NPU and OpenVINO support";

    cudaToolkit.enable = lib.mkEnableOption "CUDA development toolkit";
  };

  config = lib.mkIf cfg.enable {

    services.ollama = {
      enable = true;
      package = ollamaPackages.${cfg.backend};

      environmentVariables = {
        OLLAMA_CONTEXT_LENGTH = "65536";
        OLLAMA_FLASH_ATTENTION = "1";
        OLLAMA_KV_CACHE_TYPE = "q8_0";
        OLLAMA_NUM_PARALLEL = "1";
      };

      host = "127.0.0.1";
      port = 11434;

      openFirewall = false;
    };

    services.open-webui = lib.mkIf cfg.openWebUI.enable {
      enable = true;
      host = "127.0.0.1";
      port = 8080;
      openFirewall = false;
    };

    hardware.cpu.intel.npu.enable = lib.mkIf cfg.intelNpu.enable true;

    environment.systemPackages =
      (with pkgs; [
        ollamaPackages.${cfg.backend}
        opencode
        antigravity-cli
        nvtopPackages.full
      ])

      ++ lib.optionals cfg.cudaToolkit.enable (
        with pkgs;
        [
          cudaPackages.cudatoolkit
          cudaPackages.cudnn
        ]
      )

      ++ lib.optionals (cfg.backend == "rocm") (
        with pkgs;
        [
          rocmPackages.rocminfo
          rocmPackages.rocm-smi
        ]
      )

      ++ lib.optionals cfg.intelNpu.enable (
        with pkgs;
        [
          level-zero

          (writeShellScriptBin "python-ai" ''
            exec ${
              python3.withPackages (ps: [
                ps.numpy
                ps.openvino
                ps.openvino-genai
              ])
            }/bin/python3 "$@"
          '')
        ]
      );
  };
}
