{ config, inputs, ... }:
let
  inherit (config.homelab.features) ghostfolio-contract homepage node-logs;
in
{
  homelab.features.ghostfolio =
    {
      lib,
      config,
      pkgs,
      ...
    }:
    let
      images = inputs.homelab-shared.lib.images.pinned pkgs ./Dockerfile;
      cfg = config.homelab.ghostfolio;
      hllib = inputs.homelab-shared.lib;
      # Generated only when the Secret is missing, never when the API call fails
      secretSource =
        description: field:
        hllib.setup-secrets.kubeSecretSource pkgs {
          inherit description field;
          namespace = "ghostfolio";
          name = "ghostfolio-secrets";
          generate = "head -c 1024 /dev/urandom | tr -dc A-Za-z0-9 | head -c 64";
        };
    in
    {
      imports = [
        inputs.homelab-shared.nixosModules.cluster
        ghostfolio-contract
        homepage
        node-logs
        inputs.homelab-storage.nixosModules.postgresql-contract
        inputs.homelab-storage.nixosModules.redis-contract
        inputs.setup-secrets.nixosModules.default
        inputs.homelab-monitoring.nixosModules.alloy-contract
        inputs.homelab-monitoring.nixosModules.grafana-contract
        inputs.homelab-shared.nixosModules.homepage-contract
        inputs.homelab-development.nixosModules.mcp
      ];
      options.homelab.ghostfolio = {
        enable = lib.mkEnableOption "Ghostfolio" // {
          default = true;
        };
        mcp.enable = lib.mkEnableOption ''
          the server of the Model Context Protocol at `https://ghostfolio.<domain>/mcp` (experimental upstream). Clients
          authenticate with the ID of an access of the type MCP (My Ghostfolio, Access)
        '';
        mcp.scopes = lib.mkOption {
          type = lib.types.listOf (
            lib.types.enum [
              "account:read"
              "account:update"
              "activity:create"
              "activity:read"
              "portfolio:read"
              "portfolio:read:values"
              "watchlist:read"
            ]
          );
          default = [
            "account:read"
            "activity:read"
            "portfolio:read"
            "portfolio:read:values"
            "watchlist:read"
          ];
          description = ''
            Scopes of the access which the MCP server `ghostfolio` of the agents makes for itself. The default reads
            only. `activity:create` lets it import activities, `account:update` lets it update the cash balances of
            the accounts.
          '';
        };
      };
      config = lib.mkIf cfg.enable {
        homelab.ghostfolio.providedBy = [ "ghostfolio" ];
        homelab.cluster.images = builtins.attrValues images;
        homelab.postgresql.databases.ghostfolio.backup.enable = lib.mkDefault true;
        assertions = [
          {
            assertion = config.homelab.postgresql.present;
            message = "Ghostfolio depends on the PostgreSQL service. Import `homelab-storage.nixosModules.postgresql` and leave `homelab.postgresql.enable` on";
          }
          {
            assertion = config.homelab.redis.present;
            message = "Ghostfolio depends on the Redis service. Import `homelab-storage.nixosModules.redis` and leave `homelab.redis.enable` on";
          }
        ];
        setup-secrets = {
          sources.GHOSTFOLIO_TOKEN = hllib.setup-secrets.kubeSecretSource pkgs {
            description = "Ghostfolio Token";
            namespace = "ghostfolio";
            name = "ghostfolio-token";
            field = "GHOSTFOLIO_TOKEN";
            # Typed in from Ghostfolio's settings on a real machine
            test = "echo test-ghostfolio-token";
          };
          sources.GHOSTFOLIO_ACCESS_TOKEN_SALT = secretSource "Ghostfolio Access Token Salt" "ACCESS_TOKEN_SALT";
          sources.GHOSTFOLIO_JWT_SECRET_KEY = secretSource "Ghostfolio JWT Secret Key" "JWT_SECRET_KEY";
          destinations = [
            (hllib.setup-secrets.kubeSecretDestination pkgs {
              logPrefix = "Ghostfolio (ACCESS_TOKEN_SALT & JWT_SECRET_KEY)";
              namespace = "ghostfolio";
              name = "ghostfolio-secrets";
              data = {
                ACCESS_TOKEN_SALT = "GHOSTFOLIO_ACCESS_TOKEN_SALT";
                JWT_SECRET_KEY = "GHOSTFOLIO_JWT_SECRET_KEY";
              };
            })
          ];
        };
        homelab.redis.databases.ghostfolio.index = lib.mkDefault 0;
        homelab.kubernetes.submodules.instances.ghostfolio = {
          submodule = "manifest";
          config.submodules.instances.ghostfolio = {
            submodule = "workload";
            args = {
              allowEgress = [ "internet" ];
              ingressPort = 3333;
              ports.web = 3333;
              container = {
                image = images."ghostfolio/ghostfolio".ref;
                imagePullPolicy = "Never";
                # Defined before DATABASE_URL, which $(…) needs
                env.DATABASE_PASSWORD.valueFrom.secretKeyRef = {
                  name = "postgresql-password";
                  key = "password";
                };
                env.DATABASE_URL.value = "postgresql://ghostfolio:$(DATABASE_PASSWORD)@postgresql.postgresql:5432/ghostfolio";
                env.REDIS_HOST.value = "redis.redis";
                env.REDIS_DB.value = toString config.homelab.redis.databases.ghostfolio.index;
                envFrom = [ { secretRef.name = "ghostfolio-secrets"; } ];
                # The MCP endpoint accepts only requests to the host name of ROOT_URL
                env.ENABLE_FEATURE_MCP.value = lib.mkIf cfg.mcp.enable "true";
                env.ROOT_URL.value = lib.mkIf cfg.mcp.enable "https://ghostfolio.${config.homelab.workloads.domain}";
                # A first start migrates the database, which can outlast the liveness probe on a busy node
                startupProbe = {
                  httpGet.port = "web";
                  failureThreshold = 30;
                };
                livenessProbe.httpGet.port = "web";
                readinessProbe.httpGet.port = "web";
              };
            };
            # The image runs node as PID 1 of the container, where SIGTERM does nothing without a handler, and ghostfolio
            # has none: it was killed at the end of the grace period. With the pause container as PID 1 SIGTERM ends it
            config.kubernetes.resources.deployments.ghostfolio.spec.template.spec.shareProcessNamespace = true;
          };
        };
      };
    };
}
