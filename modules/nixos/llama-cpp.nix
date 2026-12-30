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

  # Per-model tuning options. They are rendered into the [name] section of
  # the router preset INI (see presetFile below). INI keys match the
  # llama.cpp CLI argument aliases (common/arg.cpp), which is what
  # --models-preset matches keys against. Options default to null so a
  # model only gets the flags it explicitly sets, and unset flags fall
  # back to llama.cpp's own defaults.
  modelOptions = {
    model = lib.mkOption {
      type = types.path;
      description = "Path to the GGUF model file.";
    };

    mmproj = lib.mkOption {
      type = types.nullOr types.path;
      default = null;
      description = ''
        Path to the multimodal projector (vision) GGUF, if any. When set,
        `no-mmproj-offload = true` is rendered as well, keeping the
        projector in host memory instead of VRAM.
      '';
    };

    contextSize = lib.mkOption {
      type = types.nullOr types.ints.unsigned;
      default = null;
      description = "`ctx-size` (-c): context window size in tokens.";
    };

    parallel = lib.mkOption {
      type = types.nullOr types.ints.unsigned;
      default = null;
      description = ''
        `parallel` (-np): number of server slots. When unset, llama-server
        auto-chooses the slot count (currently 4 with a unified KV pool).
      '';
    };

    gpuLayers = lib.mkOption {
      type = types.nullOr types.ints.unsigned;
      default = null;
      description = "`n-gpu-layers` (-ngl): layers to offload to the GPU.";
    };

    nCpuMoe = lib.mkOption {
      type = types.nullOr types.ints.unsigned;
      default = null;
      description = "`n-cpu-moe`: number of MoE expert layers kept on the CPU.";
    };

    flashAttention = lib.mkOption {
      type = types.nullOr (
        types.enum [
          "on"
          "off"
          "auto"
        ]
      );
      default = null;
      description = "`flash-attn` (-fa): Flash Attention mode.";
    };

    cacheTypeK = lib.mkOption {
      type = types.nullOr types.str;
      default = null;
      description = "`cache-type-k` (-ctk): KV cache quantization for keys.";
    };

    cacheTypeV = lib.mkOption {
      type = types.nullOr types.str;
      default = null;
      description = "`cache-type-v` (-ctv): KV cache quantization for values.";
    };

    ubatchSize = lib.mkOption {
      type = types.nullOr types.ints.unsigned;
      default = null;
      description = "`ubatch-size` (-ub): micro-batch size.";
    };

    temp = lib.mkOption {
      type = types.nullOr types.float;
      default = null;
      description = "Sampling temperature (`temp`).";
    };

    topP = lib.mkOption {
      type = types.nullOr types.float;
      default = null;
      description = "Sampling top-p (`top-p`).";
    };

    topK = lib.mkOption {
      type = types.nullOr types.ints.unsigned;
      default = null;
      description = "Sampling top-k (`top-k`).";
    };

    minP = lib.mkOption {
      type = types.nullOr types.float;
      default = null;
      description = "Sampling min-p (`min-p`).";
    };

    specType = lib.mkOption {
      type = types.nullOr types.str;
      default = null;
      description = ''
        `spec-type`: speculative decoding scheme (e.g. "draft-mtp" for
        the model's multi-token-prediction heads). Null disables it.
        When set, `spec-draft-n-max` and `spec-draft-p-min` are rendered
        as well (their defaults below apply when unset).
      '';
    };

    specDraftNMax = lib.mkOption {
      type = types.nullOr types.ints.unsigned;
      default = 4;
      description = "`spec-draft-n-max`: max draft tokens per step.";
    };

    specDraftPMin = lib.mkOption {
      type = types.nullOr types.float;
      default = 0.5;
      description = "`spec-draft-p-min`: minimum draft acceptance probability.";
    };

    loadMode = lib.mkOption {
      type = types.nullOr types.str;
      default = null;
      description = "`load-mode`: how the model is loaded (mmap keeps embeddings on disk).";
    };

    lazyMode = lib.mkOption {
      type = types.nullOr types.str;
      default = null;
      description = "`lazy-mode`: lazy tensor loading.";
    };

    overrideTensor = lib.mkOption {
      type = types.nullOr types.str;
      default = null;
      description = "`override-tensor` (-ot): tensor placement override.";
    };

    ple = lib.mkOption {
      type = types.nullOr types.path;
      default = null;
      description = ''
        `--ple` (alias of `--shard`): load a tensor shard (e.g. a Qwen4
        engram n-gram table at a different precision) from this path instead
        of the model's own split files.
      '';
    };

    sleepIdleSeconds = lib.mkOption {
      type = types.nullOr types.ints.unsigned;
      default = null;
      description = ''
        `sleep-idle-seconds`: idle time after which the model is put to
        sleep (context torn down, VRAM freed) and reloaded on the next
        request. Null leaves the model loaded indefinitely.
      '';
    };

    reasoningBudget = lib.mkOption {
      type = types.nullOr types.ints.unsigned;
      default = null;
      description = ''
        `reasoning-budget`: token budget for reasoning. Null disables it.
        When set, `reasoning-budget-message` is rendered as well.
      '';
    };

    reasoningBudgetMessage = lib.mkOption {
      type = types.str;
      default = "I have spent enough time on this. Give the answer now.";
      description = "Message shown when the reasoning budget is exhausted.";
    };

    chatTemplateFile = lib.mkOption {
      type = types.nullOr types.path;
      default = null;
      description = ''
        `chat-template-file`: path to a custom Jinja chat template file.
        When null, the template embedded in the model's metadata is used.
      '';
    };
  };

  # Render one model as an INI section. The section name becomes the
  # model id that clients send in the "model" field of API requests.
  modelToIni =
    name: m:
    lib.concatStringsSep "\n" (
      [
        "[${name}]"
        "model = ${toString m.model}"
      ]
      ++ lib.optionals (m.mmproj != null) [
        "mmproj = ${toString m.mmproj}"
        "no-mmproj-offload = true"
      ]
      ++ lib.optionals (m.contextSize != null) [
        "ctx-size = ${toString m.contextSize}"
      ]
      ++ lib.optionals (m.parallel != null) [
        "parallel = ${toString m.parallel}"
      ]
      ++ lib.optionals (m.gpuLayers != null) [
        "n-gpu-layers = ${toString m.gpuLayers}"
      ]
      ++ lib.optionals (m.nCpuMoe != null) [
        "n-cpu-moe = ${toString m.nCpuMoe}"
      ]
      ++ lib.optionals (m.flashAttention != null) [
        "flash-attn = ${m.flashAttention}"
      ]
      ++ lib.optionals (m.cacheTypeK != null) [
        "cache-type-k = ${m.cacheTypeK}"
      ]
      ++ lib.optionals (m.cacheTypeV != null) [
        "cache-type-v = ${m.cacheTypeV}"
      ]
      ++ lib.optionals (m.ubatchSize != null) [
        "ubatch-size = ${toString m.ubatchSize}"
      ]
      ++ lib.optionals (m.temp != null) [
        "temp = ${toString m.temp}"
      ]
      ++ lib.optionals (m.topP != null) [
        "top-p = ${toString m.topP}"
      ]
      ++ lib.optionals (m.topK != null) [
        "top-k = ${toString m.topK}"
      ]
      ++ lib.optionals (m.minP != null) [
        "min-p = ${toString m.minP}"
      ]
      ++ lib.optionals (m.specType != null) (
        [ "spec-type = ${m.specType}" ]
        ++ lib.optionals (m.specDraftNMax != null) [
          "spec-draft-n-max = ${toString m.specDraftNMax}"
        ]
        ++ lib.optionals (m.specDraftPMin != null) [
          "spec-draft-p-min = ${toString m.specDraftPMin}"
        ]
      )
      ++ lib.optionals (m.loadMode != null) [
        "load-mode = ${m.loadMode}"
      ]
      ++ lib.optionals (m.lazyMode != null) [
        "lazy-mode = ${m.lazyMode}"
      ]
      ++ lib.optionals (m.overrideTensor != null) [
        "override-tensor = ${m.overrideTensor}"
      ]
      ++ lib.optionals (m.ple != null) [
        "ple = ${toString m.ple}"
      ]
      ++ lib.optionals (m.sleepIdleSeconds != null) [
        "sleep-idle-seconds = ${toString m.sleepIdleSeconds}"
      ]
      ++ lib.optionals (m.reasoningBudget != null) [
        "reasoning-budget = ${toString m.reasoningBudget}"
        "reasoning-budget-message = ${m.reasoningBudgetMessage}"
      ]
      ++ lib.optionals (m.chatTemplateFile != null) [
        "chat-template-file = ${toString m.chatTemplateFile}"
      ]
    );

  # The router reads models from this INI; each [section] is one model,
  # loaded on demand by id. Precedence at load time: router CLI args
  # (below) override each model's section, which overrides the "*"
  # global section (not used here).
  presetFile = pkgs.writeText "drlg-llama-cpp-presets.ini" (
    lib.concatStringsSep "\n\n" (lib.mapAttrsToList modelToIni cfg.models) + "\n"
  );

  # Router-level flags. Everything not taken by the router itself
  # (--models-*, --host, --port, ...) is inherited by every model
  # instance, so per-model tuning lives in the preset, not here.
  routerArgs = [
    "--host"
    cfg.host
    "--port"
    (toString cfg.port)
    "--models-preset"
    presetFile
    "--models-max"
    (toString cfg.modelsMax)
  ]
  ++ lib.optionals cfg.noUi [ "--no-ui" ]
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
        because the router and tuning flags used below (--load-mode,
        --lazy-mode, --models-preset) are newer than the ones in the
        pinned nixpkgs release.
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

    modelsMax = lib.mkOption {
      type = types.ints.unsigned;
      default = 1;
      description = ''
        `--models-max`: maximum number of models kept loaded at once.
        Loading another model evicts the least recently used one. 1 fits
        a single large model on a 10 GB GPU; models load on first request
        and unload when evicted.
      '';
    };

    noUi = lib.mkOption {
      type = types.bool;
      default = true;
      description = "`--no-ui`: skip the built-in web UI.";
    };

    extraFlags = lib.mkOption {
      type = types.listOf types.str;
      default = [ ];
      example = [ "--jinja" ];
      description = ''
        Extra flags appended to the router command line. Note that
        non-router flags given here are inherited by every model
        instance and override the per-model preset sections.
      '';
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

    models = lib.mkOption {
      type = types.attrsOf (
        types.submodule (_: {
          options = modelOptions;
        })
      );
      default = { };
      description = ''
        Models the router serves, keyed by model id. The id is what
        clients send in the "model" field of OpenAI-compatible requests
        (and what OpenCode shows in /models). Each entry is rendered as
        a [section] of the generated --models-preset INI.
      '';
      example = lib.literalExpression ''
        {
          qwen4 = {
            model = "/mnt/mayall/models/qwen4/UD-Q3_K_XL/Qwen4-35B-A3B-UD-Q3_K_XL-00001-of-00002.gguf";
            contextSize = 252144;
          };
        }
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
        ExecStart = lib.escapeShellArgs ([ "${cfg.package}/bin/llama-server" ] ++ map toString routerArgs);
        Restart = "always";
        RestartSec = 15;
      };
    };
  };
}
