{
  config,
  lib,
  pkgs,
  nixpkgs-master,
  ...
}:
let
  cfg = config.drlg.llama-cpp;

  inherit (lib) types;

  # Command line mirroring /mnt/mayall/models/qwen4/start.sh on the data
  # disk. Note: --load-mode/--lazy-mode are newer than the pinned nixpkgs
  # llama-cpp (9190 lacks them), so the default package comes from
  # nixpkgs-master (1.2.0), which has them.
  serverArgs = [
    "-m"
    (toString cfg.model)
    "--host"
    cfg.host
    "--port"
    (toString cfg.port)
    "-c"
    (toString cfg.contextSize)
    "-ngl"
    (toString cfg.gpuLayers)
    "--n-cpu-moe"
    (toString cfg.nCpuMoe)
    "--flash-attn"
    cfg.flashAttention
    "--cache-type-k"
    cfg.cacheTypeK
    "--cache-type-v"
    cfg.cacheTypeV
    "-ub"
    (toString cfg.ubatchSize)
    "--temp"
    (toString cfg.temp)
    "--top-p"
    (toString cfg.topP)
    "--top-k"
    (toString cfg.topK)
    "--min-p"
    (toString cfg.minP)
    "--load-mode"
    cfg.loadMode
    "--lazy-mode"
    cfg.lazyMode
    "--override-tensor"
    cfg.overrideTensor
  ]
  ++ lib.optionals (cfg.parallel != null) [
    "-np"
    (toString cfg.parallel)
  ]
  ++ lib.optionals (cfg.mmprojModel != null) [
    "--mmproj"
    (toString cfg.mmprojModel)
    "--no-mmproj-offload"
  ]
  ++ lib.optionals (cfg.specType != null) [
    "--spec-type"
    cfg.specType
    "--spec-draft-n-max"
    (toString cfg.specDraftNMax)
    "--spec-draft-p-min"
    (toString cfg.specDraftPMin)
  ]
  ++ lib.optionals (cfg.reasoningBudget != null) [
    "--reasoning-budget"
    (toString cfg.reasoningBudget)
    "--reasoning-budget-message"
    cfg.reasoningBudgetMessage
  ]
  ++ lib.optionals cfg.noUi [ "--no-ui" ]
  ++ lib.optionals (cfg.chatTemplateFile != null) [
    "--chat-template-file"
    (toString cfg.chatTemplateFile)
  ]
  ++ cfg.extraFlags;
