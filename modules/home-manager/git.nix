{
  config,
  lib,
  ...
}:
let
  cfg = config.drlg.git;
in
{
  options.drlg.git = {
    enable = lib.mkEnableOption "shared git configuration";
    enableGithub = lib.mkEnableOption "enable github integration";

    userName = lib.mkOption {
      type = lib.types.str;
      default = "Nicolas Van Damme";
      description = "Git user name.";
    };

    userEmail = lib.mkOption {
      type = lib.types.str;
      default = "mustachio@dragonlegion.be";
      description = "Git user email.";
    };
  };

  config = lib.mkIf cfg.enable {
    programs.git = {
      enable = true;
      settings = {
        user.name = cfg.userName;
        user.email = cfg.userEmail;
      };
    };

    programs.gh = lib.mkIf cfg.enableGithub {
      enable = true;
      gitCredentialHelper = {
        enable = true;
      };
    };
  };
}
