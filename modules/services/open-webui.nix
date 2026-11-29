{ ... }:
{
  flake.modules.nixos.openWebui = { config, lib, pkgs, pkgs-unstable ? pkgs, ... }: let
    cfg = config.services.openWebui;
    llmModels = config.services.llm.models;
    enabledModelNames = lib.attrNames (lib.filterAttrs (_: m: m.enable) llmModels);
  in {
    options.services.openWebui = {
      enable = lib.mkEnableOption "Open WebUI service";
      package = lib.mkOption {
        type = lib.types.package;
        default = pkgs-unstable.open-webui;
        defaultText = lib.literalMD "`pkgs-unstable.open-webui`";
        description = "The open-webui package to use.";
      };
      model = lib.mkOption {
        type = lib.types.str;
        default = lib.head (enabledModelNames ++ [ "" ]);
        defaultText = lib.literalMD "the first enabled entry in `services.llm.models`";
        description = "Name of the `services.llm.models` entry Open WebUI talks to.";
      };
      host = lib.mkOption {
        type = lib.types.str;
        default = "127.0.0.1";
        description = "Address Open WebUI listens on.";
      };
      port = lib.mkOption {
        type = lib.types.port;
        default = 8081;
        description = "Port Open WebUI listens on.";
      };
      dataDir = lib.mkOption {
        type = lib.types.str;
        default = "/var/lib/open-webui";
        description = "Data directory for Open WebUI.";
      };
      extraEnv = lib.mkOption {
        type = lib.types.attrsOf lib.types.str;
        default = {};
        description = "Extra environment variables to pass to the service.";
      };
    };
    config = lib.mkIf cfg.enable {
      assertions = [
        { assertion = config.services.llm.enable; message = "services.openWebui requires services.llm"; }
        {
          assertion = builtins.elem cfg.model enabledModelNames;
          message = "services.openWebui.model '${cfg.model}' is not an enabled services.llm.models entry";
        }
      ];
      systemd.services.open-webui = {
        description = "Open WebUI";
        wantedBy = [ "multi-user.target" ];
        after = [ "network.target" "${cfg.model}.service" ];
        wants = [ "${cfg.model}.service" ];
        serviceConfig = {
          ExecStart = "${cfg.package}/bin/open-webui serve --host ${cfg.host} --port ${toString cfg.port}";
          Environment =
            [
              "DATA_DIR=${cfg.dataDir}"
              "DATABASE_PATH=${cfg.dataDir}/data.db"
              "HF_HOME=${cfg.dataDir}/hf"
              "SENTENCE_TRANSFORMERS_HOME=${cfg.dataDir}/sentence-transformers"
              "TIKTOKEN_CACHE_DIR=${cfg.dataDir}/tiktoken-cache"
              "NLTK_DATA=${cfg.dataDir}/nltk"
              "ENABLE_OLLAMA_API=false"
              "OPENAI_API_BASE_URL=http://${config.services.llm.host}:${toString (llmModels.${cfg.model}.port or 0)}/v1"
              "OPENAI_API_KEY=sk-dummy"
            ]
            ++ lib.mapAttrsToList (n: v: "${n}=${v}") cfg.extraEnv;
          Restart = "on-failure";
          DynamicUser = true;
          WorkingDirectory = cfg.dataDir;
          StateDirectory = "open-webui";
        };
      };
      environment.systemPackages = [ cfg.package ];
    };
  };
}
