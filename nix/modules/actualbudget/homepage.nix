{
  homelab.features.actualbudget =
    {
      lib,
      config,
      ...
    }:
    {
      config = lib.mkIf config.homelab.actualbudget.enable {
        homelab.homepage = {
          sections.Finance.enable = lib.mkDefault true;
          services.Finance."Actual Budget" = {
            enable = lib.mkDefault true;
            icon = "actual-budget.png";
            href = "https://actualbudget.${config.homelab.workloads.domain}";
            description = "Budgeting app";
          };
        };
      };
    };
}
