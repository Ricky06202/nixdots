{ pkgs }:

let
  version = "0.2.130";
  inherit (pkgs) lib;

  runtimeLibs = with pkgs; [
    alsa-lib
    fontconfig
    libGL
    libx11
    libxcb
    libxkbcommon
    stdenv.cc.cc.lib
    udev
    vulkan-loader
    wayland
  ];

  # Dependencias para compilar mods nativos desde dentro de Horizon.
  nativeBuildDeps = with pkgs; [
    gcc
    pkg-config
  ];

  nativeBuildPkgConfig = with pkgs; [
    alsa-lib.dev
    udev.dev
  ];
in
pkgs.stdenvNoCC.mkDerivation {
  pname = "horizon-launcher";
  inherit version;

  src = pkgs.fetchurl {
    url = "https://github.com/horizon-rust/horizon/releases/download/launcher%40${version}/horizon-launcher-linux-x86_64.tar.gz";
    hash = "sha256-MtMwyXpL1SQoz/EIeRs0MGpfpAIpUBrmSbXdNp4TV0Y=";
  };

  nativeBuildInputs = [
    pkgs.autoPatchelfHook
    pkgs.makeWrapper
  ];

  buildInputs = runtimeLibs;

  sourceRoot = ".";

  installPhase = ''
    runHook preInstall
    install -Dm755 horizon-launcher "$out/bin/horizon-launcher"

    mkdir -p "$out/share/applications"
    cat > "$out/share/applications/horizon-launcher.desktop" <<EOF
[Desktop Entry]
Name=Horizon Launcher
Comment=Horizon launcher (Minecraft)
Exec=$out/bin/horizon-launcher
Icon=applications-games
Type=Application
Categories=Game;
Terminal=false
StartupWMClass=horizon-launcher
EOF
    runHook postInstall
  '';

  postFixup = ''
    wrapProgram $out/bin/horizon-launcher \
      --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath runtimeLibs} \
      --prefix PATH : ${lib.makeBinPath nativeBuildDeps} \
      --prefix PKG_CONFIG_PATH : ${lib.makeSearchPathOutput "dev" "lib/pkgconfig" nativeBuildPkgConfig}
  '';

  meta = with lib; {
    description = "Horizon launcher (Minecraft: Java Edition rewritten in Rust)";
    homepage = "https://playhorizon.dev";
    platforms = [ "x86_64-linux" ];
    mainProgram = "horizon-launcher";
  };
}
