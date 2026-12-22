{ pkgs }:

# Heroic Games Launcher 3.0 beta (AppImage oficial).
# nixpkgs solo trae la estable 2.x; la 3.0 beta es la que GamingOnLinux usó
# para que Silver Palace (Epic) pase el error 108 al extraer recursos.
# Cuando la 3.0 llegue estable a nixpkgs, volver a `pkgs.heroic` y borrar esto.
let
  pname = "heroic-beta";
  version = "3.0.0-beta.3";
  src = pkgs.fetchurl {
    url = "https://github.com/Heroic-Games-Launcher/HeroicGamesLauncher/releases/download/v${version}/Heroic-${version}-linux-x86_64.AppImage";
    hash = "sha256-wnDoZfJp1DZCmvxOSdrZCe68BIxzPbGZHaikChVZHCE=";
  };
  extracted = pkgs.appimageTools.extractType2 { inherit pname version src; };
in
pkgs.appimageTools.wrapType2 {
  inherit pname version src;

  # Lo que Heroic/Proton/umu esperan encontrar en el FHS (como el paquete
  # heroic de nixpkgs).
  extraPkgs = p: with p; [
    gamemode
    gamescope
    mangohud
    xorg.setxkbmap # game-us.sh (Colemak-DH -> US en XWayland) corre dentro del FHS
    curl
    p7zip
    cabextract
    unzip
    zstd
    python3
    libgdiplus
    vulkan-loader
    pciutils
    xdg-utils
  ];

  extraInstallCommands = ''
    install -Dm444 ${extracted}/heroic.desktop $out/share/applications/heroic-beta.desktop
    substituteInPlace $out/share/applications/heroic-beta.desktop \
      --replace-fail 'Exec=AppRun %U' 'Exec=heroic-beta %U' \
      --replace-fail 'Name=Heroic Games Launcher' 'Name=Heroic Games Launcher (beta)'
    for s in 16 32 48 64 128 256 512 1024; do
      icon=${extracted}/usr/share/icons/hicolor/''${s}x''${s}/apps/heroic.png
      [ -f "$icon" ] && install -Dm444 "$icon" $out/share/icons/hicolor/''${s}x''${s}/apps/heroic.png
    done
    true
  '';
}
