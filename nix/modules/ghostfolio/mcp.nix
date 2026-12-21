{ config, inputs, ... }:
let
  inherit (config.homelab.features) ghostfolio-contract;
in
{
  homelab.features.ghostfolio-mcp =
    {
      lib,
      pkgs,
      config,
      ...
    }:
    let
      cfg = config.homelab.ghostfolio;
      # The endpoint accepts only requests to the host name of ROOT_URL
      server = pkgs.writeShellApplication {
        name = "ghostfolio-mcp";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.curl
          pkgs.jq
          pkgs.mcp-proxy
        ];
        text = builtins.readFile ./mcp.sh + ''
          ghostfolio_mcp ${
            lib.escapeShellArgs [
              "ghostfolio.${config.homelab.workloads.domain}"
              (builtins.toJSON cfg.mcp.scopes)
            ]
          }
        '';
      };
    in
    {
      imports = [
        ghostfolio-contract
        inputs.homelab-development.nixosModules.mcp
        inputs.homelab-shared.nixosModules.cluster
      ];
      options.homelab.ghostfolio = {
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
      config.homelab.mcp.servers.ghostfolio = lib.mkIf cfg.mcp.enable {
        running = cfg.present;
        package = server;
        service.port = 3333;
        secrets.GHOSTFOLIO_TOKEN = {
          description = "Security token of the Ghostfolio user (Settings, Security Token in Ghostfolio), which the server trades for an access of the type MCP with the scopes of `homelab.ghostfolio.mcp.scopes`";
          source = "GHOSTFOLIO_TOKEN";
        };
      };
    };
}
