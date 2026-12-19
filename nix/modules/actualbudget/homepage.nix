{ inputs, self, ... }:
{
  lib,
  config,
  ...
}:
{
  imports = [
    inputs.homelab-shared.nixosModules.homepage-contract
    self.nixosModules.homepage
  ];
  config = lib.mkIf config.homelab.actualbudget.enable {
    homelab.homepage = {
      sections.Finance.enable = lib.mkDefault true;
      services.Finance.actualbudget = {
        enable = lib.mkDefault true;
        icon = "actual-budget.png";
        href = "https://actualbudget.${config.homelab.workloads.domain}";
        description = "Budgeting app";
      };
    };
  };
}
