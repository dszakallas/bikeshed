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
  version = "0.22.1";
  src = fetchFromGitHub {
    owner = "getpaseo";
    repo = "paseo";
    rev = "81466668f3492d29ab4586eb1f91632fa9b889f5";
    hash = "sha256-PLX9WQfbv/eHLNPhW3JQxXxx2vWToUECR4pf4+naEQk=";
  };
  inherit include exclude;
}
