{
  stylix = import ./stylix;
  powerManagement = import ./powermgmt.nix;
  sshfs = import ./sshfs.nix;
  nfs = import ./nfs.nix;
  hardening = import ./hardening.nix;
  llama-cpp = import ./llama-cpp.nix;
  tailscale = import ./tailscale.nix;
}
