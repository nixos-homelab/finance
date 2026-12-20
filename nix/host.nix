{ inputs, ... }:
{
  imports = [
    inputs.homelab-storage.nixosModules.postgresql
    inputs.homelab-storage.nixosModules.redis
  ];
}
