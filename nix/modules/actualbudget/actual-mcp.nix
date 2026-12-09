{ pkgs, lib }:
pkgs.buildNpmPackage rec {
  pname = "actual-mcp";
  version = "1.15.1";
  src = pkgs.fetchFromGitHub {
    owner = "s-stefanov";
    repo = pname;
    rev = "v${version}";
    hash = "sha256-XaeTujmniebaFK0Xm5jnBLSVvBFDBzBYZnJ88KRou1Y=";
  };
  npmDepsHash = "sha256-GtT/2OD1IlVMEFItmWvJw5fZ/JxlYxbdxiDX1EQMV1g=";
  nodejs = pkgs.nodejs_24;
  # better-sqlite3 13 ships no prebuilt addons
  nativeBuildInputs = [ pkgs.python3 ];
  meta.mainProgram = pname;
}
