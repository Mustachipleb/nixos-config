{
  config,
  lib,
  pkgs,
  ...
}:

{
  imports = [
    # Include the results of the hardware scan.
    ./hardware-configuration.nix
  ];

  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

  # Keep the store small on the always-on servers (andromeda is the dev
  # machine and keeps manual gc control).
  nix.gc = {
    automatic = true;
    dates = "daily";
    options = "--delete-older-than 7d";
  };

  nixpkgs.config.allowUnfree = true;

  # Use the systemd-boot EFI boot loader.
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  boot.kernelParams = [
    "intel_idle.max_cstate=1"
    "processor.max_cstate=1"
  ];

  services.fstrim.enable = true;

  networking.hostName = "circinus"; # Define your hostname.
  # Resolve headscale via the LAN so tailscaled doesn't depend on AdGuard's
  # split-DNS rewrite or on router NAT hairpinning.
  networking.extraHosts = "192.168.1.20 headscale.dragonlegion.be";
  # Pick only one of the below networking options.
  # networking.wireless.enable = true;  # Enables wireless support via wpa_supplicant.
  networking.networkmanager.enable = true; # Easiest to use and most distros use this by default.

  # Set your time zone.
  time.timeZone = "Europe/Brussels";

  # Join the tailnet. The auth key is an agenix secret; the checked-in .age
  # file is a placeholder until it is re-encrypted with a real key
  # (see machines/circinus/secrets/secrets.nix).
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
    allowedTCPPorts = [
      80
      443
      8280
      8281
      25565
    ];
  };

  programs.zsh.enable = true;

  virtualisation.docker = {
    enable = true;
    rootless = {
      enable = true;
      setSocketVariable = true;
    };
    daemon.settings = {
      hosts = [
        "unix:///var/run/docker.sock"
      ];
    };
  };

  users.users.root.openssh.authorizedKeys.keys = [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOw3bIQ+Ss8sjcYU5QyADiVs+ymCcRw0/4mi/Yk3LGxI mustachio@andromeda.dragonlegion.be"
  ];

  # Define a user account. Don't forget to set a password with ‘passwd’.
  users.users.mustachio = {
    isNormalUser = true;
    description = "Mustachio";
    extraGroups = [
      "wheel"
      "docker"
    ];
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOw3bIQ+Ss8sjcYU5QyADiVs+ymCcRw0/4mi/Yk3LGxI mustachio@andromeda.dragonlegion.be"
    ];

    shell = pkgs.zsh;
  };

  environment.systemPackages = with pkgs; [
    wget
    git
  ];

  services.openssh = {
    enable = true;
    settings.PasswordAuthentication = false;
    settings.KbdInteractiveAuthentication = false;
    settings.PermitRootLogin = "prohibit-password";
  };
  programs.ssh.startAgent = true;

  # TODO: Decommission samba in favour of a fuse mount
  services.samba = {
    enable = true;
    openFirewall = true;
    settings = {
      global = {
        workgroup = "WORKGROUP";
        "server string" = "smbnix";
        "netbios name" = "smbnix";
        security = "user";
        "hosts allow" = "192.168.1. 192.168.0. 127.0.0.1 localhost";
        "hosts deny" = "0.0.0.0/0";
        "ntlm auth" = true;
      };

      home = {
        path = config.users.users.mustachio.home;
        browseable = "yes";
        "read only" = "no";
        "guest ok" = "no";
        "create mask" = "0644";
        "directory mask" = "0755";
        "force user" = "mustachio";
        "force group" = "users";
      };
    };
  };

  systemd.services.compose = {
    enable = false; # TODO: Rework needed
    script = ''
      docker compose -f ${config.users.users.mustachio.home}/docker/compose.yml up --remove-orphans
    '';
    wantedBy = [ "multi-user.target" ];
    # If you use podman
    # after = ["podman.service" "podman.socket"];
    # If you use docker
    after = [
      "docker.service"
      "docker.socket"
    ];
    path = [ pkgs.docker ];
  };

  drlg.powerManagement = {
    enable = true;

    preventSleep = true;
    preventHddSpindown = false;
    disableUsbAutosuspend = true;

    disablePowertopAutoTune = false;
    disableTlp = true;
    restrictCpuCStates = true;
  };

  drlg.hardening = {
    enable = true;
    fwupdAutoUpdate = true;
  };

  security.pki.caCertificateBlacklist = [
    # CVE-2026-111943
    "Comodo AAA Services root"
  ];

  # Persistent journal so logs survive reboots
  services.journald.settings.Journal.Storage = "persistent";

  # This option defines the first version of NixOS you have installed on this particular machine,
  # and is used to maintain compatibility with application data (e.g. databases) created on older NixOS versions.
  #
  # Most users should NEVER change this value after the initial install, for any reason,
  # even if you've upgraded your system to a new NixOS release.
  #
  # This value does NOT affect the Nixpkgs version your packages and OS are pulled from,
  # so changing it will NOT upgrade your system - see https://nixos.org/manual/nixos/stable/#sec-upgrading for how
  # to actually do that.
  #
  # This value being lower than the current NixOS release does NOT mean your system is
  # out of date, out of support, or vulnerable.
  #
  # Do NOT change this value unless you have manually inspected all the changes it would make to your configuration,
  # and migrated your data accordingly.
  #
  # For more information, see `man configuration.nix` or https://nixos.org/manual/nixos/stable/options#opt-system.stateVersion .
  system.stateVersion = "26.11"; # Did you read the comment?
}
