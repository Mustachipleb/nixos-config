{
  config,
  pkgs,
  nixpkgs-unstable,
  nixpkgs-master,
  system,
  spicetify-nix,
  ...
}:

# Packages that should be installed to the user profile.
let
  spicePkgs = spicetify-nix.legacyPackages.${system};

  # De vuilbak
  miscPackages = with nixpkgs-unstable; [
    fastfetch
    nnn # terminal file manager

    # archives
    zip
    xz
    unzip
    p7zip

    # utils
    ripgrep # recursively searches directories for a regex pattern
    jq # A lightweight and flexible command-line JSON processor
    yq-go # yaml processor https://github.com/mikefarah/yq
    eza # A modern replacement for ‘ls’
    fzf # A command-line fuzzy finder

    # networking tools
    mtr # A network diagnostic tool
    iperf3
    dnsutils # `dig` + `nslookup`
    ldns # replacement of `dig`, it provide the command `drill`
    aria2 # A lightweight multi-protocol & multi-source command-line download utility
    socat # replacement of openbsd-netcat
    nmap # A utility for network discovery and security auditing
    ipcalc # it is a calculator for the IPv4/v6 addresses

    # misc
    cowsay
    file
    which
    tree
    gnused
    gnutar
    gawk
    zstd
    gnupg

    # nix related
    #
    # it provides the command `nom` works just like `nix`
    # with more details log output
    nix-output-monitor

    btop # replacement of htop/nmon
    iotop # io monitoring
    iftop # network monitoring

    # system call monitoring
    strace # system call monitoring
    ltrace # library call monitoring
    lsof # list open files

    # system tools
    sysstat
    lm_sensors # for `sensors` command
    ethtool
    pciutils # lspci
    usbutils # lsusb

    nixpkgs-master.gitkraken
    github-copilot-cli

    zsh-powerlevel10k
    meslo-lgs-nf

    prusa-slicer
    signal-desktop
    obsidian
    (nixpkgs-master.protonmail-desktop.override { electron = electron-bin; }) # Use the prebuilt electron bin because building electron from source is a horrible experience.
    synology-drive-client
    pinta

    prismlauncher
    bs-manager

    httptoolkit
    libreoffice
  ];
