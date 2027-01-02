{ lib, ... }:

{
  # Boot-menu specialisation that runs andromeda as a headless host for
  # llama-cpp and tailscale. It inherits the full parent configuration and
  # force-disables desktop, gaming and other user-facing services, so the
  # base closure is still present in the store but none of it starts.
  specialisation.headless = {
    inheritParentConfig = true;
    configuration = {
      systemd.defaultUnit = lib.mkForce "multi-user.target";

      # No display manager / desktop.
      services.xserver.enable = lib.mkForce false;
      services.displayManager.gdm.enable = lib.mkForce false;
      services.desktopManager.gnome.enable = lib.mkForce false;

      # No gaming / desktop session services.
      programs.steam.enable = lib.mkForce false;
      programs.gamemode.enable = lib.mkForce false;
      services.pipewire.enable = lib.mkForce false;
      services.printing.enable = lib.mkForce false;
      services.opensnitch.enable = lib.mkForce false;
      virtualisation.docker.enable = lib.mkForce false;
      programs.coolercontrol.enable = lib.mkForce false;
      services.hardware.openrgb.enable = lib.mkForce false;
      drlg.hardening.fwupdAutoUpdate = lib.mkForce false;

      # Not needed for a llama-cpp/tailscale-only boot.
      systemd.services.sandbox-egress.enable = lib.mkForce false;
      systemd.services.sandbox-opencode-vm.enable = lib.mkForce false;
      systemd.services.applyUserMonitorSettings.enable = lib.mkForce false;
      networking.networkmanager.plugins = lib.mkForce [ ];
      networking.firewall.allowedTCPPorts = lib.mkForce [ ];
      networking.firewall.allowedUDPPorts = lib.mkForce [ ];
    };
  };
}
