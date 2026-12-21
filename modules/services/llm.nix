{...}: {
  flake.modules.nixos.llm = {
    config,
    lib,
    pkgs,
    pkgs-unstable ? pkgs,
    ...
  }: let
    cfg = config.services.llm;

    cudaArchMap = {
      "rtx-3090" = "86";
      "rtx-3080" = "86";
      "rtx-3070" = "86";
      "rtx-3060" = "86";
      "rtx-4090" = "89";
      "rtx-4080" = "89";
      "rtx-4070" = "89";
      "rtx-4060" = "89";
      "rtx-2080" = "75";
      "rtx-2070" = "75";
      "rtx-2060" = "75";
      "a100" = "80";
      "a6000" = "86";
      "h100" = "90";
    };

    cudaArch =
      cudaArchMap.${
        cfg.gpuModel
      } or (
        throw "Unknown gpuModel '${cfg.gpuModel}'. Supported: ${lib.concatStringsSep ", " (lib.attrNames cudaArchMap)}"
      );

    backendCmakeFlags =
      if cfg.acceleration == "cuda"
      then [
        "-DGGML_CUDA=ON"
        "-DGGML_CUDA_ARCHITECTURES=${cudaArch}"
        "-DGGML_VULKAN=OFF"
        "-DGGML_ROCM=OFF"
        "-DGGML_METAL=OFF"
      ]
      else if cfg.acceleration == "rocm"
      then [
        "-DGGML_CUDA=OFF"
        "-DGGML_ROCM=ON"
        "-DGGML_VULKAN=OFF"
        "-DGGML_METAL=OFF"
      ]
      else if cfg.acceleration == "vulkan"
      then [
        "-DGGML_CUDA=OFF"
        "-DGGML_ROCM=OFF"
        "-DGGML_VULKAN=ON"
        "-DGGML_METAL=OFF"
      ]
      else [
        "-DGGML_CUDA=OFF"
        "-DGGML_ROCM=OFF"
        "-DGGML_VULKAN=OFF"
        "-DGGML_METAL=OFF"
      ];

    llmSrc = pkgs.fetchFromGitHub {
      owner = "ggml-org";
      repo = "llama.cpp";
      rev = "v${cfg.version}";
      hash = cfg.srcHash;
    };

    pkg =
      (pkgs-unstable.llama-cpp.override {
        cudaSupport = cfg.acceleration == "cuda";
        rocmSupport = cfg.acceleration == "rocm";
        vulkanSupport = cfg.acceleration == "vulkan";
      }).overrideAttrs (oldAttrs: {
        version = cfg.version;
        src = llmSrc;
        npmDepsHash = cfg.npmDepsHash;
        cmakeFlags = (oldAttrs.cmakeFlags or []) ++ ["-DGGML_NATIVE=OFF"] ++ backendCmakeFlags;
        doCheck = false;
      });
  in {
    options.services.llm = {
      enable = lib.mkEnableOption "Local LLM service(s) via llama.cpp";
      version = lib.mkOption {
        type = lib.types.str;
        default = "1.1.1";
        description = "Llama-cpp release version.";
      };
      srcHash = lib.mkOption {
        type = lib.types.str;
        description = "SHA256 hash for the llama.cpp source at the given version.";
        default = "sha256-TbaztJwADE4M3BsdAQ/tz44UuzHWDRU6uWZWInzjgLw=";
      };
      npmDepsHash = lib.mkOption {
        type = lib.types.str;
        description = "SHA256 hash for the llama.cpp WebUI npm dependencies.";
        default = "sha256-ogXf1Ay3TnCLbkMcXVHdZhxL3PzJdlMT+RyXpcy/Qrw=";
      };
      modelsDir = lib.mkOption {
        type = lib.types.str;
        description = "Base path to models folder.";
        example = "/mnt/llm/models";
      };
      user = lib.mkOption {
        type = lib.types.str;
        default = "henrik";
        description = "User to run the llama-cpp service(s) as.";
      };
      acceleration = lib.mkOption {
        type = lib.types.nullOr (lib.types.enum ["rocm" "cuda" "vulkan" "metal"]);
        default = "cuda";
        description = "Hardware acceleration backend.";
      };
      gpuModel = lib.mkOption {
        type = lib.types.str;
        default = "rtx-3090";
        description = "GPU model slug for CUDA compute capability.";
        example = "rtx-4090";
      };
      host = lib.mkOption {
        type = lib.types.str;
        default = "127.0.0.1";
        description = "Address llama.cpp server(s) listen on.";
      };
      models = lib.mkOption {
        type = lib.types.attrsOf (lib.types.submodule {
          options = {
            enable = lib.mkEnableOption "this model" // {default = true;};
            path = lib.mkOption {
              type = lib.types.str;
              description = "Model filename, relative to modelsDir.";
            };
            port = lib.mkOption {
              type = lib.types.port;
              default = 8080;
              description = "Port this model's server listens on.";
            };
            contextSize = lib.mkOption {
              type = lib.types.int;
              default = 4096;
              description = "Context window size in tokens.";
            };
            batchSize = lib.mkOption {
              type = lib.types.int;
              default = 2048;
              description = "Logical batch size.";
            };
            ubatchSize = lib.mkOption {
              type = lib.types.int;
              default = 512;
              description = "Physical (micro) batch size.";
            };
            gpuLayers = lib.mkOption {
              type = lib.types.int;
              default = 99;
              description = "Number of layers to offload to GPU.";
            };
            flashAttn = lib.mkOption {
              type = lib.types.bool;
              default = false;
              description = "Enable flash attention.";
            };
            thinking = lib.mkOption {
              type = lib.types.bool;
              default = true;
              description = "Enable thinking/reasoning mode (--reasoning-budget -1). Set to false to disable (--reasoning-budget 0).";
            };
            kvCacheType = lib.mkOption {
              type = lib.types.nullOr (lib.types.enum ["f32" "f16" "bf16" "q8_0" "q5_1" "q5_0" "q4_1" "q4_0" "iq4_nl"]);
              default = null;
              description = "KV cache quantization for both K and V. null keeps llama.cpp's default.";
            };
            draft = {
              enable = lib.mkEnableOption "speculative decoding with a separate draft model";
              path = lib.mkOption {
                type = lib.types.str;
                description = "Draft model filename, relative to modelsDir.";
              };
              type = lib.mkOption {
                type = lib.types.str;
                default = "draft-simple";
                example = "draft-dflash2";
                description = "Value passed to --spec-type.";
              };
              draftTokens = lib.mkOption {
                type = lib.types.int;
                default = 6;
                description = "Maximum speculative draft tokens per step.";
              };
              gpuLayers = lib.mkOption {
                type = lib.types.int;
                default = 99;
                description = "Number of draft model layers to offload to GPU.";
              };
            };
            mtp = {
              enable = lib.mkEnableOption "MTP speculative decoding";
              draftTokens = lib.mkOption {
                type = lib.types.int;
                default = 4;
                description = "Speculative draft tokens per step.";
              };
            };
            extraArgs = lib.mkOption {
              type = lib.types.listOf lib.types.str;
              default = [];
              description = "Extra arguments for llama-server.";
            };
          };
        });
        default = {};
        description = "Named models, each served on its own port.";
      };
      common.extraArgs = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [];
        description = "Extra arguments prepended to every model's command line.";
      };
    };

    config = lib.mkIf cfg.enable (let
      effectiveModels = lib.filterAttrs (_: v: v.enable) cfg.models;
    in {
      assertions = [
        {
          assertion = effectiveModels != {};
          message = "services.llm.enable is true but no models are defined in services.llm.models.";
        }
        {
          assertion = lib.all (m: !(m.draft.enable && m.mtp.enable)) (lib.attrValues effectiveModels);
          message = "services.llm: draft.enable and mtp.enable are mutually exclusive on a model.";
        }
        (let
          ports = lib.mapAttrsToList (_: m: m.port) effectiveModels;
        in {
          assertion = lib.length ports == lib.length (lib.unique ports);
          message = "services.llm: enabled models share a port: ${lib.concatStringsSep ", " (lib.mapAttrsToList (n: m: "${n}=${toString m.port}") effectiveModels)}";
        })
      ];

      systemd.services = lib.genAttrs (lib.attrNames effectiveModels) (name: let
        m = effectiveModels.${name};
        cmd = lib.concatStringsSep " " ([
            "${pkg}/bin/llama-server"
            "--host ${cfg.host}"
            "--port ${toString m.port}"
            "--ctx-size ${toString m.contextSize}"
            "--batch-size ${toString m.batchSize}"
            "--ubatch-size ${toString m.ubatchSize}"
            "--n-gpu-layers ${toString m.gpuLayers}"
            "--flash-attn ${
              if m.flashAttn
              then "1"
              else "0"
            }"
            "--model ${cfg.modelsDir}/${m.path}"
          ]
          ++ [
            "--reasoning-budget ${
              if m.thinking
              then "-1"
              else "0"
            }"
          ]
          ++ lib.optionals (m.kvCacheType != null) [
            "--cache-type-k ${m.kvCacheType}"
            "--cache-type-v ${m.kvCacheType}"
          ]
          ++ lib.optionals m.draft.enable [
            "--model-draft ${cfg.modelsDir}/${m.draft.path}"
            "--n-gpu-layers-draft ${toString m.draft.gpuLayers}"
            "--spec-type ${m.draft.type}"
            "--spec-draft-n-max ${toString m.draft.draftTokens}"
          ]
          ++ lib.optionals m.mtp.enable [
            "--spec-type draft-mtp"
            "--spec-draft-n-max ${toString m.mtp.draftTokens}"
          ]
          ++ cfg.common.extraArgs
          ++ m.extraArgs);
      in {
        description = "llama.cpp server for '${name}'";
        wantedBy = ["multi-user.target"];
        after = ["network.target"];
        unitConfig.RequiresMountsFor = cfg.modelsDir;
        serviceConfig = {
          ExecStart = cmd;
          Restart = "on-failure";
          User = cfg.user;
        };
      });
      environment.systemPackages = [pkg];
    });
  };
}
