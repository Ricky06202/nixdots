{ pkgs }:

let
  version = "6.28899.6";
  inherit (pkgs) lib;

  # Dependencias runtime del .deb oficial (Electron/Chromium). Se resuelven
  # dentro del FHS env para no reescribir los ELF del binario ni de node.
  runtimeLibraries = with pkgs; [
    alsa-lib
    at-spi2-atk
    at-spi2-core
    atk
    cairo
    cups
    dbus
    expat
    gdk-pixbuf
    glib
    graphite2
    gtk3
    libappindicator-gtk3
    libdrm
    libgbm
    libglvnd
    libnotify
    pipewire
    libsecret
    libuuid
    libx11
    libxcb
    libxcomposite
    libxdamage
    libxext
    libxfixes
    libxkbcommon
    libxrandr
    libxtst
    nspr
    nss
    openssl
    pango
    stdenv.cc.cc.lib
    tpm2-tss
    udev
    wayland
    xz
  ];

  claudeUnwrapped = pkgs.stdenvNoCC.mkDerivation {
    pname = "claude-desktop-unwrapped";
    inherit version;

    src = pkgs.fetchurl {
      name = "claude-desktop_amd64.deb";
      url = "https://downloads.claude.ai/claude-desktop/apt/stable/pool/main/c/claude-desktop/claude-desktop_${version}_amd64.deb";
      hash = "sha256-fjgWAdhlcBSWQ9Uum4nCZXWrEvp4iqQf/dTMpbBjjPg=";
    };

    nativeBuildInputs = [ pkgs.dpkg ];

    dontConfigure = true;
    dontBuild = true;
    dontFixup = true;
    dontStrip = true;

    unpackPhase = ''
      runHook preUnpack
      # chrome-sandbox viene setuid; el builder de Nix no puede aplicarlo.
      # --no-same-permissions lo deja sin setuid (el sandbox de Chromium usa
      # namespaces de usuario en runtime).
      dpkg-deb --fsys-tarfile "$src" | tar -x --no-same-owner --no-same-permissions
      runHook postUnpack
    '';

    installPhase = ''
      runHook preInstall
      mkdir -p "$out/lib" "$out/bin" "$out/share"
      cp -a usr/lib/claude-desktop "$out/lib/"
      cp -a usr/bin/claude-desktop "$out/bin/"
      cp -a usr/share/applications usr/share/pixmaps usr/share/icons "$out/share/"
      runHook postInstall
    '';
  };

  launcher = pkgs.writeShellScript "claude-desktop-launcher" ''
    exec ${claudeUnwrapped}/lib/claude-desktop/claude-desktop \
      ''${WAYLAND_DISPLAY:+--ozone-platform=wayland --enable-features=WaylandWindowDecorations --enable-wayland-ime=true} \
      "$@"
  '';
in
pkgs.buildFHSEnv {
  name = "claude-desktop";
  targetPkgs = _: runtimeLibraries ++ (with pkgs; [ git xdg-utils ]);
  runScript = launcher;

  extraInstallCommands = ''
    mkdir -p "$out/share"
    cp -a ${claudeUnwrapped}/share/applications "$out/share/"
    cp -a ${claudeUnwrapped}/share/pixmaps "$out/share/"
    cp -a ${claudeUnwrapped}/share/icons "$out/share/"
  '';

  passthru = {
    inherit claudeUnwrapped;
    debianPackageSha256 = "7e381601d86570149643d52e9b89c26575ab12fa788aa41ffdd4cca5b0638cf8";
  };

  meta = {
    description = "Official Claude Desktop application for Linux (beta)";
    homepage = "https://claude.com/download";
    license = lib.licenses.unfree;
    mainProgram = "claude-desktop";
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