in
{
  options.drlg.llama-cpp = {
    enable = lib.mkEnableOption "the llama.cpp OpenAI-compatible server";

    package = lib.mkOption {
      type = types.package;
      default = nixpkgs-master.llama-cpp.override { cudaSupport = true; };
      defaultText = lib.literalExpression "nixpkgs-master.llama-cpp.override { cudaSupport = true; }";
      description = ''
        The llama.cpp package. The default comes from nixpkgs-master
        because the tuning flags below (--load-mode, --lazy-mode) are
        newer than the ones in the pinned nixpkgs release.
      '';
    };

    model = lib.mkOption {
      type = types.path;
      description = "Path to the GGUF model file.";
    };

    mmprojModel = lib.mkOption {
      type = types.nullOr types.path;
      default = null;
      description = ''
        Path to the multimodal projector (vision) GGUF, if any. When
        set, `--no-mmproj-offload` is passed as well.
      '';
    };

    host = lib.mkOption {
      type = types.str;
      default = "127.0.0.1";
      description = ''
        Address to bind. The default keeps the server on loopback; the
        sandbox VM reaches it through 127.0.0.1:8080. Set this to a
        tailnet address to expose it to the tailnet (the firewall stays
        closed on the LAN — tailscale0 is a trusted interface).
      '';
    };

    port = lib.mkOption {
      type = types.port;
      default = 8080;
      description = "Port to listen on.";
    };

    contextSize = lib.mkOption {
      type = types.ints.unsigned;
      default = 252144;
      description = "`--ctx-size` (-c): context window size in tokens.";
    };

    parallel = lib.mkOption {
      type = types.nullOr types.ints.unsigned;
      default = null;
      description = ''
        `-np` (--parallel): number of server slots. When null, llama-server
        auto-chooses the slot count (currently 4 with a unified KV pool);
        start.sh pins this to 1.
      '';
    };

    gpuLayers = lib.mkOption {
      type = types.ints.unsigned;
      default = 99;
      description = "`--n-gpu-layers` (-ngl): layers to offload to the GPU.";
    };

    nCpuMoe = lib.mkOption {
      type = types.ints.unsigned;
      default = 40;
      description = "`--n-cpu-moe`: number of MoE expert layers kept on the CPU.";
    };

    flashAttention = lib.mkOption {
      type = types.enum [
        "on"
        "off"
        "auto"
      ];
      default = "on";
      description = "`--flash-attn` (-fa): Flash Attention mode.";
    };

    cacheTypeK = lib.mkOption {
      type = types.str;
      default = "q8_0";
      description = "`--cache-type-k` (-ctk): KV cache quantization for keys.";
    };

    cacheTypeV = lib.mkOption {
      type = types.str;
      default = "q8_0";
      description = "`--cache-type-v` (-ctv): KV cache quantization for values.";
    };

    ubatchSize = lib.mkOption {
      type = types.ints.unsigned;
      default = 2048;
      description = "`--ubatch-size` (-ub): micro-batch size.";
    };

    temp = lib.mkOption {
      type = types.float;
      default = 1.0;
      description = "Sampling temperature (`--temp`).";
    };

    topP = lib.mkOption {
      type = types.float;
      default = 0.95;
      description = "Sampling top-p (`--top-p`).";
    };

    topK = lib.mkOption {
      type = types.ints.unsigned;
      default = 20;
      description = "Sampling top-k (`--top-k`).";
    };

    minP = lib.mkOption {
      type = types.float;
      default = 0.0;
      description = "Sampling min-p (`--min-p`).";
    };

    specType = lib.mkOption {
      type = types.nullOr types.str;
      default = "draft-mtp";
      description = ''
        `--spec-type`: speculative decoding scheme (e.g. "draft-mtp" for
        the model's multi-token-prediction heads). Null disables it.
      '';
    };

    specDraftNMax = lib.mkOption {
      type = types.ints.unsigned;
      default = 4;
      description = "`--spec-draft-n-max`: max draft tokens per step.";
    };

    specDraftPMin = lib.mkOption {
      type = types.float;
      default = 0.5;
      description = "`--spec-draft-p-min`: minimum draft acceptance probability.";
    };

    loadMode = lib.mkOption {
      type = types.str;
      default = "mmap";
      description = "`--load-mode`: how the model is loaded (mmap keeps embeddings on disk).";
    };

    lazyMode = lib.mkOption {
      type = types.str;
      default = "on";
      description = "`--lazy-mode`: lazy tensor loading.";
    };

    overrideTensor = lib.mkOption {
      type = types.str;
      default = "per_layer_token_embd=CPU";
      description = "`--override-tensor` (-ot): tensor placement override.";
    };

    reasoningBudget = lib.mkOption {
      type = types.nullOr types.ints.unsigned;
      default = 4096;
      description = ''
        `--reasoning-budget`: token budget for reasoning. Null disables
        it. When set, `--reasoning-budget-message` is passed as well.
      '';
    };

    reasoningBudgetMessage = lib.mkOption {
      type = types.str;
      default = "I have spent enough time on this. Give the answer now.";
      description = "Message shown when the reasoning budget is exhausted.";
    };

    noUi = lib.mkOption {
      type = types.bool;
      default = true;
      description = "`--no-ui`: skip the built-in web UI.";
    };

    chatTemplateFile = lib.mkOption {
      type = types.nullOr types.path;
      default = null;
      description = ''
        `--chat-template-file`: path to a custom Jinja chat template file.
        When null, the template embedded in the model's metadata is used.
      '';
    };

    extraFlags = lib.mkOption {
      type = types.listOf types.str;
      default = [ ];
      example = [ "--jinja" ];
      description = "Extra flags appended to the llama-server command line.";
    };

    autoStart = lib.mkOption {
      type = types.bool;
      default = true;
      description = ''
        Whether to start the server automatically at boot (via
        `multi-user.target`). When false the unit is still defined and can
        be started manually with `systemctl start drlg-llama-cpp`.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    systemd.services.drlg-llama-cpp = {
      description = "llama.cpp OpenAI-compatible server";
      after = [ "network-online.target" ];
      wants = lib.optionals cfg.autoStart [ "network-online.target" ];
      wantedBy = lib.optionals cfg.autoStart [ "multi-user.target" ];
      # Retry at most 10 times (10 * 15s ≈ 2.5 min, window 10 min) before
      # marking the unit failed.
      startLimitBurst = 10;
      startLimitIntervalSec = 600;
      serviceConfig = {
        ExecStart = lib.escapeShellArgs ([ "${cfg.package}/bin/llama-server" ] ++ map toString serverArgs);
        Restart = "always";
        RestartSec = 15;
      };
    };
  };
}
