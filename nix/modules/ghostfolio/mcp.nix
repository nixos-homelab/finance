{
  homelab.features.ghostfolio =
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
      config.homelab.mcp.servers.ghostfolio = lib.mkIf cfg.mcp.enable {
        running = cfg.enable;
        package = server;
        service.port = 3333;
        secrets.GHOSTFOLIO_TOKEN = {
          description = "Security token of the Ghostfolio user (Settings, Security Token in Ghostfolio), which the server trades for an access of the type MCP with the scopes of `homelab.ghostfolio.mcp.scopes`";
          source = "GHOSTFOLIO_TOKEN";
        };
      };
    };
}
