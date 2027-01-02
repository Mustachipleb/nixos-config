{ ... }:

{
  # Local LLM server, llama.cpp router mode: models load on demand by id
  # and are switched from OpenCode's /models. modelsMax = 1 keeps a single
  # model resident on the 10 GB GPU (switching evicts the previous one);
  # idle models sleep after 10 minutes and release VRAM.
  #
  # Qwen4-35B-A3B quants are two GGUF shards: shard 1 holds the model,
  # shard 2 only the per-layer n-gram "engram" table (20.5B values, kept in
  # system RAM via overrideTensor). The engram folder on the data disk holds
  # the same table at other precisions; --ple (shard alias) swaps it in
  # without re-downloading shard 1.
  drlg.llama-cpp = {
    enable = true;
    autoStart = true;
    # Bind all interfaces so both local callers (127.0.0.1:8080) and tailnet
    # clients (100.64.0.1:8080) work. LAN stays blocked by the firewall
    # (allowedTCPPorts = [ ]); tailnet access is gated by Headscale ACLs.
    host = "0.0.0.0";
    modelsMax = 1;
    models.qwen4 = {
      model = "/mnt/mayall/models/qwen4/UD-Q3_K_XL/Qwen4-35B-A3B-UD-Q3_K_XL-00001-of-00002.gguf";
      mmproj = "/mnt/mayall/models/qwen4/UD-Q3_K_XL/mmproj-BF16.gguf";
      contextSize = 229376;
      parallel = 1;
      gpuLayers = 99;
      nCpuMoe = 40;
      flashAttention = "on";
      cacheTypeK = "q8_0";
      cacheTypeV = "q8_0";
      ubatchSize = 2048;
      temp = 1.0;
      topP = 0.95;
      topK = 20;
      minP = 0.0;
      specType = "draft-mtp";
      specDraftNMax = 4;
      specDraftPMin = 0.5;
      loadMode = "mmap";
      lazyMode = "on";
      overrideTensor = "per_layer_token_embd=CPU";
      reasoningBudget = 4096;
      reasoningBudgetMessage = "... thinking budget exceeded, let's answer now.";
      sleepIdleSeconds = 600;
      chatTemplateFile = "/mnt/mayall/models/qwen4/chat_template.jinja";
    };
    # Q4 experiment: same recipe as qwen4, 4-bit weights (shard 1 is 25.1 GB
    # vs 19.4 GB; if it no longer fits in VRAM, raise nCpuMoe step by step).
    models.qwen4q4 = {
      model = "/mnt/mayall/models/qwen4/UD-Q4_K_XL/Qwen4-35B-A3B-UD-Q4_K_XL-00001-of-00002.gguf";
      mmproj = "/mnt/mayall/models/qwen4/UD-Q4_K_XL/mmproj-BF16.gguf";
      contextSize = 212992;
      parallel = 1;
      gpuLayers = 99;
      nCpuMoe = 40;
      flashAttention = "on";
      cacheTypeK = "q8_0";
      cacheTypeV = "q8_0";
      ubatchSize = 2048;
      temp = 1.0;
      topP = 0.95;
      topK = 20;
      minP = 0.0;
      specType = "draft-mtp";
      specDraftNMax = 4;
      specDraftPMin = 0.5;
      loadMode = "mmap";
      lazyMode = "on";
      overrideTensor = "per_layer_token_embd=CPU";
      reasoningBudget = 4096;
      reasoningBudgetMessage = "... thinking budget exceeded, let's answer now.";
      sleepIdleSeconds = 600;
      chatTemplateFile = "/mnt/mayall/models/qwen4/chat_template.jinja";
    };
    # Q4 + Q8_0 engram table (RMSE 0.0053 vs 0.0758 for the bundled IQ4_NL):
    # --ple supplies the table, the quant's own shard 2 is skipped. The table
    # (21.8 GB) lives in system RAM like the IQ4_NL one does.
    models.qwen4q4q8 = {
      model = "/mnt/mayall/models/qwen4/UD-Q4_K_XL/Qwen4-35B-A3B-UD-Q4_K_XL-00001-of-00002.gguf";
      mmproj = "/mnt/mayall/models/qwen4/UD-Q4_K_XL/mmproj-BF16.gguf";
      ple = "/mnt/mayall/models/qwen4/engram/Qwen4-35B-A3B-engram-Q8_0.gguf_file";
      contextSize = 212992;
      parallel = 1;
      gpuLayers = 99;
      nCpuMoe = 40;
      flashAttention = "on";
      cacheTypeK = "q8_0";
      cacheTypeV = "q8_0";
      ubatchSize = 2048;
      temp = 1.0;
      topP = 0.95;
      topK = 20;
      minP = 0.0;
      specType = "draft-mtp";
      specDraftNMax = 4;
      specDraftPMin = 0.5;
      loadMode = "mmap";
      lazyMode = "on";
      overrideTensor = "per_layer_token_embd=CPU";
      reasoningBudget = 4096;
      reasoningBudgetMessage = "... thinking budget exceeded, let's answer now.";
      sleepIdleSeconds = 600;
      chatTemplateFile = "/mnt/mayall/models/qwen4/chat_template.jinja";
    };
  };
}
