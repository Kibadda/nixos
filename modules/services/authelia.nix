{
  lib,
  secrets,
  ...
}:
{
  flake.nixosModules.authelia =
    {
      config,
      pkgs,
      ...
    }:
    {
      kibadda.services.authelia = {
        description = "SSO";
        subdomain = "sso";
        port = 9091;
        open = true;
        auth = "none";
        section = "Apps";
      };

      # https://github.com/bjackman/boxen/blob/master/nixos_modules/iap.nix
      services.authelia.instances.main = {
        enable = true;

        secrets = {
          jwtSecretFile = "/etc/authelia/jwtSecret";
          storageEncryptionKeyFile = "/etc/authelia/storageEncryptionKey";
          sessionSecretFile = "/etc/authelia/sessionSecret";
          oidcHmacSecretFile = "/etc/authelia/oidcHmacSecret";
          oidcIssuerPrivateKeyFile = "/etc/authelia/oidcIssuerPrivateKey";
        };

        settings = {
          authentication_backend = {
            password_reset.disable = true;
            file.path = "/etc/authelia/users.yml";
          };

          storage.local.path = "/var/lib/authelia-main/db.sqlite3";

          access_control = {
            default_policy = "deny";
            rules = lib.concatMap (
              service:
              lib.optional (service.auth != "none") {
                domain = [ service.hostname ];
                policy = if service.auth == "oidc" then "bypass" else service.policy;
              }
            ) (builtins.attrValues config.kibadda.services);
          };

          session = {
            name = "session";
            cookies = [
              {
                domain = secrets.pi.domain;
                authelia_url = config.kibadda.services.authelia.url;
              }
            ];
          };

          notifier.filesystem.filename = "/var/lib/authelia-main/notifications.txt";

          identity_providers.oidc = {
            clients = lib.concatMap (
              service:
              lib.optional (service.auth == "oidc") {
                client_id = service.name;
                client_secret = secrets.pi.authelia.oidc.${service.name};
                redirect_uris = service.oidc.redirect_uris;
                scopes = [
                  "openid"
                  "profile"
                  "email"
                  "groups"
                ];
                response_types = [ "code" ];
                grant_types = [ "authorization_code" ];
                public = false;
                authorization_policy = service.policy;
                token_endpoint_auth_method = "client_secret_${service.oidc.method}";
                consent_mode = "implicit";
                claims_policy = lib.mkIf (service.oidc.claim != null) service.name;
              }
            ) (builtins.attrValues config.kibadda.services);
            claims_policies = builtins.mapAttrs (name: service: service.oidc.claim) (
              lib.filterAttrs (
                _: service: service.auth == "oidc" && service.oidc.claim != null
              ) config.kibadda.services
            );
          };
        };
      };

      environment = {
        systemPackages = [ pkgs.authelia ];
        etc =
          lib.mapAttrs'
            (
              name: value:
              lib.nameValuePair "authelia/${name}" {
                text = value;
                mode = "0400";
              }
            )
            {
              jwtSecret = secrets.pi.authelia.jwtSecret;
              storageEncryptionKey = secrets.pi.authelia.storageEncryptionKey;
              sessionSecret = secrets.pi.authelia.sessionSecret;
              oidcHmacSecret = secrets.pi.authelia.oidcHmacSecret;
              oidcIssuerPrivateKey = secrets.pi.authelia.oidcIssuerPrivateKey;
            }
          // {
            "authelia/users.yml".source =
              let
                format = pkgs.formats.yaml { };
                usersFile = format.generate "users.yml" secrets.pi.authelia.users;
              in
              usersFile;
          };
      };
    };
}
