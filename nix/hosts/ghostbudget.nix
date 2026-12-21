{ inputs, ... }:
{
  imports = [
    inputs.homelab-finance.nixosModules.actualbudget
    inputs.homelab-finance.nixosModules.ghostbudget
    inputs.homelab-finance.nixosModules.ghostfolio
    inputs.homelab-storage.nixosModules.postgresql
    inputs.homelab-storage.nixosModules.redis
  ];
}
