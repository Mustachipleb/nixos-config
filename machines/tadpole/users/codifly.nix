{ ... }:

{
  home.username = "codifly";
  home.homeDirectory = "/Users/codifly";

  drlg.shell = {
    enable = true;
    rebuildCommand = "sudo darwin-rebuild switch --flake ~/repos/personal/nixos-config#tadpole";
  };

  drlg.git = {
    enable = true;
    userEmail = "nicolas.van.damme@codifly.be";
  };

  drlg.librewolf = {
    enable = true;
  };

  home.stateVersion = "26.11";
}
