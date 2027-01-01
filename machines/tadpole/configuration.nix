{ pkgs, ... }:

{
  nixpkgs.hostPlatform = "aarch64-darwin";
  nixpkgs.config.allowUnfree = true;

  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

  networking.hostName = "tadpole";
  networking.localHostName = "tadpole";

  programs.zsh.enable = true;

  # Apps from nixpkgs are linked into /Applications/Nix Apps.
  environment.systemPackages = [ pkgs.iterm2 ];

  # System-wide fonts (available to both users), installed to
  # /Library/Fonts/Nix Fonts.
  fonts.packages = [
    pkgs.fira-code
    pkgs.meslo-lgs-nf
  ];

  # Primary profile is codifly for now; switch to mustachio when codifly is
  # no longer the active development profile.
  system.primaryUser = "codifly";

  users.users.codifly.home = "/Users/codifly";
  users.users.mustachio.home = "/Users/mustachio";

  # Used for backwards compatibility, please read the changelog before changing.
  # $ darwin-rebuild changelog
  system.stateVersion = 7;
}
