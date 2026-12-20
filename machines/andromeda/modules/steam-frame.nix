# Steam Frame PC-VR streaming (wireless dongle) — standalone NixOS module.
# Live-verified 2026-12-08: kernel 7.3.7, SteamVR beta, dongle 28de:2432.
#
# Usage: copy next to configuration.nix and add to imports.
# BEFORE BUILDING: set regdom below to YOUR country code (required — the
# dongle cannot work with the kernel's default 00/DFS-UNSET domain, and
# nothing sets one for you).
{
  pkgs,
  lib,
  ...
}:
let
  regdom = "BE";
in
{
  # Ships the signed regulatory.db the kernel needs for real regdoms.
  hardware.wirelessRegulatoryDatabase = lib.mkDefault true;
  # Applies the regdom when cfg80211 loads (i.e. at boot).
  boot.kernelParams = lib.mkAfter [ "cfg80211.ieee80211_regdom=${regdom}" ];

  # Steam Link/Remote Play + VR streaming ports.
  networking.firewall.allowedTCPPorts = [
    27036
    27037
  ];
  networking.firewall.allowedUDPPorts = [
    27031
    27036
    10400
    10401
  ];

  # iw: regdom checks + dongle link tuning (also used by Valve's
  # frame-dongle-troubleshoot.sh preflight script).
  environment.systemPackages = [ pkgs.iw ];

  # Dongle power save hurts streaming stability and resets every boot;
  # re-apply on every plug. Matched by driver so port changes don't matter.
  services.udev.extraRules = ''
    ACTION=="add", SUBSYSTEM=="net", ENV{ID_NET_DRIVER}=="rtw89_8852cu", RUN+="${pkgs.iw}/bin/iw dev %k set power_save off"
  '';

  # NOT included but required — do these once:
  #  1. `nmcli radio wifi on`          (a disabled radio rfkill-blocks the dongle too)
  #  2. SteamVR on the BETA channel    (stable vrserver has no dongle support)
  #  3. Launch Steam with: QT_QPA_PLATFORM=xcb steam -pipewire -vrlinkforceenable
  #     (see steam-vr.sh) — without -vrlinkforceenable the Frame gets 2D-only streaming
  #  4. Keep the dongle NM-managed: Steam creates its own hotspot profile
  #     ("Steam Frame Wireless Adapter", SSID frame_XXXXXXXX) through NetworkManager.
  #     Do NOT mark the interface unmanaged — the AP will never come up.
  #  5. Pair on the Frame (Settings > Remote Play), then Streaming Status >
  #     host > Advanced > "Stream VR Without Game".
}
