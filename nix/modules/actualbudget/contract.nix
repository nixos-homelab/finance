# What modules read of Actual Budget without running it: whether it runs on the host
{
  homelab.features.actualbudget-contract =
    { lib, config, ... }:
    let
      cfg = config.homelab.actualbudget;
    in
    {
      options.homelab.actualbudget = {
        providedBy = lib.mkOption {
          description = "Modules that run Actual Budget on this host, each adding its name where it is on";
          type = lib.types.listOf lib.types.str;
          default = [ ];
          internal = true;
        };
        present = lib.mkOption {
          description = "Whether Actual Budget runs on this host";
          type = lib.types.bool;
          default = cfg.providedBy != [ ];
          defaultText = lib.literalExpression "config.homelab.actualbudget.providedBy != [ ]";
          readOnly = true;
        };
      };
    };
}
