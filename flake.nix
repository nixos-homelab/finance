{
  description = "NixOS Homelab Finance Workloads";
  inputs = {
    systems.url = "github:nix-systems/default-linux";
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };
    import-tree.url = "github:denful/import-tree";
    kube-generators.url = "github:farcaller/nix-kube-generators";
    setup-secrets = {
      url = "github:andsens/nixos-setup-secrets";
      inputs.systems.follows = "systems";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
      inputs.docs.follows = "docs";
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
      inputs.docs.follows = "docs";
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
            values = {
              homelab = {
                actualbudget = {
                  metrics.enable = true;
                  exporter.budgets.main = "00000000-0000-0000-0000-000000000000";
                  bankSync = {
                    schedule = "15 6,12,18 * * *";
                    budgetSyncId = "00000000-0000-0000-0000-000000000000";
                  };
                };
                ghostfolio = {
                  importSchedule = "5 3 * * *";
                  actualBudgetSyncId = "00000000-0000-0000-0000-000000000000";
                  actualBudgetSyncMap.Checking = "Checking";
                };
              };
            };
            # The host files, which bring the PostgreSQL and Redis that Ghostfolio asserts on
            hosted = features ++ [
              ./nix/hosts/ghostbudget.nix
              ./nix/hosts/ghostfolio.nix
              values
            ];
            # The same with Alloy and homepage on
            extras = [
              inputs.homelab-shared.nixosModules.homepage
              inputs.homelab-monitoring.nixosModules.alloy
              {
                homelab = {
                  # Renders the monitors and the exporters they scrape
                  alloy.enable = true;
                };
              }
            ];
            inputsOfCheck = inputs // {
              homelab-finance = self;
            };
          in
          {
            # One lock node per homelab repo
            checks.flake-lock = inputs.homelab-shared.lib.checks.flakeLock {
              inherit pkgs;
              lockFile = ./flake.lock;
            };
            # The follows that flake-edit derives from the lock
            checks.flake-follows = inputs.homelab-shared.lib.checks.flakeFollows {
              inherit pkgs;
              flake = ./flake.nix;
              lockFile = ./flake.lock;
            };
            # Dead Nix code. Pattern names stay: modules take { config, lib, pkgs, ... } whether they use them or not
            checks.deadnix = pkgs.runCommand "deadnix" { nativeBuildInputs = [ pkgs.deadnix ]; } ''
              deadnix --fail --no-lambda-pattern-names ${self}
              touch $out
            '';
            checks.formatting = pkgs.runCommand "formatting" { nativeBuildInputs = [ pkgs.nixfmt ]; } ''
              find ${self} -name '*.nix' -exec nixfmt --check {} +
              touch $out
            '';
            # Each workload feature evaluates with k3s and the host modules of shared and of the README, and nothing else
            checks.alone = inputs.homelab-shared.lib.checks.alone {
              inherit pkgs;
              inputs = inputs // {
                homelab-finance = self;
              };
              features = lib.getAttrs [
                "actualbudget"
                "actualbudget-mcp"
                "ghostfolio"
                "ghostfolio-mcp"
                "ghostbudget"
              ] self.nixosModules;
              hosts = {
                ghostfolio = ./nix/hosts/ghostfolio.nix;
                ghostbudget = ./nix/hosts/ghostbudget.nix;
              };
              readme = ./README.md;
            };
            checks.manifests = inputs.homelab-shared.lib.checks.manifests {
              inherit pkgs;
              inputs = inputsOfCheck;
              modules = hosted ++ extras;
            };
            # The workloads of this flake with the contracts of homepage, Alloy, Grafana, Loki and Mimir and none of their
            # implementations; the PostgreSQL and Redis implementations only where a workload asserts on their presence.
            checks.without-providers = inputs.homelab-monitoring.lib.providers.check {
              inherit pkgs;
              inputs = inputsOfCheck;
              modules = hosted;
            };
            # The parsers of this flake's workloads on their examples, through the pinned Alloy and Loki
            checks.logs = inputs.homelab-monitoring.lib.logs.check {
              inherit pkgs;
              inputs = inputsOfCheck;
              modules = hosted ++ extras;
            };
            # The dashboards of this flake's workloads against the JSON schemas of the Grafana Foundation SDK
            checks.dashboards = inputs.homelab-monitoring.lib.grafana.check {
              inherit pkgs;
              inputs = inputsOfCheck;
              modules = hosted ++ extras;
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
