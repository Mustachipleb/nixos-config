{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.drlg.hardening;
in
{
  options.drlg.hardening = {
    enable = lib.mkEnableOption "Kernel hardening sysctls";

    fwupdAutoUpdate = lib.mkEnableOption "Periodic firmware updates via fwupd";

    fwupdOnCalendar = lib.mkOption {
      type = lib.types.str;
      default = "Mon *-*-* 04:00:00";
      example = "04:00";
      description = "Systemd calendar expression for when the firmware update check runs.";
    };
  };

  config = lib.mkMerge [
    (lib.mkIf cfg.enable {
      boot.kernel.sysctl = {
        # Hide kernel symbol addresses from unprivileged readers.
        "kernel.kptr_restrict" = 2;
        # Only privileged processes may read the kernel log.
        "kernel.dmesg_restrict" = 1;
        # Processes may only ptrace their own descendants.
        "kernel.yama.ptrace_scope" = 1;
        # Harden the BPF JIT against code-reuse attacks.
        "net.core.bpf_jit_harden" = 2;
        # Drop packets whose source address is not routable back via the
        # interface they arrived on (source spoofing).
        "net.ipv4.conf.all.rp_filter" = 1;
        # Ignore ICMP redirect messages (a LAN man-in-the-middle vector)
        # and do not send them ourselves.
        "net.ipv4.conf.all.accept_redirects" = 0;
        "net.ipv4.conf.all.send_redirects" = 0;
        # Ignore IP source-routed packets.
        "net.ipv4.conf.all.accept_source_route" = 0;
        "net.ipv6.conf.all.accept_redirects" = 0;
        "net.ipv6.conf.all.accept_source_route" = 0;
      };
    })

    (lib.mkIf cfg.fwupdAutoUpdate {
      services.fwupd.enable = true;

      environment.systemPackages = [ pkgs.fwupd ];

      systemd.services.fwupd-auto-update = {
        description = "Refresh firmware metadata and install available updates";
        after = [ "network-online.target" ];
        wants = [ "network-online.target" ];
        serviceConfig.Type = "oneshot";
        path = [ pkgs.fwupd ];
        script = ''
          fwupdmgr refresh --force
          fwupdmgr update --assume-yes
        '';
      };

      systemd.timers.fwupd-auto-update = {
        description = "Timer for fwupd-auto-update.service";
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnCalendar = cfg.fwupdOnCalendar;
          Persistent = true;
          RandomizedDelaySec = "30min";
        };
      };
    })
  ];
}
