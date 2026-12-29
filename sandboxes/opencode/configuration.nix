{
  config,
  lib,
  pkgs,
  nixpkgs-master,
  ...
}:

{
  nixpkgs.config.allowUnfree = true;

  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

  system.stateVersion = "26.11";

  # This configuration is only ever built as a QEMU VM (virtualisation.vmVariant
  # below), never as an installable system image. NixOS 26.11 changed two
  # defaults that a VM-only config would otherwise trip:
  #   - boot.loader.grub.enable now defaults to true (outside containers), and
  #     grub asserts a bootable device list; the VM boots the kernel/initrd
  #     directly (virtualisation.directBoot), so no bootloader is needed.
  #   - the systemd initrd (boot.initrd.systemd.root = "fstab") asserts a root
  #     in fileSystems; the VM variant supplies fileSystems."/" itself via the
  #     qemu module (mkVMOverride, higher priority), so the placeholder below
  #     only satisfies the base-config assertions and is overridden at VM
  #     build time.
  boot.loader.grub.enable = false;
  fileSystems."/" = {
    device = "/dev/vda";
    fsType = "ext4";
  };

  networking = {
    hostName = "opencode-sandbox";
    useDHCP = false;
    enableIPv6 = false;

    interfaces.eth0.ipv4.addresses = [
      {
        address = "10.0.2.15";
        prefixLength = 24;
      }
    ];
    defaultGateway = {
      address = "10.0.2.2";
      interface = "eth0";
    };
    # Explicit public resolvers: the host-side egress filter allows public
    # internet but blocks the host's LAN, including its own resolvers.
    nameservers = [
      "1.1.1.1"
      "1.0.0.1"
    ];

    firewall = {
      enable = true;
      allowedTCPPorts = [
        3000
        4173
        5173
      ];
    };
  };

  time.timeZone = "Europe/Brussels";
  i18n.defaultLocale = "en_US.UTF-8";

  services.openssh = {
    enable = true;
    openFirewall = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
      AllowUsers = [ "agent" ];
    };
  };

  users.users.agent = {
    isNormalUser = true;
    description = "Sandboxed OpenCode agent";
    extraGroups = [ ];
    linger = true;
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOw3bIQ+Ss8sjcYU5QyADiVs+ymCcRw0/4mi/Yk3LGxI [EMAIL]"
    ];
  };

  # Rootless Docker: the daemon and all containers run as the unprivileged
  # agent user inside the VM. No rootful dockerd and no docker group.
  # Containers inherit the VM's network path, so the host-side egress filter
  # for QEMU still applies to them.
  virtualisation.docker.rootless = {
    enable = true;
    setSocketVariable = true;
  };

  security.sudo.enable = false;

  programs.git = {
    enable = true;
    config = {
      init.defaultBranch = "main";
      user.name = "OpenCode agent";
      user.email = "[EMAIL]";
    };
  };

  environment.etc."opencode/opencode.json".source = ./opencode.json;

  # OpenCode reads the system-wide config at /etc/opencode/opencode.json and
  # writes its runtime state under ~/.config/opencode as the agent user.
  # Repair ownership on existing disks (an earlier tmpfiles rule created this
  # directory as root before the agent user was available at boot) and drop
  # any stale config symlink so the agent's own runtime files work normally.
  systemd.services.agent-config-perms = {
    description = "Ensure the agent owns its OpenCode config directory";
    wantedBy = [ "multi-user.target" ];
    before = [ "sshd.service" ];
    unitConfig.ConditionPathExists = "/home/agent/.config";
    serviceConfig = {
      Type = "oneshot";
      ExecStart = pkgs.writeShellScript "fix-agent-config-perms" ''
        set -eu
        rm -f /home/agent/.config/opencode/opencode.json
        chown -R agent:users /home/agent/.config
        chmod 755 /home/agent/.config
        chmod 755 /home/agent/.config/opencode 2>/dev/null || true
      '';
    };
  };

  environment.systemPackages = with pkgs; [
    nixpkgs-master.opencode
    chromium
    nodejs_24
    docker-compose
    tmux
    ripgrep
    fd
    jq
    curl
    gnused
    gawk
    findutils
    which
    less
    psmisc
  ];

  # The writable store upper (/nix/.rw-store) is tmpfs, so Nix's database,
  # profiles, and GC roots must be ephemeral too. Otherwise they persist on
  # the root disk and refer to store paths that disappeared on reboot.
  systemd.tmpfiles.rules = [
    "d /nix/var/nix/gcroots 0755 root root - -"
    "d /nix/var/nix/gcroots/auto 0755 root root - -"
    "d /nix/var/nix/gcroots/per-user 0755 root root - -"
    "d /nix/var/nix/profiles 0755 root root - -"
    "d /nix/var/nix/profiles/per-user 0755 root root - -"
  ];

  virtualisation.vmVariant = {
    virtualisation = {
      fileSystems = {
        "/nix/var/nix/db" = {
          device = "tmpfs";
          fsType = "tmpfs";
          options = [ "mode=0755" ];
          neededForBoot = true;
        };
        "/nix/var/nix/gcroots" = {
          device = "tmpfs";
          fsType = "tmpfs";
          options = [ "mode=0755" ];
          neededForBoot = true;
        };
        "/nix/var/nix/profiles" = {
          device = "tmpfs";
          fsType = "tmpfs";
          options = [ "mode=0755" ];
          neededForBoot = true;
        };
      };

      memorySize = 8192;
      cores = 4;
      diskSize = 40960;
      graphics = false;

      # All host forwards bind to host loopback only.
      forwardPorts = [
        {
          from = "host";
          host.address = "127.0.0.1";
          host.port = 2222;
          guest.address = "10.0.2.15";
          guest.port = 22;
        }
        {
          from = "host";
          host.address = "127.0.0.1";
          host.port = 3000;
          guest.address = "10.0.2.15";
          guest.port = 3000;
        }
        {
          from = "host";
          host.address = "127.0.0.1";
          host.port = 4173;
          guest.address = "10.0.2.15";
          guest.port = 4173;
        }
        {
          from = "host";
          host.address = "127.0.0.1";
          host.port = 5173;
          guest.address = "10.0.2.15";
          guest.port = 5173;
        }
      ];
    };
  };
}
