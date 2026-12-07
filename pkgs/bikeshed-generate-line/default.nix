{
  lib,
  python3Packages,
  makeWrapper,
  coreutils,
  gnugrep,
  gawk,
}:

python3Packages.buildPythonApplication {
  pname = "bikeshed-generate-line";
  version = "0.1.0";
  pyproject = true;

  src = ./.;

  build-system = [ python3Packages.setuptools ];

  dependencies = [ python3Packages.pyyaml ];

  nativeBuildInputs = [ makeWrapper ];

  doCheck = false;

  postInstall = ''
    install -Dm755 helm-chart-hash "$out/bin/generate-line-helm-chart-hash"
    install -Dm755 nix-hash "$out/bin/generate-line-nix-hash"

    wrapProgram "$out/bin/generate-line-nix-hash" \
      --suffix PATH : "${
        lib.makeBinPath [
          coreutils
          gnugrep
          gawk
        ]
      }"
  '';

  meta = {
    description = "Line generator CLI and built-in hash generators";
    mainProgram = "generate-line";
    license = lib.licenses.mit;
  };
}
