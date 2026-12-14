{
  inputs,
  secrets,
  ...
}:
{
  flake.homeModules.base =
    {
      pkgs,
      ...
    }:
    {
      home = {
        username = secrets.base.username;
        homeDirectory = "/home/${secrets.base.username}";
      };

      xdg.enable = true;
    };

  flake.nixosModules.base =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      imports = [
        inputs.nix-monitored.nixosModules.default
      ];

      nix = {
        package = lib.mkDefault pkgs.nixVersions.stable;
        extraOptions = ''
          experimental-features = nix-command flakes
        '';
        monitored = {
          enable = true;
          notify = false;
        };
        gc = {
          automatic = true;
          dates = "weekly";
          options = "--delete-older-than +5";
        };
        settings = {
          auto-optimise-store = true;
          trusted-users = [
            secrets.base.username
          ];
          extra-substituters = [
            "https://cache.numtide.com"
            "https://kibadda.cachix.org"
          ];
          extra-trusted-public-keys = [
            "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
            "kibadda.cachix.org-1:5Hlak2ZLPMRbEbFvPbyuVhBeYdbTTayTrYuuaLLUl/g="
          ];
        };
      };

      nixpkgs = {
        overlays = [
          inputs.llm-agents.overlays.shared-nixpkgs
          inputs.nur.overlays.default
          inputs.work.overlays.default
          (_final: prev: {
            unstable = import inputs.nixpkgs-unstable {
              inherit (prev.stdenv.hostPlatform) system;
              inherit (prev) config;
            };
          })
          # Workaround: nixos-26.11 ships openexr 3.5.4 whose pyproject.toml pins
          # build==1.6.1 / scikit-build-core==1.1.1 while nixpkgs has 1.5.1 / 1.0.2,
          # so `nixos-rebuild` fails building python3.14-openexr (pulled in via
          # immich-ml -> pillow-jxl-plugin check inputs). Upstream fixed this by
          # dropping the pins; drop this overlay once nixos-26.11 has the fix.
          # https://github.com/NixOS/nixpkgs/blob/master/pkgs/development/python-modules/openexr/default.nix
          (_final: prev: {
            pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
              (
                _pyfinal: pyprev:
                prev.lib.optionalAttrs (pyprev ? openexr) {
                  openexr = pyprev.openexr.overridePythonAttrs (_: {
                    postPatch = ''
                      sed -i 's/==[^"]*"/"/g' pyproject.toml
                    '';
                  });
                }
              )
            ];
          })
        ];
        config = {
          allowUnsupportedSystem = true;
          allowUnfree = true;
        };
      };

      time.timeZone = "Europe/Berlin";

      i18n = {
        defaultLocale = "en_US.UTF-8";
        extraLocaleSettings = {
          LC_TIME = "de_DE.UTF-8";
          LC_MONETARY = "de_DE.UTF-8";
        };
      };

      console = {
        font = "Lat2-Terminus16";
        keyMap = "de";
      };

      users.users.${secrets.base.username} = {
        isNormalUser = true;
        extraGroups = [ "wheel" ];
        hashedPassword = "$6$t2GM2AFGTwx5HL1S$NuDSMSjd93Cm6Ud3uBMtaGVvFGdnJzgVlPOXYRWEras8eqeYhuSPuLA.lfBBFgWpTLEBOVlf2VlKoJqPvGZbC1";
        openssh.authorizedKeys.keys = secrets.base.sshAuthorizedKeys;
      };

      services.openssh = {
        enable = true;
        ports = [ secrets.home.sshPort ];
        settings = {
          StreamLocalBindUnlink = false;
          PermitRootLogin = "no";
          PasswordAuthentication = false;
        };
      };

      networking.firewall.enable = true;

      security = {
        polkit.enable = true;
        sudo.execWheelOnly = true;
      };

      environment.systemPackages = with pkgs; [
        git
        fzf
        jq
        ripgrep
        unzip
        bat
        btop
        zstd
        dig
      ];
    };
}
