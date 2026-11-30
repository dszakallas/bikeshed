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
  version = "2026-11-30";
  src = fetchFromGitHub {
    owner = "getpaseo";
    repo = "paseo";
    rev = "7762ce06398a365a31befd507da9319d0175b6b6";
    hash = "sha256-hVS7jexuSbCUu14S4gOoHvelY4o5HTcKkiaP01SVemY=";
  };
  inherit include exclude;
}
