{ inputs, ... }:
{
  imports = [
    inputs.homelab-finance.nixosModules.ghostbudget
    inputs.homelab-storage.nixosModules.postgresql
    inputs.homelab-storage.nixosModules.redis
  ];
}
