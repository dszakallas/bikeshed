{
  fetchFromGitHub,
  mkSkill,
  include ? [
    "paseo"
    "paseo-advisor"
    "paseo-committee"
    "paseo-handoff"
    "paseo-help"
    "paseo-plugin"
  ],
  exclude ? null,
}:
mkSkill {
  name = "paseo-skills";
  version = "2026-12-11";
  src = fetchFromGitHub {
    owner = "getpaseo";
    repo = "paseo";
    rev = "cfdc734f2bf8a4468138ed1ac9d90510ab872b80";
    hash = "sha256-Cm/ZcsHvMEnJLBOz0CMY3e4I87odjjBEFo8KctQZBqM=";
  };
  inherit include exclude;
}
