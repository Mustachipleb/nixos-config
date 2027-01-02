{
  ...
}:

{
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

    rules."allow-tailscaled" = {
      name = "allow-tailscaled";
      description = "Allow the Tailscale daemon to reach its control plane and peers.";
      enabled = true;
      action = "allow";
      duration = "always";
      precedence = true;
      nolog = true;
      operator = {
        type = "regexp";
        operand = "process.path";
        data = "^/nix/store/[a-z0-9]+-tailscale-[^/]+/bin/\\.?tailscaled(-wrapped)?$";
        sensitive = true;
      };
    };

    rules."allow-git-remote-http" = {
      name = "allow-git-remote-http";
      description = "Allow git HTTP(S) remote helpers.";
      enabled = true;
      action = "allow";
      duration = "always";
      precedence = true;
      nolog = true;
      operator = {
        type = "regexp";
        operand = "process.path";
        data = "^/nix/store/[a-z0-9]+-git-[^/]+/libexec/git-core/git-remote-https?$";
        sensitive = true;
      };
    };

    rules."allow-webstorm" = {
      name = "allow-webstorm";
      description = "Allow WebStorm and its JCEF browser process.";
      enabled = true;
      action = "allow";
      duration = "always";
      precedence = true;
      nolog = true;
      operator = {
        type = "regexp";
        operand = "process.path";
        data = "^/nix/store/[a-z0-9]+-webstorm-with-plugins-[^/]+/webstorm/(bin/\\.webstorm-wrapped|plugins/jcef-plugin/jcef/cef_server)$";
        sensitive = true;
      };
    };

    rules."allow-opencode" = {
      name = "allow-opencode";
      description = "Allow OpenCode CLI/desktop and the Rune OpenCode CLI.";
      enabled = true;
      action = "allow";
      duration = "always";
      precedence = true;
      nolog = true;
      operator = {
        type = "regexp";
        operand = "process.path";
        data = "^/(nix/store/[a-z0-9]+-opencode(-desktop)?-[^/]+/bin/\\.?opencode(-desktop)?(-wrapped)?|home/mustachio/\\.local/share/rune-opencode\\.stable/cli/[^/]+/opencode-cli)$";
        sensitive = true;
      };
    };

    rules."allow-spotify" = {
      name = "allow-spotify";
      description = "Allow Spotify/Spicetify network access.";
      enabled = true;
      action = "allow";
      duration = "always";
      precedence = true;
      nolog = true;
      operator = {
        type = "regexp";
        operand = "process.path";
        data = "^/nix/store/[a-z0-9]+-(spicetify|spotify)[^/]*/share/spotify/\\.spotify-wrapped$";
        sensitive = true;
      };
    };

    rules."allow-webkit" = {
      name = "allow-webkit";
      description = "Allow WebKitGTK's network process (Epiphany and WebKit apps).";
      enabled = true;
      action = "allow";
      duration = "always";
      precedence = true;
      nolog = true;
      operator = {
        type = "regexp";
        operand = "process.path";
        data = "^/nix/store/[a-z0-9]+-webkitgtk-[^/]+/libexec/webkitgtk-[^/]+/WebKitNetworkProcess$";
        sensitive = true;
      };
    };

    rules."allow-loopback-v4" = {
      name = "allow-loopback-v4";
      description = "Allow IPv4 loopback connections (local services).";
      enabled = true;
      action = "allow";
      duration = "always";
      nolog = true;
      operator = {
        type = "simple";
        operand = "dest.ip";
        data = "127.0.0.1";
        sensitive = false;
      };
    };

    rules."allow-loopback-v6" = {
      name = "allow-loopback-v6";
      description = "Allow IPv6 loopback connections (local services).";
      enabled = true;
      action = "allow";
      duration = "always";
      nolog = true;
      operator = {
        type = "simple";
        operand = "dest.ip";
        data = "::1";
        sensitive = false;
      };
    };

    rules."allow-ntp" = {
      name = "allow-ntp";
      description = "Allow NTP time synchronization (UDP port 123).";
      enabled = true;
      action = "allow";
      duration = "always";
      nolog = true;
      operator = {
        type = "simple";
        operand = "dest.port";
        data = "123";
        sensitive = false;
      };
    };

    rules."allow-dns" = {
      name = "allow-dns";
      description = "Allow DNS queries to any destination (port 53).";
      enabled = true;
      action = "allow";
      duration = "always";
      nolog = true;
      operator = {
        type = "simple";
        operand = "dest.port";
        data = "53";
        sensitive = false;
      };
    };

    rules."allow-dhcp-client" = {
      name = "allow-dhcp-client";
      description = "Allow DHCP client requests (UDP port 67).";
      enabled = true;
      action = "allow";
      duration = "always";
      nolog = true;
      operator = {
        type = "simple";
        operand = "dest.port";
        data = "67";
        sensitive = false;
      };
    };

    rules."allow-dhcp-server" = {
      name = "allow-dhcp-server";
      description = "Allow DHCP server replies (UDP port 68).";
      enabled = true;
      action = "allow";
      duration = "always";
      nolog = true;
      operator = {
        type = "simple";
        operand = "dest.port";
        data = "68";
        sensitive = false;
      };
    };

    rules."allow-avahi" = {
      name = "allow-avahi";
      description = "Allow Avahi mDNS/DNS-SD discovery traffic.";
      enabled = true;
      action = "allow";
      duration = "always";
      nolog = true;
      operator = {
        type = "regexp";
        operand = "process.path";
        data = "^/nix/store/[a-z0-9]+-avahi-[^/]+/bin/avahi-daemon$";
        sensitive = true;
      };
    };

    rules."allow-nix-cache" = {
      name = "allow-nix-cache";
      description = "Allow nix and nix-daemon to fetch from nixos.org binary caches.";
      enabled = true;
      action = "allow";
      duration = "always";
      nolog = true;
      operator = {
        type = "list";
        operand = "list";
        sensitive = false;
        list = [
          {
            type = "regexp";
            operand = "process.path";
            data = "^/nix/store/[a-z0-9]+-nix-[^/]+/bin/(nix|nix-daemon)$";
            sensitive = true;
          }
          {
            type = "regexp";
            operand = "dest.host";
            data = "(^|\\.)nixos\\.org$";
            sensitive = false;
          }
          {
            type = "simple";
            operand = "dest.port";
            data = "443";
            sensitive = false;
          }
        ];
      };
    };

    rules."allow-fwupd" = {
      name = "allow-fwupd";
      description = "Allow fwupd to fetch metadata and firmware from fwupd.org.";
      enabled = true;
      action = "allow";
      duration = "always";
      nolog = true;
      operator = {
        type = "list";
        operand = "list";
        sensitive = false;
        list = [
          {
            type = "regexp";
            operand = "process.path";
            data = "^/nix/store/[a-z0-9]+-fwupd-[^/]+/(bin|libexec/fwupd)/\\.?(fwupd(mgr|tool)?)(-wrapped)?$";
            sensitive = true;
          }
          {
            type = "regexp";
            operand = "dest.host";
            data = "(^|\\.)fwupd\\.org$";
            sensitive = false;
          }
          {
            type = "simple";
            operand = "dest.port";
            data = "443";
            sensitive = false;
          }
        ];
      };
    };

    rules."deny-cups-browsed" = {
      name = "deny-cups-browsed";
      description = "Block cups-browsed multicast printer discovery traffic.";
      enabled = true;
      action = "deny";
      duration = "always";
      nolog = true;
      operator = {
        type = "regexp";
        operand = "process.path";
        data = "^/nix/store/[a-z0-9]+-cups-browsed-[^/]+/bin/cups-browsed$";
        sensitive = true;
      };
    };
  };
}
