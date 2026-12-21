{ config, inputs, ... }:
let
  inherit (config.homelab.features) actualbudget-contract ghostfolio-contract;
in
{
  homelab.features.ghostbudget =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      ccfg = config.homelab.cluster;
      cfg = config.homelab.ghostfolio;
      hllib = inputs.homelab-shared.lib;
      nodejs = pkgs.nodejs_22;
      nodejs-slim = pkgs.nodejs-slim_22;
      ghostbudget = pkgs.buildNpmPackage rec {
        inherit nodejs;
        name = "ghostbudget";
        version = "0.0.15";
        src = pkgs.fetchFromGitHub {
          repo = name;
          owner = "andsens";
          rev = "11d3578021aa4a550534a6240826bae0c1faf513";
          hash = "sha256-fPzfNTaO/ybWzF6iKaYRBi4RZNYufhkCdle59Bnw+yU=";
        };
        npmDeps = pkgs.fetchNpmDeps {
          inherit nodejs src;
          name = "${name}-rawdeps";
          hash = "sha256-Ohs9+7i+YNjzBS37n1oKcBvVw/JpSbxYdtSuqRFyxNE=";
        };
        nativeBuildInputs = [ pkgs.python3 ];
        dontNpmInstall = true;
        # better-sqlite3 ships prebuilt addons and no install script; build/Release takes precedence over them
        buildPhase = ''
          runHook preBuild
          (cd node_modules/better-sqlite3 && npm run build-release)
          runHook postBuild
        '';
        installPhase = ''
          runHook preInstall
          npm prune --omit=dev --no-save
          # Keep only the compiled addon; the build tree references python3
          find node_modules/better-sqlite3/build -type f ! -name better_sqlite3.node -delete
          rm -r node_modules/better-sqlite3/{deps,src,prebuilds}
          # The image only has nodejs-slim, without npm
          grep -rlZ ${nodejs} node_modules | xargs -0 sed -i 's|${nodejs}|${nodejs-slim}|'
          mkdir $out
          cp -a node_modules $src/src $out
          runHook postInstall
        '';
      };
      ghostbudgetImage = pkgs.dockerTools.buildImage {
        name = "cluster.local/ghostbudget";
        copyToRoot = [
          pkgs.cacert
          nodejs-slim
          ghostbudget
        ]
        ++ lib.optionals cfg.debug ccfg.debugTools;
        config.Env = [
          "CURL_CA_BUNDLE=/etc/ssl/certs/ca-bundle.crt"
          "SSL_CERT_FILE=/etc/ssl/certs/ca-bundle.crt"
        ];
        config.Entrypoint = [
          (lib.getExe nodejs-slim)
          "/src/index.js"
        ];
      };
    in
    {
      imports = [
        actualbudget-contract
        ghostfolio-contract
        inputs.homelab-shared.nixosModules.cluster
        inputs.setup-secrets.nixosModules.default
      ];
      options.homelab.ghostfolio = {
        debug = lib.mkEnableOption "debug mode";
        importSchedule = lib.mkOption {
          description = "Cronjob notation of when the ghostbudget sync runs";
          type = lib.types.nullOr lib.types.str;
          default = null;
          example = "5 3 * * *";
        };
        actualBudgetSyncId = lib.mkOption {
          description = "Actualbudget sync ID to use when running ghostbudget";
          type = lib.types.str;
          example = "bba4b622-c8d1-4bdb-84d0-a8ecfb240ca8";
        };
        actualBudgetSyncMap = lib.mkOption {
          description = "Map of Actual Budget account names to Ghostfolio account names, use an attrSet for extended options";
          example = {
            ActualBudgetAccountName = "GhostfolioAccountName";
            Cash = "Liquid Assets";
            Investments = {
              ghostfolioName = "Liquid Assets";
              factor = 7.45;
            };
          };
          type = lib.types.attrsOf (
            lib.types.either lib.types.str (
              lib.types.submodule {
                options = {
                  ghostfolioName = lib.mkOption {
                    description = "The Ghostfolio account name";
                    type = lib.types.str;
                  };
                  factor = lib.mkOption {
                    description = "The amount to multiply the Actual Budget account value with";
                    type = lib.types.nullOr lib.types.float;
                    default = null;
                  };
                };
              }
            )
          );
        };
      };
      config = lib.mkMerge [
        (lib.mkIf (cfg.importSchedule != null) {
          assertions = [
            {
              assertion = config.homelab.actualbudget.present && cfg.present;
              message = "ghostbudget syncs Actual Budget into Ghostfolio on homelab.ghostfolio.importSchedule. Import `homelab-finance.nixosModules.actualbudget` and `homelab-finance.nixosModules.ghostfolio` and leave both on, or set no importSchedule";
            }
          ];
        })
        (lib.mkIf (cfg.importSchedule != null && config.homelab.actualbudget.present && cfg.present) {
          homelab.cluster.images = [ ghostbudgetImage ];
          setup-secrets.destinations = [
            (hllib.setup-secrets.kubeSecretDestination pkgs {
              logPrefix = "Ghostbudget (GHOSTFOLIO_TOKEN)";
              namespace = "ghostfolio";
              name = "ghostfolio-token";
              data.GHOSTFOLIO_TOKEN = "GHOSTFOLIO_TOKEN";
            })
          ];
          # In the manifest of ghostfolio, with the namespace: k3s applies manifests in the order of their names, and a
          # `ghostbudget` came before it
          homelab.kubernetes.submodules.instances.ghostfolio.config = {
            kubernetes.resources = {
              configMaps.ghostbudget = {
                metadata.labels."app.kubernetes.io/name" = "ghostbudget";
                data."config.json" = builtins.toJSON {
                  accounts = lib.mapAttrsToList (
                    actualBudgetName: config:
                    {
                      actualBudgetName = actualBudgetName;
                    }
                    // (
                      if builtins.isAttrs config then
                        {
                          ghostfolioName = config.ghostfolioName;
                        }
                        // lib.optionalAttrs (config.factor != null) { inherit (config) factor; }
                      else
                        { ghostfolioName = config; }
                    )
                  ) cfg.actualBudgetSyncMap;
                };
              };
              persistentVolumeClaims.ghostbudget.spec = {
                accessModes = [ "ReadWriteOnce" ];
                resources.requests.storage = "1Gi";
                volumeMode = "Filesystem";
              };
            };
            submodules.instances.sync-accounts = {
              submodule = "cronjob";
              args = {
                schedule = cfg.importSchedule;
                allowEgress = [
                  "ghostfolio"
                  "actualbudget"
                ];
                container = {
                  image = "${ghostbudgetImage.buildArgs.name}:${ghostbudgetImage.imageTag}";
                  imagePullPolicy = "Never";
                  args = [ "import" ];
                  env = {
                    ACTUAL_BUDGET_URL.value = "http://actualbudget.actualbudget:5006";
                    ACTUAL_BUDGET_PASS.value = "actual";
                    ACTUAL_BUDGET_SYNC_ID.value = cfg.actualBudgetSyncId;
                    # Not the actual Actual Budget data dir, this is just for the api library
                    ACTUAL_BUDGET_DATA_DIR.value = "/data";
                    GHOSTFOLIO_URL.value = "http://ghostfolio.ghostfolio:3333";
                    GHOSTFOLIO_TOKEN.valueFrom.secretKeyRef = {
                      name = "ghostfolio-token";
                      key = "GHOSTFOLIO_TOKEN";
                    };
                  };
                  volumeMounts = {
                    "/config.json" = {
                      name = "config";
                      subPath = "config.json";
                    };
                    "/data".name = "data";
                    "/logs".name = "log";
                  };
                };
              };
              # Labeled as the ConfigMap, not after the CronJob
              config.kubernetes.resources.cronJobs.sync-accounts = {
                metadata.labels."app.kubernetes.io/name" = lib.mkForce "ghostbudget";
                spec.jobTemplate.spec.template.metadata.labels."app.kubernetes.io/name" = lib.mkForce "ghostbudget";
                spec.jobTemplate.spec.template.spec.volumes = {
                  config.configMap.name = "ghostbudget";
                  data.persistentVolumeClaim.claimName = "ghostbudget";
                  log.emptyDir = { };
                };
              };
            };
          };
        })
      ];
    };
}
