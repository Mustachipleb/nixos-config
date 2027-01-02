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
    ./modules/llama-cpp.nix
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

  # Colmena (run from this host) deploys to the configured nodes, including
  # andromeda itself, over SSH as root. Authorize the shared key for root so
  # the self-deploy `ssh root@localhost` works.
  users.users.root.openssh.authorizedKeys.keys = [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOw3bIQ+Ss8sjcYU5QyADiVs+ymCcRw0/4mi/Yk3LGxI mustachio@andromeda.dragonlegion.be"
  ];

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

  services.opensnitch = {
    enable = true;
    rules."allow-lan-ssh" = {
      name = "allow-lan-ssh";
      description = "Allow ssh binaries (including sshfs' own openssh) to reach the LAN on port 22.";
      enabled = true;
      action = "allow";
      duration = "always";
      precedence = true;
      nolog = true;
      operator = {
        type = "list";
        operand = "list";
        sensitive = false;
        list = [
          {
            type = "regexp";
            operand = "process.path";
            data = "^/nix/store/[a-z0-9]+-openssh-[^/]+/bin/ssh$";
            sensitive = true;
          }
          {
            type = "network";
            operand = "dest.network";
            data = "192.168.1.0/24";
            sensitive = false;
          }
          {
            type = "simple";
            operand = "dest.port";
            data = "22";
            sensitive = false;
          }
        ];
      };
    };
  };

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

  # Join the tailnet. The auth key is an agenix secret; the checked-in .age
  # file is a placeholder until it is re-encrypted with a real key
  # (see machines/andromeda/secrets/secrets.nix).
  age.secrets.tailscale-authkey = {
    file = ./secrets/tailscale-authkey.age;
  };

  drlg.tailscale = {
    enable = true;
    authKeyFile = config.age.secrets.tailscale-authkey.path;
    serverUrl = "https://headscale.dragonlegion.be";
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
