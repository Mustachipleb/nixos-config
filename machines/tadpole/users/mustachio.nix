{ ... }:

{
  home.username = "mustachio";
  home.homeDirectory = "/Users/mustachio";

  drlg.shell = {
    enable = true;
    rebuildCommand = "sudo darwin-rebuild switch --flake ~/repos/personal/nixos-config#tadpole";
  };

  drlg.git = {
    enable = true;
  };

  drlg.librewolf = {
    enable = true;
  };

  home.stateVersion = "26.11";
}
