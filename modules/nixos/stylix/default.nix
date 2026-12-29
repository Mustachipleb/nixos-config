{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.drlg.stylix;
in
{
  options.drlg.stylix = {
    enable = lib.mkEnableOption "Enable stylix";
    autoEnable = lib.mkEnableOption "Automatically enable stylix integrations with applications";
  };

  config = lib.mkIf cfg.enable {
    stylix = {
      enable = true;
      autoEnable = cfg.autoEnable;
      polarity = "dark";
      base16Scheme = ./base16-monokai.yaml;
      # stylix auto-detects the DE and picks platform "gnome" here, but
      # only "qtct" is supported by the stylix qt target, and stylix's
      # resulting `qt.platformTheme = "gnome"` is deprecated in nixpkgs
      # (use adwaita). Force the supported path (kvantum styling).
      targets.qt.platform = lib.mkForce "qtct";
      fonts = {
        monospace = {
          package = pkgs.fira-code;
          name = "Fira Code";
        };
      };
    };
  };
}
