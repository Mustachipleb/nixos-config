{
  config,
  lib,
  ...
}:
let
  cfg = config.drlg.tailscale;
in
{
  options.drlg.tailscale = {
    enable = lib.mkEnableOption "Tailscale VPN connectivity";

    authKeyFile = lib.mkOption {
      type = lib.types.path;
      description = ''
        Path to a file containing the Tailscale auth key used to
        authenticate this node when it joins the tailnet. Typically an
        agenix secret (`config.age.secrets.<name>.path`). Required when
        enabling Tailscale.
      '';
    };

    serverUrl = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = ''
        URL of the coordination server nodes register with, e.g.
        `https://headscale.dragonlegion.be` for a self-hosted headscale.
        Passed to `tailscale up` as `--login-server`. When null, nodes
        join Tailscale's managed coordination service. Changing this
        later requires re-running `tailscale up` (a reboot does it) to
        migrate the node to the new server.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    services.tailscale = {
      enable = true;
      inherit (cfg) authKeyFile;
      extraUpFlags = lib.mkIf (cfg.serverUrl != null) [
        "--login-server=${cfg.serverUrl}"
      ];
    };

    # The firewall must not filter tailnet traffic.
    networking.firewall.trustedInterfaces = [ "tailscale0" ];
  };
}
