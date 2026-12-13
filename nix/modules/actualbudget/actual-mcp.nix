{ pkgs, lib }:
pkgs.buildNpmPackage rec {
  pname = "actual-mcp";
  version = "1.15.1-unstable-2026-12-13";
  # A fork: upstream lacks the fixes for logging over stdio, for the sync ID fallback and for exiting when the client goes away
  src = pkgs.fetchFromGitHub {
    owner = "andsens";
    repo = pname;
    rev = "02b68f3895c93a4093d8b904c89f102fadce86ee";
    hash = "sha256-OsJBS+3w04Bj77zWGgquJWimeQaclvPK/+HHmqjdUHk=";
  };
  npmDepsHash = "sha256-I6+NsZWcLtpne7WyvbQcxxmR0jh9EV+bZ9v28zItBQE=";
  nodejs = pkgs.nodejs_24;
  # better-sqlite3 13 ships no prebuilt addons
  nativeBuildInputs = [ pkgs.python3 ];
  meta.mainProgram = pname;
}
