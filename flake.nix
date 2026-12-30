{
  description = "Root of configuration";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";
    nixpkgs-master.url = "github:NixOS/nixpkgs/master";
    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-jetbrains-plugins = {
      url = "github:nix-community/nix-jetbrains-plugins";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    agenix = {
      url = "github:ryantm/agenix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    spicetify-nix = {
      url = "github:Gerg-L/spicetify-nix";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    stylix = {
      url = "github:nix-community/stylix/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs@{
      self,
      nixpkgs,
      nixpkgs-unstable,
      nixpkgs-master,
      home-manager,
      nix-jetbrains-plugins,
      agenix,
      spicetify-nix,
      stylix,
      ...
    }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      unstablePkgs = import nixpkgs-unstable {
        inherit system;
        config.allowUnfree = true;
      };
      masterPkgs = import nixpkgs-master {
        inherit system;
        config.allowUnfree = true;
      };
      revision =
        if self ? shortRev then
          self.shortRev
        else if self ? dirtyShortRev then
          self.dirtyShortRev
        else if self ? lastModified then
          toString self.lastModified
        else
          "unknown";

      baseSpecialArgs = {
        inherit
          agenix
          nix-jetbrains-plugins
          spicetify-nix
          system
          ;
        nixpkgs-unstable = unstablePkgs;
        nixpkgs-master = masterPkgs;
      };

      revisionModule = {
        system.configurationRevision = revision;
        system.nixos.label = revision;
      };

      mkHomeManagerModule =
        {
          users,
          sharedModules ? [ ],
          backupFileExtension ? null,
        }:
        {
          home-manager.useGlobalPkgs = true;
          home-manager.useUserPackages = true;
          home-manager.sharedModules = sharedModules;
          home-manager.users = users;
          home-manager.extraSpecialArgs = baseSpecialArgs;
          home-manager.backupFileExtension = nixpkgs.lib.mkIf (
            backupFileExtension != null
          ) backupFileExtension;
        };

      mkHost =
        {
          modules,
          specialArgs ? { },
        }:
        nixpkgs.lib.nixosSystem {
          inherit system;
          specialArgs = baseSpecialArgs // specialArgs;
          modules = [ revisionModule ] ++ modules;
        };

      sandboxOpencode = mkHost {
        modules = [ ./sandboxes/opencode/configuration.nix ];
      };

      # Per-host module lists. Shared by `nixosConfigurations` (nixos-rebuild /
      # nh) and the colmena hive below so the two deployment paths can never
      # drift apart.
      hosts = {
        andromeda = {
          specialArgs = {
            sandboxOpencodeVm = sandboxOpencode.config.system.build.vm;
          };
          modules = [
            stylix.nixosModules.stylix
            self.nixosModules.stylix
            self.nixosModules.hardening
            self.nixosModules.llama-cpp
            agenix.nixosModules.default
            ./machines/andromeda/configuration.nix
            ./sandboxes/opencode/host.nix
            {
              environment.systemPackages = [
                agenix.packages.${system}.default
                pkgs.colmena
              ];
            }
            home-manager.nixosModules.home-manager
            (mkHomeManagerModule {
              users.mustachio = import ./machines/andromeda/users/mustachio.nix;
              sharedModules = [
                agenix.homeManagerModules.default
                self.homeManagerModules.shell
                self.homeManagerModules.git
                self.homeManagerModules.jetbrains
                self.homeManagerModules.stylix
              ];
              backupFileExtension = "hm-backup";
            })
          ];
        };

        circinus = {
          modules = [
            ./machines/circinus/configuration.nix
            self.nixosModules.powerManagement
            self.nixosModules.hardening
            home-manager.nixosModules.home-manager
            (mkHomeManagerModule {
              users.mustachio = import ./machines/circinus/users/mustachio.nix;
              sharedModules = [
                self.homeManagerModules.shell
                self.homeManagerModules.git
              ];
              backupFileExtension = "hm-backup";
            })
          ];
        };

        triangulum = {
          modules = [
            agenix.nixosModules.default
            ./machines/triangulum/configuration.nix
            {
              environment.systemPackages = [ agenix.packages.${system}.default ];
            }
            home-manager.nixosModules.home-manager
            (mkHomeManagerModule { users = { }; })
          ];
        };

        condor = {
          specialArgs = {
            inherit agenix system;
          };
          modules = [
            ./machines/condor/configuration.nix
            self.nixosModules.powerManagement
            self.nixosModules.hardening
            self.nixosModules.sshfs
            self.nixosModules.nfs
            agenix.nixosModules.default
            home-manager.nixosModules.home-manager
            (mkHomeManagerModule {
              users.mustachio = import ./machines/condor/users/mustachio.nix;
              sharedModules = [
                agenix.homeManagerModules.default
                self.homeManagerModules.shell
                self.homeManagerModules.git
              ];
              backupFileExtension = "hm-backup";
            })
          ];
        };
      };

      # Triangulum is intentionally excluded from Colmena until it is rebuilt
      # and provisioned with root SSH access.
      colmenaHosts = removeAttrs hosts [ "triangulum" ];

      # SSH target for each deployable host. LAN addresses for now; MagicDNS
      # (Phase 2) will make the hostnames resolve too.
      hostTargets = {
        andromeda = "localhost";
        circinus = "192.168.1.12";
        condor = "192.168.1.20";
      };
    in
    {
      nixosModules = import ./modules/nixos;
      homeManagerModules = import ./modules/home-manager;

      formatter.${system} = pkgs.nixfmt-tree;

      nixosConfigurations = (nixpkgs.lib.mapAttrs (_name: host: mkHost host) hosts) // {
        opencode-sandbox = sandboxOpencode;
      };

      # Colmena hive for `colmena build` / `colmena apply`, run from andromeda.
      # Each node reuses the exact module list and specialArgs from `hosts`
      # above, so the hive and nixosConfigurations can never drift. Deployment
      # is over SSH as root.
      colmenaHive = pkgs.colmena.makeHive (
        {
          meta = {
            nixpkgs = import nixpkgs {
              inherit system;
              config.allowUnfree = true;
            };
            specialArgs = baseSpecialArgs;
            nodeSpecialArgs = nixpkgs.lib.mapAttrs (_name: host: host.specialArgs or { }) colmenaHosts;
          };

          defaults = {
            deployment.targetUser = "root";
          };
        }
        // nixpkgs.lib.mapAttrs (name: host: {
          imports = [ revisionModule ] ++ host.modules;
          deployment.targetHost = hostTargets.${name};
        }) colmenaHosts
      );

      checks.${system} = {
        formatting =
          pkgs.runCommand "formatting-check"
            {
              nativeBuildInputs = [ self.formatter.${system} ];
            }
            ''
              export HOME="$TMPDIR"
              cp -r ${./.} source
              chmod -R u+w source
              cd source

              treefmt --ci --tree-root "$PWD" .

              touch "$out"
            '';
        andromeda-build = self.nixosConfigurations.andromeda.config.system.build.toplevel;
        circinus-build = self.nixosConfigurations.circinus.config.system.build.toplevel;
        triangulum-build = self.nixosConfigurations.triangulum.config.system.build.toplevel;
        condor-build = self.nixosConfigurations.condor.config.system.build.toplevel;
      };
    };
}
