{ config, ... }:

let
  extension-config-path = "${config.home.homeDirectory}/.librewolf/extension-configs";
in
{
  age.secrets = {
    "ublock.config.txt" = {
      file = ./ublock.config.age;
      path = "${extension-config-path}/ublock.config.txt";
    };
    "enhancer-for-youtube.config.txt" = {
      file = ./enhancer-for-youtube.config.age;
      path = "${extension-config-path}/enhancer-for-youtube.config.txt";
    };
    "dearrow.config.json" = {
      file = ./dearrow.config.age;
      path = "${extension-config-path}/dearrow.config.json";
    };
    "sponsorblock.config.json" = {
      file = ./sponsorblock.config.age;
      path = "${extension-config-path}/sponsorblock.config.json";
    };
  };
}
