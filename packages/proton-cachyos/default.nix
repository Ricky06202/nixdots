{ pkgs }:

# Proton-CachyOS (build "slr", para Steam Linux Runtime / umu). Se enlaza en
# ~/.config/heroic/tools/proton/ desde home/default.nix para que Heroic lo
# liste como versión de Proton. Build x86_64 genérico (no v3) para que sirva
# en todos los hosts.
pkgs.stdenvNoCC.mkDerivation rec {
  pname = "proton-cachyos";
  version = "11.0-20261204-slr";

  src = pkgs.fetchurl {
    url = "https://github.com/CachyOS/proton-cachyos/releases/download/cachyos-${version}/proton-cachyos-${version}-x86_64.tar.xz";
    hash = "sha256-FsfOWMUTeSEOgMbqkN9oi4a8rnv+OCSs99VYRGorXPk=";
  };

  dontConfigure = true;
  dontBuild = true;
  dontFixup = true; # binarios de Wine/Proton tal cual: no tocar rpaths ni strip

  installPhase = ''
    runHook preInstall
    mkdir -p $out
    cp -a . $out/
    runHook postInstall
  '';
}
