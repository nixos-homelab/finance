# nixos-homelab-finance

Personal finance apps on top of [nixos-homelab](https://github.com/nixos-homelab/shared):
budgeting and portfolio tracking, plus companion services that keep them
in sync with each other and with external data sources.

For the full list of module options, see [the documentation](https://nixos-homelab.github.io/finance/), under Options.

## Setup

```nix
{
  inputs = {
    ...
    homelab-finance = {
      url = "github:nixos-homelab/finance";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    ...
  };
}
```

A host sets what the [setup of shared](https://github.com/nixos-homelab/shared#setup)
names. `actualbudget` needs nothing beyond that. A host that runs ghostfolio
adds the PostgreSQL and Redis of storage, which it asserts on:

```nix
{ inputs, ... }:
{
  imports = [
    inputs.homelab-finance.nixosModules.ghostfolio
    inputs.homelab-storage.nixosModules.postgresql
    inputs.homelab-storage.nixosModules.redis
  ];
}
```

A host that runs ghostbudget imports actualbudget and ghostfolio with it, and the same of storage:

```nix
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
```

- `imports`: `postgresql` and `redis` of
  [nixos-homelab-storage](https://github.com/nixos-homelab/storage).

The modules of this repo go into the imports of the same host:

```nix
{ inputs, ... }:
{
  imports = [ inputs.homelab-finance.nixosModules.actualbudget ];
}
```

Importing a module turns its workload on; `homelab.<name>.enable = false` turns it off.

## Modules

- **actualbudget**: [Actual Budget](https://actualbudget.org), envelope
  budgeting. With `metrics.enable` (off by default, for privacy) and
  `exporter.budgets` set, account and category balances go to Alloy through
  [actual-budget-prometheus-exporter](https://github.com/sakowicz/actual-budget-prometheus-exporter).
  It imports actualbudget-mcp.
- **actualbudget-mcp**: [actual-mcp](https://github.com/s-stefanov/actual-mcp), from a fork with fixes, as the MCP
  server `actualbudget` of the agents of the configuration (`homelab.mcp.servers` of `homelab-development`), with its
  read tools only, on the budget `mcp.budgetSyncId`. It imports actualbudget-contract, so a configuration whose agents
  reach an Actual Budget that runs elsewhere imports it without actualbudget.
- **ghostfolio**: [Ghostfolio](https://ghostfol.io), portfolio and net
  worth tracking. It imports ghostfolio-mcp.
- **ghostfolio-mcp**: `homelab.ghostfolio.mcp.enable` turns on the
  [MCP server](https://github.com/ghostfolio/ghostfolio#model-context-protocol-experimental)
  of Ghostfolio at `https://ghostfolio.<domain>/mcp`; clients authenticate with the ID
  of an access of the type MCP from My Ghostfolio, Access.
  With it on, the agents of the configuration get that server as the MCP
  server `ghostfolio` (`homelab.mcp.servers` of `homelab-development`).
  Each agent host holds the security token of the Ghostfolio user as
  `GHOSTFOLIO_TOKEN` (the setup-secrets source of Ghostfolio where it runs,
  a prompt of setup-secrets elsewhere); at the start of a session the server signs in
  with it and makes or renews the access `mcp-<user>` of that host (the
  user of the agents, `HOMELAB_MCP_USER`), with the scopes of
  `mcp.scopes` (the read scopes unless set) and an expiry a year ahead.
  It imports ghostfolio-contract, so a configuration whose agents reach a Ghostfolio that runs elsewhere imports it
  without ghostfolio.
- **actualbudget-contract**, **ghostfolio-contract**: what other modules read of Actual Budget and Ghostfolio, without
  the modules that run them: `homelab.<name>.present`, read-only, true where that module is on.
- **ghostbudget**: syncs Actual Budget account balances into Ghostfolio
  on the schedule `homelab.ghostfolio.importSchedule`. It imports the contracts of both, and with a schedule set the
  evaluation fails unless both are present.
- **homepage**: the layout of the Finance section of homepage
  (`homelab.homepage.sections.Finance`), against the homepage contract of
  `homelab-shared`.