in
{
  imports = [
    ./modules/gnome.nix
    ./modules/browser/secrets
    spicetify-nix.homeManagerModules.spicetify
  ];

  home.username = "mustachio";
  home.homeDirectory = "/home/mustachio";

  xdg.mimeApps.enable = true;

  stylix.targets.firefox.profileNames = [ "default" ];

  home.packages = miscPackages;

  programs.spicetify = {
    enable = true;
    alwaysEnableDevTools = true;
    enabledExtensions = with spicePkgs.extensions; [
      shuffle
      songStats
      catJamSynced
      sortPlay
      spicyLyrics
    ];
  };

  programs.vesktop = {
    enable = true;

    vencord.settings = {
      autoUpdate = true;
      autoUpdateNotification = true;
      notifyAboutUpdates = true;

      plugins = {
        ClearURLs.enabled = true;
        FixYoutubeEmbeds.enabled = true;
      };
    };
  };

  stylix.targets.spicetify.colors.override = {
    base04 = "f9cc6c"; # Make yellow great again
  };

  stylix.targets.vesktop = {
    enable = true;
    colors.override = {
      base0B = "f9cc6c"; # Make yellow great again
    };
  };

  programs.mangohud.enable = true;

  services.opensnitch-ui.enable = true;

  drlg = {
    shell = {
      enable = true;
      sessionPath = [ "${config.home.homeDirectory}/.npm-global/bin" ];
      rebuildCommand = "nh os switch -a";
      deployCommand = "colmena apply";
    };

    git = {
      enable = true;
      enableGithub = true;
    };

    librewolf = {
      enable = true;
    };

    jetbrains = {
      enable = true;

      editors = {
        webstorm = {
          version = "2026.3";
          plugins = [
            "nix-idea"
            "org.jetbrains.junie"
            "zielu.gittoolbox"
            "com.intellij.ml.llm"
            "izhangzhihao.rainbow.brackets"
            "monokai-pro"
          ];
        };

        rider = {
          enable = false;
          version = "2026.2.3";
          plugins = [
            "org.jetbrains.junie"
            "zielu.gittoolbox"
            "com.intellij.ml.llm"
            "izhangzhihao.rainbow.brackets"
            "monokai-pro"
          ];
        };
      };
    };

    stylix = {
      enableMonokaiOverrides = true;
    };
  };

  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;

    settings = {
      "*" = {
        ForwardAgent = false;
        AddKeysToAgent = "yes";
        Compression = false;
        ServerAliveInterval = 0;
        ServerAliveCountMax = 3;
        HashKnownHosts = false;
        UserKnownHostsFile = "~/.ssh/known_hosts";
        ControlMaster = "no";
        ControlPath = "~/.ssh/master-%r@%n:%p";
        ControlPersist = "no";
      };

      "circinus" = {
        HostName = "192.168.1.12";
        User = "root";
        IdentityFile = "~/.ssh/id_ed25519";
        IdentitiesOnly = true;
      };

      "condor" = {
        HostName = "192.168.1.20";
        User = "root";
        IdentityFile = "~/.ssh/id_ed25519";
        IdentitiesOnly = true;
      };
    };
  };

  # OpenCode V2 config. The local llama.cpp router (drlg.llama-cpp) serves
  # three Qwen4 quantizations; each model's limit mirrors its preset
  # ctx-size in machines/andromeda/configuration.nix (OpenCode cannot
  # discover limits from llama.cpp's /v1/models). cli.json and the
  # GitKraken-managed plugins/gk-hooks.js are intentionally left unmanaged.
  programs.opencode = {
    enable = true;
    package = nixpkgs-master.opencode;
    validateFiles.config = true;
    context = ./opencode/AGENTS.md;

    settings = {
      autoupdate = false;
      model = "llamacpp/qwen4";

      tool_output = {
        max_lines = 1000;
        max_bytes = 24576;
      };

      providers.llamacpp = {
        name = "llama.cpp (local)";
        package = "@opencode/ai/providers/openai-compatible";
        settings.baseURL = "http://127.0.0.1:8080/v1";

        models = {
          qwen4 = {
            modelID = "qwen4";
            name = "Qwen4 35B-A3B (Q3_K_XL)";
            capabilities = {
              tools = true;
              reasoning.supported = true;
              input = [
                "text"
                "image"
              ];
              output = [ "text" ];
            };
            limit = {
              context = 229376;
              input = 212992;
              output = 16384;
            };
          };

          qwen4q4 = {
            modelID = "qwen4q4";
            name = "Qwen4 35B-A3B (Q4_K_XL)";
            capabilities = {
              tools = true;
              reasoning.supported = true;
              input = [
                "text"
                "image"
              ];
              output = [ "text" ];
            };
            limit = {
              context = 212992;
              input = 196608;
              output = 16384;
            };
          };

          qwen4q4q8 = {
            modelID = "qwen4q4q8";
            name = "Qwen4 35B-A3B (Q4 + Q8 engram)";
            capabilities = {
              tools = true;
              reasoning.supported = true;
              input = [
                "text"
                "image"
              ];
              output = [ "text" ];
            };
            limit = {
              context = 212992;
              input = 196608;
              output = 16384;
            };
          };
        };
      };

      compaction = {
        auto = true;
        background = false;
        keep.tokens = 23000;
        buffer = "10%";
      };

      mcp.servers = {
        kagi = {
          type = "remote";
          url = "https://mcp.kagi.com/mcp";
          oauth.client_id = "393794653092071821";
        };
      };

      agents.title.model = "llamacpp/qwen4";
    };
  };

  # This value determines the home Manager release that your
  # configuration is compatible with. This helps avoid breakage
  # when a new home Manager release introduces backwards
  # incompatible changes.
  #
  # You can update home Manager without changing this value. See
  # the home Manager release notes for a list of state version
  # changes in each release.
  home.stateVersion = "26.11";
}
