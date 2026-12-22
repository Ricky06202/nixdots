{ pkgs }:

# DW-Proton (Dawn Winery): Proton-CachyOS con parches para juegos con anticheat
# ACE (Tencent). Duet Night Abyss (Epic/Heroic) solo arranca con este: con
# GE-Proton10-31 y proton-cachyos el driver ACE llama KeBugCheckEx y cierra el
# juego. Se enlaza en ~/.config/heroic/tools/proton/ desde home/default.nix.
pkgs.stdenvNoCC.mkDerivation rec {
  pname = "dwproton";
  version = "11.0-20";

  src = pkgs.fetchurl {
    url = "https://dawn.wine/dawn-winery/dwproton/releases/download/dwproton-${version}/dwproton-${version}-x86_64.tar.xz";
    hash = "sha512-kb/XldjnkBjwaQyZRNfzUZbDekZlYQ/Mm9EPR9Orgp1YxQNVruZwv6d2VxDCHLUBmH1kNkBW82efYiO6Tl45CA==";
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
