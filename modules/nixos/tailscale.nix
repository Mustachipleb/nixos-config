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
  };

  config = lib.mkIf cfg.enable {
    services.tailscale = {
      enable = true;
      inherit (cfg) authKeyFile;
    };

    # The firewall must not filter tailnet traffic.
    networking.firewall.trustedInterfaces = [ "tailscale0" ];
  };
}
