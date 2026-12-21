# What modules read of Ghostfolio without running it: whether it runs on the host
{
  homelab.features.ghostfolio-contract =
    { lib, config, ... }:
    let
      cfg = config.homelab.ghostfolio;
    in
    {
      options.homelab.ghostfolio = {
        providedBy = lib.mkOption {
          description = "Modules that run Ghostfolio on this host, each adding its name where it is on";
          type = lib.types.listOf lib.types.str;
          default = [ ];
          internal = true;
        };
        present = lib.mkOption {
          description = "Whether Ghostfolio runs on this host";
          type = lib.types.bool;
          default = cfg.providedBy != [ ];
          defaultText = lib.literalExpression "config.homelab.ghostfolio.providedBy != [ ]";
          readOnly = true;
        };
      };
    };
}
