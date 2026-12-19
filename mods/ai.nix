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

  llamaCppPackages = {
    cpu = pkgs.llama-cpp;
    cuda = pkgs.llama-cpp-cuda;
    rocm = pkgs.llama-cpp-rocm;
    vulkan = pkgs.llama-cpp-vulkan;
  };

  llamaBackend =
    if cfg.llamaCpp.backend != null then cfg.llamaCpp.backend else cfg.backend;

  llamaPackage = llamaCppPackages.${llamaBackend};

  usesCuda =
    (cfg.ollama.enable && cfg.backend == "cuda")
    || (cfg.llamaCpp.enable && llamaBackend == "cuda");

  usesRocm =
    (cfg.ollama.enable && cfg.backend == "rocm")
    || (cfg.llamaCpp.enable && llamaBackend == "rocm");

  usesVulkan =
    (cfg.ollama.enable && cfg.backend == "vulkan")
    || (cfg.llamaCpp.enable && llamaBackend == "vulkan");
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
      description = "Default hardware acceleration backend for local LLM runtimes";
    };

    rocmOverrideGfx = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "11.0.0";
      description = "Optional HSA_OVERRIDE_GFX_VERSION value for ROCm on unsupported AMD GPUs";
    };

    ollama.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Ollama local LLM runtime and service";
    };

    llamaCpp = {
      enable = lib.mkEnableOption "llama.cpp local LLM runtime";

      backend = lib.mkOption {
        type = lib.types.nullOr (
          lib.types.enum [
            "cpu"
            "cuda"
            "rocm"
            "vulkan"
          ]
        );
        default = null;
        description = "Hardware acceleration backend for llama.cpp (defaults to my.ai.backend)";
      };

      server = {
        enable = lib.mkEnableOption "llama.cpp background HTTP server (llama-server)";

        host = lib.mkOption {
          type = lib.types.str;
          default = "127.0.0.1";
          description = "Listen address for llama-server";
        };

        port = lib.mkOption {
          type = lib.types.port;
          default = 8081;
          description = "Listen port for llama-server (8081 avoids Open WebUI on 8080)";
        };

        modelsDir = lib.mkOption {
          type = lib.types.str;
          default = "/var/lib/llama-cpp/models";
          description = "Directory scanned by llama-server for GGUF models";
        };

        contextSize = lib.mkOption {
          type = lib.types.ints.positive;
          default = 65536;
          description = "Default context window size (--ctx-size) for llama-server";
        };

        extraSettings = lib.mkOption {
          type = lib.types.attrs;
          default = { };
          description = "Additional CLI settings merged into services.llama-cpp.settings";
        };
      };
    };

    openWebUI.enable = lib.mkEnableOption "Local Open WebUI interface";

    intelNpu.enable = lib.mkEnableOption "Intel NPU and OpenVINO support";

    cudaToolkit.enable = lib.mkEnableOption "CUDA development toolkit";
  };

  config = lib.mkIf cfg.enable {
    hardware.graphics.enable = lib.mkIf (usesCuda || usesRocm || usesVulkan) (
      lib.mkDefault true
    );

    users.users.${config.my.user.name}.extraGroups =
      lib.optionals (usesRocm || usesVulkan) [
        "render"
        "video"
      ];

    services.ollama = lib.mkIf cfg.ollama.enable {
      enable = true;
      package = ollamaPackages.${cfg.backend};
      rocmOverrideGfx = cfg.rocmOverrideGfx;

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

    services.llama-cpp = lib.mkIf (cfg.llamaCpp.enable && cfg.llamaCpp.server.enable) {
      enable = true;
      package = llamaPackage;
      openFirewall = false;

      settings = {
        host = cfg.llamaCpp.server.host;
        port = cfg.llamaCpp.server.port;
        models-dir = cfg.llamaCpp.server.modelsDir;
        ctx-size = cfg.llamaCpp.server.contextSize;
        flash-attn = "auto";
        jinja = true;
      }
      // cfg.llamaCpp.server.extraSettings;
    };

    systemd.services.llama-cpp =
      lib.mkIf (cfg.llamaCpp.enable && cfg.llamaCpp.server.enable) {
        environment = lib.optionalAttrs (llamaBackend == "rocm" && cfg.rocmOverrideGfx != null) {
          HSA_OVERRIDE_GFX_VERSION = cfg.rocmOverrideGfx;
        };

        serviceConfig = {
          StateDirectory = lib.mkForce [
            "llama-cpp"
            "llama-cpp/models"
          ];
          SupplementaryGroups = [
            "render"
            "video"
          ];
        }
        // lib.optionalAttrs (cfg.llamaCpp.server.modelsDir != "/var/lib/llama-cpp/models") {
          ReadOnlyPaths = [ cfg.llamaCpp.server.modelsDir ];
        }
        // lib.optionalAttrs (lib.hasPrefix "/home/" cfg.llamaCpp.server.modelsDir) {
          ProtectHome = lib.mkForce "read-only";
        };
      };

    services.open-webui = lib.mkIf cfg.openWebUI.enable {
      enable = true;
      host = "127.0.0.1";
      port = 8080;
      openFirewall = false;

      environment = lib.mkIf (cfg.llamaCpp.enable && cfg.llamaCpp.server.enable) {
        SCARF_NO_ANALYTICS = "True";
        DO_NOT_TRACK = "True";
        ANONYMIZED_TELEMETRY = "False";
        OPENAI_API_BASE_URL = "http://${cfg.llamaCpp.server.host}:${toString cfg.llamaCpp.server.port}/v1";
        OPENAI_API_KEY = "llama-cpp";
      };
    };

    hardware.cpu.intel.npu.enable = lib.mkIf cfg.intelNpu.enable true;

    environment.systemPackages =
      (with pkgs; [
        opencode
        antigravity-cli
        nvtopPackages.full
      ])

      ++ lib.optionals cfg.ollama.enable [
        ollamaPackages.${cfg.backend}
      ]

      ++ lib.optionals cfg.llamaCpp.enable [
        llamaPackage
      ]

      ++ lib.optionals cfg.cudaToolkit.enable (
        with pkgs;
        [
          cudaPackages.cudatoolkit
          cudaPackages.cudnn
        ]
      )

      ++ lib.optionals usesRocm (
        with pkgs;
        [
          rocmPackages.rocminfo
          rocmPackages.rocm-smi
        ]
      )

      ++ lib.optionals usesVulkan (
        with pkgs;
        [
          vulkan-tools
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
