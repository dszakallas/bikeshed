{ self, ... }:
{
  pkgs,
  config,
  lib,
  ...
}:
let
  inherit (lib)
    mkEnableOption
    mkIf
    ;
  fluxcdPkgs = if pkgs.fluxcd ? withPlugins then pkgs else pkgs.extend self.overlays.fluxcd;
in
{
  options = {
    bikeshed.k8stools = {
      enable = mkEnableOption "Kubernetes tools";
    };
  };
  config = mkIf config.bikeshed.k8stools.enable {
    home.packages =
      (with pkgs; [
        k9s
        kind
        kubecolor
        kubectl
        kubernetes-helm
        kustomize
        oras
        skopeo
      ])
      ++ (with fluxcdPkgs; [
        (fluxcd.withPlugins (p: [
          p.schema
          p.mirror
          p.operator
        ]))
      ]);
    programs.zsh.shellAliases = {
      k = "kubecolor";
    };
  };
}
