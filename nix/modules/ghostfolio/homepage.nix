{ inputs, ... }:
{
  homelab.features.ghostfolio =
    {
      lib,
      pkgs,
      config,
      ...
    }:
    let
      hllib = inputs.homelab-shared.lib;
      kubelib = inputs.kube-generators.lib { inherit pkgs; };
      container-utils = inputs.homelab-shared.packages.${pkgs.stdenv.hostPlatform.system}.container-utils;
      refreshGhostfolioAPIToken = ''
        set -eo pipefail
        GHOSTFOLIO_API_TOKEN=$(curl -fsSX POST http://ghostfolio.ghostfolio:3333/api/v1/auth/anonymous \
          -H 'Content-Type: application/json' -d "{ \"accessToken\": \"$GHOSTFOLIO_TOKEN\" }" | \
          jq -er '.authToken | strings | select(length > 0)'
        )
        kubectl create -n homepage secret generic --dry-run=client -oyaml ghostfolio-api-token \
          --from-literal=HOMEPAGE_VAR_GHOSTFOLIO_API_TOKEN="$GHOSTFOLIO_API_TOKEN" | \
          kubectl apply -f -
      '';
    in
    {
      config = lib.mkIf config.homelab.ghostfolio.enable (
        lib.mkMerge [
          {
            homelab.homepage = {
              sections.Finance.enable = lib.mkDefault true;
              services.Finance.Ghostfolio = {
                enable = lib.mkDefault true;
                icon = "ghostfolio.png";
                description = "Portfolio tracker";
                href = "https://ghostfolio.${config.homelab.workloads.domain}";
                widgets = [
                  {
                    type = "ghostfolio";
                    url = "http://ghostfolio.ghostfolio:3333";
                    fields = [
                      "gross_percent_today"
                      "gross_percent_1y"
                      "net_worth"
                    ];
                    key = "{{HOMEPAGE_VAR_GHOSTFOLIO_API_TOKEN}}";
                  }
                ];
                egress = [ "ghostfolio" ];
              };
            };
          }
          # Only where homepage runs: the jobs run in its namespace and write a Secret that only the homepage pod loads
          (lib.mkIf
            (config.homelab.homepage.present && config.homelab.homepage.services.Finance.Ghostfolio.enable)
            {
              setup-secrets.destinations = [
                (hllib.setup-secrets.kubeSecretDestination pkgs {
                  logPrefix = "Homepage (GHOSTFOLIO_TOKEN)";
                  namespace = "homepage";
                  name = "ghostfolio-token";
                  data.GHOSTFOLIO_TOKEN = "GHOSTFOLIO_TOKEN";
                })
              ];
              homelab.homepage.secretFiles.ghostfolio-api-token = [ "HOMEPAGE_VAR_GHOSTFOLIO_API_TOKEN" ];
              # In the manifest of homepage, with the namespace: k3s applies manifests in the order of their names, and a
              # `homepage-refresh-ghostfolio-api-token-static` came before it
              homelab.kubernetes.submodules.instances.homepage.config.kubernetes.api.resources =
                hllib.k8s.toResources (kubelib.fromYAML (builtins.readFile ./homepage.yaml));
              # In the manifest of ghostfolio, as before
              homelab.kubernetes.submodules.instances.ghostfolio.config.submodules.instances = {
                create-ghostfolio-api-token = {
                  submodule = "script";
                  args = {
                    waitForHttp = "http://ghostfolio.ghostfolio:3333/";
                    script = refreshGhostfolioAPIToken;
                    allowEgress = [
                      "apiserver"
                      "ghostfolio"
                    ];
                    container.envFrom = [ { secretRef.name = "ghostfolio-token"; } ];
                  };
                  config.kubernetes = {
                    namespace = "homepage";
                    resources.jobs.create-ghostfolio-api-token.spec.template.spec.serviceAccountName =
                      "refresh-ghostfolio-api-token";
                  };
                };
                refresh-ghostfolio-api-token = {
                  submodule = "cronjob";
                  args = {
                    schedule = "30 03 01 */6 *";
                    allowEgress = [
                      "apiserver"
                      "ghostfolio"
                    ];
                    container = {
                      image = "${container-utils.buildArgs.name}:${container-utils.imageTag}";
                      imagePullPolicy = "Never";
                      command = [ "bash" ];
                      args = [ "/scripts/create-ghostfolio-api-token.sh" ];
                      env.GHOSTFOLIO_TOKEN.valueFrom.secretKeyRef = {
                        name = "ghostfolio-token";
                        key = "GHOSTFOLIO_TOKEN";
                      };
                      volumeMounts."/scripts/create-ghostfolio-api-token.sh" = {
                        name = "script";
                        subPath = "create-ghostfolio-api-token.sh";
                        readOnly = true;
                      };
                    };
                  };
                  config.kubernetes = {
                    namespace = "homepage";
                    # Labeled as the homepage pods
                    resources.cronJobs.refresh-ghostfolio-api-token = {
                      metadata.labels."app.kubernetes.io/name" = lib.mkForce "homepage";
                      spec.jobTemplate.spec.template = {
                        metadata.labels."app.kubernetes.io/name" = lib.mkForce "homepage";
                        spec = {
                          serviceAccountName = "refresh-ghostfolio-api-token";
                          volumes.script.configMap.name = "create-ghostfolio-api-token";
                        };
                      };
                    };
                  };
                };
              };
            }
          )
        ]
      );
    };
}
