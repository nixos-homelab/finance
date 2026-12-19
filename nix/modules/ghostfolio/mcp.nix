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
        runtimeInputs = [ pkgs.mcp-proxy ];
        text = ''
          exec mcp-proxy --transport streamablehttp \
            -H Host ${lib.escapeShellArg "ghostfolio.${config.homelab.workloads.domain}"} \
            -H Authorization "Bearer $GHOSTFOLIO_MCP_TOKEN" \
            "$HOMELAB_MCP_URL/mcp"
        '';
      };
    in
    {
      config.homelab.mcp.servers.ghostfolio = lib.mkIf cfg.mcp.enable {
        running = cfg.enable;
        package = server;
        service.port = 3333;
        secrets.GHOSTFOLIO_MCP_TOKEN.description = "Token of a Ghostfolio access of the type MCP with the View permission (My Ghostfolio, Access)";
      };
    };
}
