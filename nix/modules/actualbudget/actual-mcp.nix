{ pkgs, lib }:
pkgs.buildNpmPackage rec {
  pname = "actual-mcp";
  version = "1.15.1-unstable-2026-12-12";
  # A fork: upstream lacks the fixes for logging over stdio, for the sync ID fallback and for exiting when the client goes away
  src = pkgs.fetchFromGitHub {
    owner = "andsens";
    repo = pname;
    rev = "57f61a313fe1931bf53c66ef5e6546554458fc5b";
    hash = "sha256-HjG/a4NvgEaKQbD8JGS4rABTKnHKIsHglIoSUELc1yI=";
  };
  npmDepsHash = "sha256-I6+NsZWcLtpne7WyvbQcxxmR0jh9EV+bZ9v28zItBQE=";
  nodejs = pkgs.nodejs_24;
  # better-sqlite3 13 ships no prebuilt addons
  nativeBuildInputs = [ pkgs.python3 ];
  meta.mainProgram = pname;
}
