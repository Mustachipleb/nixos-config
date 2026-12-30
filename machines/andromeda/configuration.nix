# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running ‘nixos-help’).

{
  config,
  pkgs,
  nixpkgs-unstable,
  nixpkgs-master,
  ...
}:

{
  imports = [
    # Include the results of the hardware scan.
    ./hardware-configuration.nix
    ./modules/graphics.nix
    ./modules/gnome.nix
    ./modules/mounts.nix
    ./modules/steam-frame.nix
  ];

  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

  services.fstrim.enable = true;

  # Bootloader.
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
  boot.kernelPackages = pkgs.linuxPackages_latest;

  networking.hostName = "andromeda"; # Define your hostname.
  # networking.wireless.enable = true;  # Enables wireless support via wpa_supplicant.

  # FIXME: Need to be disabled so long as mount folders are under home. Otherwise it will index the NAS and that's not nice.
  services.gnome.localsearch.enable = false;
  services.gnome.tinysparql.enable = false;

  # Enable networking
  networking.networkmanager = {
    enable = true;
    plugins = with pkgs; [
      networkmanager-openvpn
    ];
  };
  #  services.openvpn.servers = {
  #    airVPN = {
  #      config = ''config /root/nixos/openvpn/airvpn.ovpn '';
  #      updateResolvConf = true;
  #    };
  #  };

  services.udev.packages = with pkgs; [ gnome-settings-daemon ];

  # Set your time zone.
  time.timeZone = "Europe/Brussels";

  # Select internationalisation properties.
  i18n.defaultLocale = "en_GB.UTF-8";

  # Enable sound with pipewire.
  services.pulseaudio.enable = false;
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
  };

  # Enable CUPS to print documents.
  services.printing.enable = true;

  users.defaultUserShell = pkgs.zsh;
  programs.zsh.enable = true;
  users.users.mustachio = {
    isNormalUser = true;
    description = "Mustachio";
    extraGroups = [
      "networkmanager"
      "wheel"
      "keys"
      "fuse"
      "docker"
    ];
    packages = with pkgs; [
      #  thunderbird
    ];
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOw3bIQ+Ss8sjcYU5QyADiVs+ymCcRw0/4mi/Yk3LGxI mustachio@andromeda.dragonlegion.be"
    ];
  };

  drlg.stylix = {
    enable = true;
    autoEnable = true;
  };

  drlg.hardening = {
    enable = true;
    fwupdAutoUpdate = true;
  };

  # Allow unfree packages
  nixpkgs.config.allowUnfree = true;

  programs.steam = {
    enable = true;
    protontricks.enable = true;
    gamescopeSession.enable = true;
    remotePlay.openFirewall = true;
  };

  programs.gamemode.enable = true;

  programs.nh = {
    enable = true;
    clean.enable = true;
    clean.extraArgs = "--keep-since 7d --keep 5";
    flake = "${config.users.users.mustachio.home}/nixos-config"; # sets NH_OS_FLAKE variable for you
  };

  # Enables running generic binaries through NixOS.
  # This goes against the core principles of NixOS, but in some cases it is much simpler than dealing with alternative means.
  # I mostly intend to use this for running pre-packaged binaries in node modules.
  programs.nix-ld = {
    enable = true;
  };

  # Support Ninjaforce HID device management
  services.udev.extraRules = ''
    KERNEL=="hidraw*", SUBSYSTEM=="hidraw", ATTRS{idVendor}=="093a", MODE="0660", GROUP="users", TAG+="uaccess"
  '';

  services.opensnitch.enable = true;

  # List packages installed in system profile. To search, run:
  # $ nix search wget
  environment.systemPackages =
    with nixpkgs-unstable;
    #  let
    #    llama = (llama-cpp.override { cudaSupport = true; }).overrideAttrs (old: {
    #      version = "1.1.1";
    #      src = fetchFromGitHub {
    #        owner = "ggml-org";
    #        repo = "llama.cpp";
    #        tag = "v1.1.1";
    #        hash = "sha256-TbaztJwADE4M3BsdAQ/tz44UuzHWDRU6uWZWInzjgLw=";
    #      };
    #      npmDepsHash = "sha256-ogXf1Ay3TnCLbkMcXVHdZhxL3PzJdlMT+RyXpcy/Qrw=";
    #    });
    #  in
    [
      hydrapaper # Spanned wallpaper config
      sshfs # Needed for network mounts with fuse
      nixfmt # Nix file formatter
      nil # Language server to use in IDE

      # Thermals and monitoring
      lm_sensors
      lshw
      nvtop
      liquidctl
      openrgb-with-all-plugins

      nodejs_24

      # Vulnerability scanning
      syft
      grype

      (nixpkgs-master.llama-cpp.override { cudaSupport = true; })
      python3Packages.huggingface-hub
      nixpkgs-master.opencode
      nixpkgs-master.opencode-desktop
    ];

  # Use native wayland for chromium apps (Electron etc)
  environment.sessionVariables.NIXOS_OZONE_WL = "1";

  # Thermals
  services.thermald.enable = true;
  programs.coolercontrol.enable = true;

  services.hardware.openrgb = {
    enable = true;
    package = pkgs.openrgb-with-all-plugins;
    motherboard = "amd";
  };
  boot.kernelModules = [ "i2c-dev" ];
  hardware.i2c.enable = true;

  virtualisation.docker.enable = true;

  # Some programs need SUID wrappers, can be configured further or are
  # started in user sessions.
  # programs.mtr.enable = true;
  # programs.gnupg.agent = {
  #   enable = true;
  #   enableSSHSupport = true;
  # };

  # Enable the OpenSSH daemon.
  services.openssh = {
    enable = true;
    settings.PasswordAuthentication = false;
    settings.KbdInteractiveAuthentication = false;
    settings.PermitRootLogin = "prohibit-password";
  };

  # Local LLM server, llama.cpp router mode: models load on demand by id
  # and are switched from OpenCode's /models. modelsMax = 1 keeps a single
  # model resident on the 10 GB GPU (switching evicts the previous one).
  #
  # Qwen4-35B-A3B quants are two GGUF shards: shard 1 holds the model,
  # shard 2 only the per-layer n-gram "engram" table (20.5B values, kept in
  # system RAM via overrideTensor). The engram folder on the data disk holds
  # the same table at other precisions; --ple (shard alias) swaps it in
  # without re-downloading shard 1.
  drlg.llama-cpp = {
    enable = true;
    autoStart = false;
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

  networking.firewall = {
    enable = true;
    allowedTCPPorts = [ ];
    allowedUDPPorts = [ ];
  };

  security.pki.caCertificateBlacklist = [
    # CVE-2026-111943
    "Comodo AAA Services root"
  ];

  # This value determines the NixOS release from which the default
  # settings for stateful data, like file locations and database versions
  # on your system were taken. It‘s perfectly fine and recommended to leave
  # this value at the release version of the first install of this system.
  # Before changing this value read the documentation for this option
  # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
  system.stateVersion = "26.11"; # Did you read the comment?
}
