{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.my.ai;

  strataBackend = cfg.backend;

  strataFhs = pkgs.buildFHSEnv {
    name = "strata-fhs";

    targetPkgs =
      pkgs:
      (with pkgs; [
        bash
        coreutils
        curl
        git
        gnumake
        cmake
        ninja
        gcc
        stdenv.cc.cc.lib
        pkg-config
        python3
        uv
        zlib
        openssl
        cacert
        pciutils
        which
        gnugrep
        gnused
        gawk
        findutils
      ])
      ++ lib.optionals (strataBackend == "cuda") (
        (with pkgs; [
          cudaPackages.cudatoolkit
          cudaPackages.cudnn
          cudaPackages.cuda_cudart
        ])
        ++ lib.optionals config.my.nvidia.enable [
          config.hardware.nvidia.package
        ]
      )
      ++ lib.optionals (strataBackend == "rocm") (
        with pkgs;
        [
          rocmPackages.clr
          rocmPackages.hipcc
          rocmPackages.rocminfo
          rocmPackages.rocm-smi
        ]
      )
      ++ lib.optionals (strataBackend == "vulkan") (
        with pkgs;
        [
          vulkan-loader
          vulkan-headers
          vulkan-tools
        ]
      );

    multiPkgs =
      pkgs: with pkgs; [
        zlib
        stdenv.cc.cc.lib
      ];

    profile = ''
      export FHS=1
      export STRATA_UV=1
      export PATH="$HOME/.local/bin:''${PATH:-}"
      export SSL_CERT_FILE="${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt"
      export LD_LIBRARY_PATH="/run/opengl-driver/lib:/run/opengl-driver/lib64:/usr/lib:/usr/lib64:''${LD_LIBRARY_PATH:-}"
      ${lib.optionalString (strataBackend == "cuda") ''
        export CUDA_PATH="${pkgs.cudaPackages.cudatoolkit}"
        export CUDA_HOME="${pkgs.cudaPackages.cudatoolkit}"
        export EXTRA_LDFLAGS="-L/lib -L/run/opengl-driver/lib ''${EXTRA_LDFLAGS:-}"
      ''}
      ${lib.optionalString (strataBackend == "rocm" && cfg.rocmOverrideGfx != null) ''
        export HSA_OVERRIDE_GFX_VERSION="${cfg.rocmOverrideGfx}"
      ''}
    '';

    runScript = pkgs.writeShellScript "strata-fhs-run" ''
      if [ "$#" -gt 0 ]; then
        exec "$@"
      else
        exec bash
      fi
    '';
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
    (cfg.strata.enable && strataBackend == "cuda")
    || (cfg.llamaCpp.enable && llamaBackend == "cuda");

  usesRocm =
    (cfg.strata.enable && strataBackend == "rocm")
    || (cfg.llamaCpp.enable && llamaBackend == "rocm");

  usesVulkan =
    (cfg.strata.enable && strataBackend == "vulkan")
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

    # One-time setup inside `strata-fhs`:
    #   curl -fsSL --connect-timeout 15 --max-time 120 \
    #     https://github.com/Niko1221/Strata/releases/latest/download/install.sh -o install.sh
    #   sh install.sh && rm install.sh
    #   strata launch
    # Note: default port 8080 conflicts with services.open-webui when both run.
    strata.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Strata local LLM inference engine (FHS wrapper: strata-fhs)";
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
        nvtop
      ])

      ++ lib.optionals cfg.strata.enable [
        strataFhs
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
