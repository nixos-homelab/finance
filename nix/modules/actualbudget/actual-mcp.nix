{ pkgs, lib }:
pkgs.buildNpmPackage rec {
  pname = "actual-mcp";
  version = "1.15.1-unstable-2026-12-09";
  # A fork: upstream lacks the fixes for logging over stdio and for the sync ID fallback
  src = pkgs.fetchFromGitHub {
    owner = "andsens";
    repo = pname;
    rev = "7d390d65916f78bec5f179d09ffecc9bcbbf9fde";
    hash = "sha256-0h+iB3TMtl5mptw8Sc413YfGTw8tYrz1Mw/+THDckNk=";
  };
  npmDepsHash = "sha256-I6+NsZWcLtpne7WyvbQcxxmR0jh9EV+bZ9v28zItBQE=";
  nodejs = pkgs.nodejs_24;
  # better-sqlite3 13 ships no prebuilt addons
  nativeBuildInputs = [ pkgs.python3 ];
  meta.mainProgram = pname;
}
