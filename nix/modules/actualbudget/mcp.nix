# Without --enable-write, so the read tools only. The server keeps a copy of the budget in its data directory
{ config, inputs, ... }:
let
  inherit (config.homelab.features) actualbudget-contract;
in
{
  homelab.features.actualbudget-mcp =
    {
      lib,
      pkgs,
      config,
      ...
    }:
    let
      cfg = config.homelab.actualbudget;
      actual-mcp = import ./_actual-mcp.nix { inherit pkgs lib; };
      server = pkgs.writeShellApplication {
        name = "actualbudget-mcp";
        runtimeInputs = [ pkgs.coreutils ];
        text = ''
          export ACTUAL_SERVER_URL=$HOMELAB_MCP_URL
          # The password the HTTPRoute of actualbudget logs in with, as the exporter does
          export ACTUAL_PASSWORD=actual
          ${lib.optionalString (cfg.mcp.budgetSyncId != null) ''
            export ACTUAL_BUDGET_SYNC_ID=${lib.escapeShellArg cfg.mcp.budgetSyncId}
          ''}
          ACTUAL_DATA_DIR=$(mktemp -d)
          export ACTUAL_DATA_DIR
          trap 'rm -rf "$ACTUAL_DATA_DIR"' EXIT
          ${lib.getExe actual-mcp}
        '';
      };
    in
    {
      imports = [
        actualbudget-contract
        inputs.homelab-development.nixosModules.mcp
      ];
      options.homelab.actualbudget.mcp.budgetSyncId = lib.mkOption {
        description = ''
          Sync ID of the budget the MCP server reads (Settings, Advanced, Sync ID). Null leaves it to actual-mcp, which
          takes the first budget the server lists.
        '';
        type = lib.types.nullOr lib.types.str;
        default = null;
      };
      config.homelab.mcp.servers.actualbudget = {
        running = cfg.present;
        package = server;
        service.port = 5006;
      };
    };
}
