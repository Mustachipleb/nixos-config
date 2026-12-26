{
  config,
  lib,
  pkgs,
  sandboxOpencodeVm,
  ...
}:

let
  sandboxUser = "sandbox";
  sandboxGroup = "sandbox";
  sandboxHome = "/var/lib/sandbox";
  inboxDir = "${sandboxHome}/inbox";
  stateDir = "${sandboxHome}/state";
  tmpDir = "${sandboxHome}/tmp";

  egressRules = pkgs.writeText "sandbox-egress.nft" ''
    table inet sandbox_egress {
      chain output {
        type filter hook output priority filter; policy accept;

        meta skuid ${sandboxUser} meta nfproto ipv6 drop
        meta skuid ${sandboxUser} ct state established,related accept

        # The only host service reachable from the sandbox: llama.cpp.
        meta skuid ${sandboxUser} ip daddr 127.0.0.1 tcp dport 8080 accept

        # No host loopback, LAN, link-local, CGNAT, or multicast traffic.
        meta skuid ${sandboxUser} ip daddr { 0.0.0.0/8, 10.0.0.0/8, 100.64.0.0/10, 127.0.0.0/8, 169.254.0.0/16, 172.16.0.0/12, 192.168.0.0/16, 224.0.0.0/4, 240.0.0.0/4 } drop
      }
    }
  '';
in
{
  users.groups.${sandboxGroup} = { };

  users.users.${sandboxUser} = {
    isSystemUser = true;
    group = sandboxGroup;
    home = sandboxHome;
    createHome = false;
    description = "OpenCode sandbox VM";
    extraGroups = [ "kvm" ];
  };

  # The human side needs access to the git inbox only.
  users.users.mustachio.extraGroups = [ sandboxGroup ];

  systemd.tmpfiles.rules = [
    "d ${sandboxHome} 0750 ${sandboxUser} ${sandboxGroup} -"
    "d ${inboxDir} 2770 mustachio ${sandboxGroup} -"
    "d ${stateDir} 0750 ${sandboxUser} ${sandboxGroup} -"
    "d ${tmpDir} 0750 ${sandboxUser} ${sandboxGroup} -"
  ];

  # Ensure files and directories created in the inbox by either side inherit
  # group-write access (the bare repo is shared between mustachio and sandbox).
  systemd.services.sandbox-inbox-acl = {
    description = "Set shared ACL on the OpenCode sandbox git inbox";
    wantedBy = [ "multi-user.target" ];
    after = [ "systemd-tmpfiles-setup.service" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${pkgs.acl}/bin/setfacl -m g:${sandboxGroup}:rwx -m d:g:${sandboxGroup}:rwx ${inboxDir}";
    };
  };

  # Egress policy for the dedicated QEMU uid:
  #   - public internet is allowed;
  #   - host loopback, LAN, link-local, CGNAT, and multicast are blocked;
  #   - the sole exception is host llama.cpp at 127.0.0.1:8080;
  #   - IPv6 from the sandbox is dropped entirely.
  systemd.services.sandbox-egress = {
    description = "Egress firewall for the OpenCode sandbox VM";
    wantedBy = [ "multi-user.target" ];
    before = [ "sandbox-opencode-vm.service" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStartPre = "-${pkgs.nftables}/bin/nft delete table inet sandbox_egress";
      ExecStart = "${pkgs.nftables}/bin/nft -f ${egressRules}";
    };
  };

  systemd.services.sandbox-opencode-vm = {
    description = "OpenCode sandbox VM";
    wants = [
      "sandbox-egress.service"
      "sandbox-inbox-acl.service"
    ];
    after = [
      "sandbox-egress.service"
      "sandbox-inbox-acl.service"
    ];
    serviceConfig = {
      User = sandboxUser;
      Group = sandboxGroup;
      SupplementaryGroups = [ "kvm" ];
      WorkingDirectory = stateDir;
      Environment = [
        "HOME=${sandboxHome}"
        "NIX_DISK_IMAGE=${stateDir}/opencode-sandbox.qcow2"
        "TMPDIR=${tmpDir}"
        "USE_TMPDIR=1"
      ];
      ExecStart = "${sandboxOpencodeVm}/bin/run-opencode-sandbox-vm";
      Restart = "on-failure";
      RestartSec = 5;
      StandardInput = "null";
      StandardOutput = "journal";
      StandardError = "journal";
    };
  };
}
