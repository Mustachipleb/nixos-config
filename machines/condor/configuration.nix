{
  config,
  lib,
  pkgs,
  agenix,
  system,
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

  boot.loader.grub.enable = true;
  boot.loader.grub.efiSupport = true;
  boot.loader.grub.device = "nodev";
  boot.loader.efi.canTouchEfiVariables = true;

  boot.loader.grub.mirroredBoots = [
    {
      devices = [ "/dev/disk/by-uuid/0799-1261" ];
      path = "/boot-fallback";
    }
  ];

  boot.swraid = {
    enable = true;
    mdadmConf = ''
      ARRAY /dev/md0 level=raid1 num-devices=2 metadata=1.2 \
        name=nixos:0 UUID=dbd608bd:f58098d3:00def587:19cb4139 \
        devices=/dev/disk/by-partuuid/b317d762-ff3b-4431-9635-87473c64d867,/dev/disk/by-partuuid/9ba981b4-ab2a-44b5-8c24-7937d4d1d79d
    '';
  };

  fileSystems."/mnt/data" = {
    device = "/dev/disk/by-uuid/4ab9a250-1ae1-47a9-8e67-634df327e681";
    fsType = "ext4";
    options = [
      "defaults"
      "noatime"
    ];
  };

  networking.hostName = "condor"; # Define your hostname.
  # Resolve headscale via the LAN so tailscaled doesn't depend on AdGuard's
  # split-DNS rewrite or on router NAT hairpinning.
  networking.extraHosts = "192.168.1.20 headscale.dragonlegion.be";

  # Configure network connections interactively with nmcli or nmtui.
  networking.networkmanager.enable = true;

  programs.zsh.enable = true;

  virtualisation.docker = {
    enable = true;
    rootless = {
      enable = false;
    };
    daemon.settings = {
      features.cdi = true;
      hosts = [
        "unix:///var/run/docker.sock"
      ];
      data-root = "/mnt/data/.docker";
    };
  };
  hardware.nvidia-container-toolkit.enable = true;

  hardware.bluetooth = {
    enable = true;
    powerOnBoot = true;
  };

  age.secrets = {
    ".mysql.cnf" = {
      file = ./secrets/mysql.age;
      path = "${config.users.users.mustachio.home}/.mysql.cnf";
    };
    # Join the tailnet. The auth key is an agenix secret; the checked-in .age
    # file is a placeholder until it is re-encrypted with a real key
    # (see machines/condor/secrets/secrets.nix).
    tailscale-authkey = {
      file = ./secrets/tailscale-authkey.age;
    };
  };

  systemd.services.docker-backup = {
    description = "Daily Docker Backup";
    path = with pkgs; [
      docker
      rsync
      gzip
      findutils
    ];
    script = ''
      #!/bin/sh
      set -euo pipefail

      COMPOSE_DIR="/mnt/data/dragonlegion"
      BACKUP_SRC="/mnt/data/dragonlegion/"
      BACKUP_DST="/mnt/backups/docker/"
      EXCLUDES="/home/mustachio/excluded-docker.txt"
      BACKUP_DB_DIR="/mnt/data/dragonlegion/databases/backups"

      cd "$COMPOSE_DIR"

      echo "Backup started at $(date)"
      timestamp=$(date +"%Y%m%d_%H%M%S")

      for c in ''$(docker ps --format '{{.Names}}'); do
          # skip anything that isn't a postgres server
          docker exec "''$c" sh -c 'command -v pg_dumpall' >/dev/null 2>&1 || continue

          exec_cmd=(docker exec)
          if docker exec "''$c" id postgres >/dev/null 2>&1; then
              exec_cmd=(docker exec -u postgres)
          fi

          pguser=''$("''${exec_cmd[@]}" "''$c" sh -c 'printf %s "''${POSTGRES_USER:-postgres}"')
          name=''${c//-/_}
          out="''$BACKUP_DB_DIR/''${name}_''${timestamp}.sql.gz"
          tmp="''$out.part"

          echo "dumping $c (user $pguser)"
          if ! "''${exec_cmd[@]}" "''$c" pg_dumpall -U "$pguser" | gzip > "$tmp"; then
              echo "FAILED: $c" >&2
              rm -f "''$tmp"
              continue
          fi

          if ! zcat "''$tmp" | tail -n 20 | grep -q 'PostgreSQL database cluster dump complete'; then
              echo "FAILED: ''$c (truncated dump)" >&2
              rm -f "''$tmp"
              continue
          fi

          mv "''$tmp" "''$out"
      done

      echo "Backing up mysql"
      MYSQL_ROOT_PASSWORD="$(docker exec mysql printenv MYSQL_ROOT_PASSWORD)"
      docker exec --user root mysql env MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysqldump \
        --user=root \
        --all-databases \
        --single-transaction \
        --routines \
        --triggers \
        --events \
        --set-gtid-purged=OFF \
        | gzip > "$BACKUP_DB_DIR/mysql_backup_''${timestamp}.sql.gz"

      echo "Pruning old database backups..."
      find "$BACKUP_DB_DIR" -maxdepth 1 -type f -name "*.sql.gz" -mtime +7 -delete

      echo "Stopping Docker Compose stack..."
      docker compose -f docker-compose-t2.yml down

      # Ensure containers come back up even if rsync fails
      trap 'echo "Starting Docker Compose stack..."; docker compose -f docker-compose-t2.yml up -d' EXIT

      rsync -avK --copy-unsafe-links --ignore-missing-args --delete --exclude-from="$EXCLUDES" "$BACKUP_SRC" "$BACKUP_DST"

      echo "Backup completed successfully. ($(date))"
      date -Is > "''${BACKUP_DST}.backup"
    '';
    serviceConfig = {
      Type = "oneshot";
      User = "root";
      StandardOutput = "journal";
      StandardError = "journal";
      RuntimeMaxSec = "2h";
      OnFailure = [ "notify-backup-failure.service" ];
    };
  };

  systemd.services.notify-backup-failure = {
    path = with pkgs; [
      curl
      hostname
    ];
    script = ''
      curl -fsS \
        -H "Title: docker-backup failed" \
        -d "Backup failed on $(hostname) at $(date -Is). Check journalctl -u docker-backup" \
        https://ntfy.sh/dragonlegion-be-status
    '';
    serviceConfig = {
      Type = "oneshot";
      User = "root";
    };
  };

  systemd.timers.docker-backup = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "*-*-* 05:00:00";
      Persistent = false;
      Unit = "docker-backup.service";
    };
  };

  # Set your time zone.
  time.timeZone = "Europe/Brussels";

  users.users.root.openssh.authorizedKeys.keys = [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOw3bIQ+Ss8sjcYU5QyADiVs+ymCcRw0/4mi/Yk3LGxI mustachio@andromeda.dragonlegion.be"
  ];

  # Define a user account. Don't forget to set a password with ‘passwd’.
  users.users.mustachio = {
    isNormalUser = true;
    extraGroups = [ "wheel" ]; # Enable ‘sudo’ for the user.
    packages = with pkgs; [
      nh
      git
      screen
    ];

    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOw3bIQ+Ss8sjcYU5QyADiVs+ymCcRw0/4mi/Yk3LGxI mustachio@andromeda.dragonlegion.be"
    ];

    shell = pkgs.zsh;
  };

  environment.systemPackages = with pkgs; [
    hdparm
    agenix.packages."${system}".default
  ];

  # Enable the OpenSSH daemon.
  services.openssh = {
    enable = true;
    settings.PasswordAuthentication = false;
    settings.KbdInteractiveAuthentication = false;
    settings.PermitRootLogin = "prohibit-password";
  };
  programs.ssh.startAgent = true;

  drlg.powerManagement = {
    enable = true;

    preventSleep = true;
    preventHddSpindown = true;
    disableUsbAutosuspend = true;

    disablePowertopAutoTune = true;
    disableTlp = true;
  };

  drlg.sshfs = {
    enable = true;
    identityFile = "${config.users.users.mustachio.home}/.ssh/id_ed25519";
    mounts = {
      "/mnt/backups" = {
        host = "192.168.1.112";
        user = "mustachio";
        path = "/Backups";
      };
      "/mnt/temp-qbit" = {
        host = "192.168.1.11";
        user = "mustachio";
        path = "/mnt/qbittorrent_downloads";
      };
    };
  };

  drlg.nfs = {
    enable = true;
    mounts = {
      "/mnt/synology" = {
        host = "192.168.1.112";
        path = "/volume1/media";
      };
    };
  };

  drlg.hardening = {
    enable = true;
    fwupdAutoUpdate = true;
  };

  # Headscale: self-hosted Tailscale coordination server. Listens on plain
  # HTTP; TLS is terminated by the traefik stack (headscale.dragonlegion.be,
  # Cloudflare DNS-01). Port 8081 is opened so the traefik container can
  # reach it via host.docker.internal — it is not forwarded on the router,
  # so it stays unreachable from outside the LAN. (8080 is traefik's own
  # published port, hence the offset.)
  services.headscale = {
    enable = true;
    address = "0.0.0.0";
    port = 8081;
    settings = {
      server_url = "https://headscale.dragonlegion.be";
      dns = {
        magic_dns = true;
        base_domain = "tailnet.dragonlegion.be";
        # Keep clients' own DNS (AdGuard at home, etc.) for now; revisit
        # when the split-DNS zone for tailnet-only services is set up.
        override_local_dns = false;
      };
      # Tag-based least-privilege ACL policy (switches Headscale from
      # default-allow-all to default-deny). Assign tags to existing nodes
      # after deploying with `headscale nodes tag`.
      policy = {
        mode = "file";
        path = pkgs.writeText "headscale-policy.hujson" ''
          {
            "tagOwners": {
              "tag:admin":  ["mustachio@"],
              "tag:client": ["mustachio@"],
              "tag:server": ["mustachio@"],
            },

            "acls": [
              // Admin devices (andromeda, tadpole) -> SSH and web/admin ports on servers
              {
                "action": "accept",
                "src": ["tag:admin"],
                "dst": [
                  "tag:server:22,80,443,8123",
                ],
              },

              // Admin devices -> each other (e.g. tadpole reaching llama-cpp on andromeda)
              {
                "action": "accept",
                "src": ["tag:admin"],
                "dst": [
                  "tag:admin:8080",
                ],
              },

              // Phones / lower-trust clients -> HTTPS services on servers only (no SSH)
              {
                "action": "accept",
                "src": ["tag:client"],
                "dst": [
                  "tag:server:443",
                ],
              },

              // Phones / lower-trust clients -> llama-cpp API/web UI on andromeda
              {
                "action": "accept",
                "src": ["tag:client"],
                "dst": [
                  "tag:admin:8080",
                ],
              },
            ],
          }
        '';
      };
    };
  };

  drlg.tailscale = {
    enable = true;
    authKeyFile = config.age.secrets.tailscale-authkey.path;
    serverUrl = "https://headscale.dragonlegion.be";
  };

  # Open ports in the firewall.
  networking.firewall = {
    enable = true;
    allowedTCPPorts = [
      80
      443
      8081 # headscale (traefik reaches it via host.docker.internal)
      8123 # Home assistant
    ];
  };

  # Enable OpenGL
  hardware.graphics = {
    enable = true;
  };

  # Load nvidia driver for Xorg and Wayland
  services.xserver.videoDrivers = [ "nvidia" ];

  hardware.nvidia = {
    modesetting.enable = true;
    powerManagement.enable = false;
    powerManagement.finegrained = false;
    open = false;
    nvidiaSettings = false;
    package = config.boot.kernelPackages.nvidiaPackages.legacy_580;
  };

  security.pki.caCertificateBlacklist = [
    # CVE-2026-111943
    "Comodo AAA Services root"
  ];

  # Copy the NixOS configuration file and link it from the resulting system
  # (/run/current-system/configuration.nix). This is useful in case you
  # accidentally delete configuration.nix.
  # system.copySystemConfiguration = true;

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
