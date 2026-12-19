{
  description = "NixOS Homelab Finance Workloads";
  inputs = {
    systems.url = "github:nix-systems/default-linux";
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    flake-parts.url = "github:hercules-ci/flake-parts";
    import-tree.url = "github:denful/import-tree";
    kube-generators.url = "github:farcaller/nix-kube-generators";
    setup-secrets = {
      url = "github:andsens/nixos-setup-secrets";
      inputs.systems.follows = "systems";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
    };
    homelab-shared = {
      url = "github:nixos-homelab/shared";
      inputs.systems.follows = "systems";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
      inputs.setup-secrets.follows = "setup-secrets";
      inputs.kube-generators.follows = "kube-generators";
      inputs.homelab-monitoring.follows = "homelab-monitoring";
      inputs.import-tree.follows = "import-tree";
    };
    homelab-storage = {
      url = "github:nixos-homelab/storage";
      inputs.systems.follows = "systems";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
      inputs.setup-secrets.follows = "setup-secrets";
      inputs.kube-generators.follows = "kube-generators";
      inputs.homelab-shared.follows = "homelab-shared";
      inputs.homelab-monitoring.follows = "homelab-monitoring";
      inputs.docs.follows = "docs";
      inputs.import-tree.follows = "import-tree";
    };
    homelab-monitoring = {
      url = "github:nixos-homelab/monitoring";
      inputs.systems.follows = "systems";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
      inputs.setup-secrets.follows = "setup-secrets";
      inputs.kube-generators.follows = "kube-generators";
      inputs.homelab-shared.follows = "homelab-shared";
      inputs.homelab-storage.follows = "homelab-storage";
      inputs.homelab-development.follows = "homelab-development";
      inputs.docs.follows = "docs";
      inputs.import-tree.follows = "import-tree";
    };
    # The option the MCP servers of Ghostfolio and Actual Budget go into
    homelab-development = {
      url = "github:nixos-homelab/development";
      inputs.systems.follows = "systems";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
      inputs.setup-secrets.follows = "setup-secrets";
      inputs.kube-generators.follows = "kube-generators";
      inputs.homelab-shared.follows = "homelab-shared";
      inputs.homelab-storage.follows = "homelab-storage";
      inputs.homelab-monitoring.follows = "homelab-monitoring";
      inputs.docs.follows = "docs";
      inputs.import-tree.follows = "import-tree";
    };
    docs = {
      url = "github:andsens/nix-docs";
      inputs.systems.follows = "systems";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
    };
  };
  outputs =
    {
      systems,
      flake-parts,
      nixpkgs,
      ...
    }@inputs:
    flake-parts.lib.mkFlake { inherit inputs; } (
      {
        config,
        self,
        inputs,
        lib,
        ...
      }:
      let
        features = lib.attrValues config.homelab.features;
      in
      {
        imports = [
          ./nix/features.nix
          (inputs.import-tree ./nix/modules)
        ];
        systems = import systems;
        perSystem =
          { pkgs, lib, ... }:
          let
            # k3s for the fixture, and cert-manager for the issuers it sets up, which no workload of this flake uses
            # Dead once the fixture of shared no longer sets the issuers of cert-manager
            shared = [
              inputs.homelab-shared.nixosModules.k3s
              inputs.homelab-shared.nixosModules.cert-manager
              { homelab.cert-manager.enable = false; }
            ];
            # Every module of this flake on, with the PostgreSQL and Redis that Ghostfolio asserts on
            workloads = features ++ [
              inputs.homelab-storage.nixosModules.postgresql
              inputs.homelab-storage.nixosModules.redis
              {
                homelab = {
                  postgresql.enable = true;
                  redis.enable = true;
                  actualbudget = {
                    enable = true;
                    metrics.enable = true;
                    exporter.budgets.main = "00000000-0000-0000-0000-000000000000";
                    bankSync = {
                      schedule = "15 6,12,18 * * *";
                      budgetSyncId = "00000000-0000-0000-0000-000000000000";
                    };
                  };
                  ghostfolio = {
                    enable = true;
                    importSchedule = "5 3 * * *";
                    actualBudgetSyncId = "00000000-0000-0000-0000-000000000000";
                    actualBudgetSyncMap.Checking = "Checking";
                  };
                };
              }
            ];
            # The same with Alloy and homepage on
            testModules = workloads ++ [
              inputs.homelab-shared.nixosModules.homepage
              inputs.homelab-monitoring.nixosModules.alloy
              {
                homelab = {
                  # Renders the monitors and the exporters they scrape
                  alloy.enable = true;
                  homepage.enable = true;
                };
              }
            ];
          in
          {
            # One lock node per homelab repo
            checks.flake-lock = inputs.homelab-shared.lib.checks.flakeLock {
              inherit pkgs;
              lockFile = ./flake.lock;
            };
            # Dead Nix code. Pattern names stay: modules take { config, lib, pkgs, ... } whether they use them or not
            checks.deadnix = pkgs.runCommand "deadnix" { nativeBuildInputs = [ pkgs.deadnix ]; } ''
              deadnix --fail --no-lambda-pattern-names ${self}
              touch $out
            '';
            checks.manifests = inputs.homelab-shared.lib.checks.manifests {
              inherit pkgs;
              modules = testModules;
            };
            # The workloads of this flake with the contracts of homepage, Alloy, Grafana, Loki and Mimir and none of their
            # implementations; the PostgreSQL and Redis implementations only where a workload asserts on their presence.
            # The manifests as `manifests` checks them, none of the five present, nothing deployed for Alloy to scrape
            checks.without-providers =
              let
                providers = [
                  "alloy"
                  "grafana"
                  "homepage"
                  "loki"
                  "mimir"
                ];
                inherit
                  (inputs.nixpkgs.lib.nixosSystem {
                    modules =
                      shared
                      ++ workloads
                      ++ map (p: inputs.homelab-monitoring.nixosModules."${p}-contract") [
                        "alloy"
                        "grafana"
                        "loki"
                        "mimir"
                      ]
                      ++ [
                        inputs.homelab-shared.nixosModules.homepage-contract
                        inputs.homelab-shared.lib.checks.fixture
                        { nixpkgs.hostPlatform = pkgs.stdenv.hostPlatform.system; }
                      ];
                  })
                  config
                  ;
                present = lib.filter (p: config.homelab.${p}.present) providers;
              in
              assert lib.assertMsg (present == [ ]) "Present without an implementation: ${toString present}";
              pkgs.runCommand "without-providers"
                {
                  nativeBuildInputs = [ pkgs.yq-go ];
                  manifests = inputs.homelab-shared.lib.checks.manifests {
                    inherit pkgs config;
                    name = "without-providers";
                  };
                }
                ''
                  # The cert-manager release serves its metrics whether or not anything scrapes them
                  scraped=$(yq e -N '(.items[]? // .)
                    | select(.kind == "ServiceMonitor" or .kind == "PodMonitor"
                      or (.kind == "Service" and ([.spec.ports[]? | select(.name // "" | test("metrics"))] | length > 0))
                      or ([.. | select(tag == "!!map") | select(has("image") and (.name | tag == "!!str"))
                        | select(.name | test("exporter"))] | length > 0))
                    | (.metadata.namespace // "") + "/" + .kind + "/" + .metadata.name' ${config.homelab.cluster.payload}/*.yaml \
                    | grep -v '^cert-manager/' || true)
                  if [[ -n $scraped ]]; then
                    printf "Deployed for Alloy to scrape:\n%s\n" "$scraped" >&2
                    exit 1
                  fi
                  touch $out
                '';
            # The parsers of this flake's workloads on their examples, through the pinned Alloy and Loki. Its machine has
            # every module of shared, whose workloads this flake's parsers have nothing to do with
            # Dead once lib.logs.check of monitoring imports only the features of shared it needs: the two lines below
            checks.logs = inputs.homelab-monitoring.lib.logs.check {
              inherit pkgs;
              modules = testModules ++ [
                {
                  homelab.cert-manager.enable = false;
                  homelab.k8sss.enable = false;
                }
              ];
            };
            packages = {
              options-docs = inputs.docs.lib.docs.options {
                inherit pkgs;
                modules = features;
                repoPath = toString self;
                repoLinkPrefix = "https://github.com/nixos-homelab/finance/blob/main";
                prefixGroups = {
                  actualbudget = [ "homelab.actualbudget" ];
                  ghostfolio = [ "homelab.ghostfolio" ];
                  homepage = [ "homelab.homepage.sections" ];
                };
              };
              manual-docs = inputs.docs.lib.mkdocs.manual {
                inherit pkgs;
                rootDoc = ./README.md;
              };
            };
          };
      }
    );
}
