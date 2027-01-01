{ config, pkgs, lib, hostName ? "laptop", cliAw, ... }:

let
  # Modelo local (host amd): Qwen3.5-4B Q6_K desde 2026-12-08 (el 2B Q8_0 fallaba
  # como agente: 0/4 vs 4/4 del 4B creando src/routes/+page.svelte). Antes del 2B:
  # Qwen3.5-9B Q4_K_M, unico modelo desde 2026-12-03; borrado el 2026-12-08 junto con
  # los demas GGUF de ~/Dev/models). Alias qwen-4b (renombrado en todos los clientes).
  # 4B Q6_K medido 2026-12-08 (ROCm): ~51 tok/s (37 con 70k de prompt), pp ~900 t/s,
  # ctx 65536 -> ~7.3 de 8 GB con vision en GPU + voxtype. Con 131072 llega a 7.85 GB
  # y derrama a GTT; con 196608+ no arranca. Q6_K porque en modelos chicos Q4 pierde mas.
  # (2B Q8_0: ~88 tok/s, ctx 262144 en ~6.7 GB.)
  # Notas del 9B: Hibrido DeltaNet (solo 8/32 capas con KV); corre en ROCm
  # (gfx1102): ~38 tok/s y ~1000 t/s de prefill, ctx 65536 con VRAM ~7.5 GB.
  # En Vulkan las capas DeltaNet iban lentas (16 tok/s, 209 t/s de prefill). Spark (58 tok/s) se
  # reemplazo por preferir un solo modelo mas capaz; Qwen3.5-4B midio ~21 tok/s,
  # casi igual, por eso el 9B. Cambiar aqui para probar otro GGUF (debe existir
  # en ~/Dev/models) y aplicar rebuild.
  # Se borraron gemma-3-4b-it, granite-4.1-3b y Qwen3-Coder 30B (MoE a 20 tok/s).
  chatModel = "Qwen3.5-4B-Q6_K.gguf";
  chatAlias = "qwen-4b";
  # Vision: proyector multimodal en GPU (+0.6 GB VRAM): imagen 1080p ~4 s.
  # (Con el 9B iba en CPU con --no-mmproj-offload: ~36 s por imagen.)
  chatMmproj = "Qwen3.5-4B-mmproj-F16.gguf";
in
{
  # Caelestia: usar ~/Imágenes/wallpapers como carpeta de fondos
  home.sessionVariables = {
    CAELESTIA_WALLPAPERS_DIR = "$HOME/Imágenes/wallpapers";
    GTK_THEME = "Colloid-Dark";
    QT_IM_MODULE = "xim";
    XMODIFIERS = "@im=none";
    GTK_IM_MODULE = "xim";
    # Editor por defecto = VS Code (GUI). --wait lo hace síncrono para git commit.
    # OJO: requiere sesión gráfica; en TTY puro exportate EDITOR=nvim a mano.
    EDITOR = "code --wait";
    VISUAL = "code --wait";
  };

  # core.editor manda sobre EDITOR para todo lo que pase por git.
  programs.git = {
    enable = true;
    settings = {
      core.editor = "code --wait";
    };
  };

  # ~/.local/bin en PATH (para nini y otros scripts locales)
  home.sessionPath = [ "$HOME/.local/bin" ];

  # Config de Caelestia. Se instalan como archivos REALES (editables)
  # porque Caelestia los escribe en runtime; un symlink de home-manager
  # causaría "Failed to write config".
  # idle.timeouts VACIO: la pantalla ya NO se apaga ni bloquea sola. Antes
  # tenia lock(3m)+dpms(5m); apagar por inactividad era molesto (leer sin
  # teclear = pantalla negra). Ahora la pantalla solo se apaga al bloquear a
  # mano (SUPER+L -> lock-screen.sh: lock + dpms off tras 3s). Suspend e
  # hibernate quedan manuales (menu de sesion o "apaga la PC" por Discord).
  home.activation.writeCaelestiaConfig = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    mkdir -p "$HOME/.config/caelestia"
    cat > "$HOME/.config/caelestia/shell.json" << 'CAEL_EOF'
{
  "services": {
    "useTwelveHourClock": false
  },
  "bar": {
    "clock": {
      "showDate": true
    }
  },
  "general": {
    "idle": {
      "lockBeforeSleep": true,
      "inhibitWhenAudio": true,
      "timeouts": []
    }
  }
}
CAEL_EOF

    if [ ! -f "$HOME/.config/caelestia/cli.json" ]; then
      printf '{"theme":{"enableGtk":false}}\n' > "$HOME/.config/caelestia/cli.json"
    fi

    mkdir -p "$HOME/.config/xsettingsd"
    cat > "$HOME/.config/xsettingsd/xsettingsd.conf" << 'XS_EOF'
Gtk/ThemeName "Colloid-Dark"
Gtk/IconThemeName "Colloid-Dark"
Gtk/CursorThemeName "Bibata-Modern-Classic"
Net/ThemeName "Colloid-Dark"
Net/IconThemeName "Colloid-Dark"
XS_EOF
  '';

  # nini — crear directorio de config y placeholder de API key
  home.activation.writeNiniConfig = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    mkdir -p "$HOME/.config/nini"
    if [ ! -f "$HOME/.config/nini/api.key" ]; then
      echo "# pega tu API key de DeepSeek aqui (una linea)" > "$HOME/.config/nini/api.key"
      chmod 600 "$HOME/.config/nini/api.key"
    fi
  '';

  # RustDesk — keyboard layout fix. Se escribe SOLO la primera vez (si falta):
  # RustDesk guarda aquí sus dispositivos recientes/remembered y un rebuild
  # sobrescribiéndolo los borraría.
  home.activation.writeRustDeskConfig = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    mkdir -p "$HOME/.config/rustdesk"
    if [ ! -f "$HOME/.config/rustdesk/RustDesk_local.toml" ]; then
      cat > "$HOME/.config/rustdesk/RustDesk_local.toml" << 'RUSTEOF'
remote_id =
kb_layout_type = universal
size = [0, 0, 1826, 1036]
fav = []

[options]

[ui_flutter]
RUSTEOF
    fi
  '';

  # Programa zellij
  programs.zellij = {
    enable = true;
    enableBashIntegration = true;
  };

  # Config de wezterm
  xdg.configFile."wezterm/wezterm.lua".source = ./dotfiles/wezterm.lua;

  # Config de zellij
  xdg.configFile."zellij/config.kdl" = {
    source = ./dotfiles/zellij/config.kdl;
    force = true;
  };

  # Zsh con plugins (shell moderno)
  programs.zsh = {
    enable = true;
    enableCompletion = true;
    autosuggestion.enable = true;
    syntaxHighlighting.enable = true;
    # oh-my-zsh: framework con plugins útiles y completion case-insensitive.
    # Sin theme para conservar el prompt custom. Highlight/autosuggest/zoxide
    # ya están activos por home-manager aparte (no duplicar como plugins).
    oh-my-zsh = {
      enable = true;
      theme = "";
      plugins = [
        "git"              # aliases de git (gst, gco, gd...)
        "sudo"             # ESC ESC antepone sudo al comando anterior
        "extract"          # `extract archivo.*` descomprime cualquier formato
        "colored-man-pages" # man pages con colores
        "dirhistory"       # Alt+flechas para navegar historial de directorios
        "jsontools"        # pipes JSON: pp_json, is_json, urlencode_json...
        "copypath"         # copia la ruta del cwd al portapapeles
      ];
    };
    shellAliases = {
      # NOTA: NO poner alias `z` aqui — pisaria la funcion z de zoxide
      # (`zoxide init zsh` abajo), que es la que SI hace el salto de directorio.
      gs = "git status";
      ga = "git add";
      gc = "git commit";
      gp = "git push";
      gl = "git log --oneline";
      ls = "ls --color=auto";
      ll = "ls -la";
      nv = "nvim";
      # update: avanza el lock, actualiza el deb de ChatGPT (URL /latest), reconstruye y actualiza flatpaks
      update = "cd /home/ricky/Dev/nixdots && nix flake update && ./packages/chatgpt-official/update.sh && sudo nixos-rebuild switch --flake /home/ricky/Dev/nixdots#${hostName} && flatpak update -y --noninteractive";
      # upgrade: solo reconstruye con el lock actual (sin actualizar inputs)
      upgrade = "sudo nixos-rebuild switch --flake /home/ricky/Dev/nixdots#${hostName}";
      # clean: borra generaciones viejas y basura del store (usuario + sistema),
      # runtime sin usar de flatpak y journals antiguos. OJO: quita el rollback
      # a generaciones anteriores; no toca /nix/store en uso ni archivos de casa.
      clean = "nix-collect-garbage -d && sudo nix-collect-garbage -d && flatpak uninstall --unused -y && sudo journalctl --vacuum-size=200M";
    };
    initContent = ''
      # zoxide: z (saltar a directorios frecuentes)
      eval "$(zoxide init zsh)"
      # fzf
      eval "$(fzf --zsh)"

      # ytdl: wrapper de yt-dlp (el "spotdl" de YouTube).
      #   ytdl <url>                     -> mejor video+audio a ~/Downloads
      #   ytdl "ytsearch5:query"        -> los 5 primeros resultados de una busqueda
      #   ytdl --mp3 <url>              -> solo audio en MP3 (mismo flujo que spotdl)
      #   ytdl --subs <url>             -> ademas descarga subtitulos (es/en)
      # Si YouTube responde "Sign in to confirm you're not a bot", usar
      # `ytdl --cookies-from-browser firefox <url>`.
      ytdl() {
        local fmt="bv*+ba/b" extra=()
        while [[ "$1" == "--mp3" || "$1" == "--subs" ]]; do
          case "$1" in
            --mp3)
              fmt="bestaudio/best"
              extra+=( -x --audio-format mp3 --audio-quality 0 --embed-thumbnail )
              ;;
            --subs)
              # OJO: el endpoint de subtitulos de YouTube (timedtext) se
              # rate-limita aparte y devuelve 429 con facilidad; en esta version
              # ese error es FATAL y cancela el video entero. Por eso los subs
              # son opt-in y no el default.
              extra+=( --write-subs --write-auto-subs
                       --sub-langs "es.*,en.*,es-orig,en-orig" --embed-subs )
              ;;
          esac
          shift
        done
        command yt-dlp \
          -f "$fmt" \
          ''${extra[@]} \
          --merge-output-format mkv \
          -o "$HOME/Downloads/%(uploader,artist)s - %(title).180B [%(id)s].%(ext)s" \
          --embed-metadata --embed-thumbnail --embed-chapters \
          --no-overwrites \
          --sleep-requests 1 --sleep-interval 5 \
          --retries 10 --fragment-retries 10 --extractor-retries 3 \
          --retry-sleep "http:exp=1:20" --retry-sleep "extractor:exp=1:10" \
          "$@"
      }
      # Prompt personalizado
      export PROMPT='%F{cyan}%n@%m%f:%F{green}%~%f %F{yellow}❯%f '
      export RPROMPT='%(?.%F{green}✓.%F{red}✗)%f'
    '';
  };

  # Paquetes del shell
  home.packages = with pkgs; [
    (if hostName == "amd" then voxtype-vulkan else voxtype) # dictado por voz (ver servicio voxtype)
    cliAw # CLI de Caelestia (colores/material-you/wallpapers) para scripts externos
    zoxide
    fzf
    ripgrep
    xdg-desktop-portal # portal principal (captura de pantalla/ventana)
    xdg-desktop-portal-hyprland # implementación de captura para Hyprland
    freecad # CAD 3D paramétrico
    yt-dlp # descarga de YouTube (y 1000 sitios más); el wrapper `ytdl` de .zshrc lo endulza
    jellyfin-desktop # cliente de Jellyfin (ver el servidor desde el PC)
    motrix # gestor de descargas (HTTP/FTP/torrent/magnet)
    (pkgs.callPackage ../packages/horizon-launcher { }) # Horizon launcher (Minecraft)
    (pkgs.callPackage ../packages/claude-desktop { }) # Claude Desktop oficial (beta Linux, .deb empaquetado)
    (pkgs.callPackage ../packages/heroic-beta { }) # Heroic 3.0 beta: Silver Palace (error 108 en el launcher de Epic)
    # Feishin CON aceleracion GPU a proposito: con --disable-gpu, Electron 43 en
    # Wayland nunca dispara ready-to-show y la ventana no aparece al iniciar
    # (habia que abrirlo dos veces). Cuesta ~100 MiB de VRAM en reposo.
    feishin # cliente de escritorio para Navidrome/Subsonic (Jellyfin de música)
    libnotify # notify-send para la acción "Montar imagen" de Nemo y scripts
    dconf   # necesario para forzar tema GTK en home.activation
    zenity  # diálogos para "Extraer RAR"
  ];

  # Config de Nemo (file manager): sort por fecha descendente, sin carpetas primero
  dconf.settings = {
    "org/nemo/preferences" = {
      "sort-directories-first" = false;
      "sort-favorites-first" = false;
      "default-sort-column" = "mtime";
      "default-sort-order" = "reverse";
      # Nemo no genera miniatura de imágenes mayores que thumbnail-limit
      # (por defecto 1 MB = 1048576), así que los PNG/screenshots grandes
      # salían con icono genérico y en el preview no había miniatura. 50 MB
      # cubre capturas 4K/8K sin que Nemo se coma la RAM con archivos absurdos.
      "thumbnail-limit" = lib.hm.gvariant.mkUint64 52428800;
    };

    # "Abrir en terminal" de Nemo usa este esquema (cinnamon-desktop).
    # Sin esto cae al default (gnome-terminal), que no está instalado.
    "org/cinnamon/desktop/applications/terminal" = {
      exec = "xdg-terminal-exec";
      exec-arg = "--";
    };
  };

  home.activation.nemoBookmarks = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    bookmarks="$HOME/.config/gtk-3.0/bookmarks"
    if [ -L "$bookmarks" ] || [ ! -e "$bookmarks" ]; then
      mkdir -p "$(dirname "$bookmarks")"
      rm -f "$bookmarks"
      cat > "$bookmarks" <<'EOF'
file:///home/ricky/Downloads Downloads
file:///home/ricky/Documents Documents
file:///home/ricky/Dev Dev
file:///home/ricky/Games Games
file:///mnt/flix Flix
file:///mnt/familia Familia
EOF
    fi
  '';

  # Aplicaciones predeterminadas: sin esto, xdg-open agarra al primer .desktop
  # que se registra (VSCode abre carpetas, PrismLauncher los zip, Firefox las imágenes).
  # VS Code es el editor por defecto: el comodin text/* lo elige para TODO texto/código
  # (VS Code solo declara text/plain en su .desktop; sin comodin los .py/.nix/.md
  # caían en otra app por orden de registro). Las claves exactas (text/html=Firefox)
  # ganan al comodin, asi el navegador no se ve afectado.
  xdg.mimeApps = {
    enable = true;
    defaultApplications = let
      # En amd, documentos → suite ArtCraft (Flatpak de usuario); LibreOffice
      # queda de respaldo en los hosts que lo instalan.
      craft = app: lo:
        lib.optional (hostName == "amd") "ai.storyteller.${app}.desktop" ++ [ lo ];
    in {
      # Navegador por defecto → Firefox (el "principal" del repo). Sin estas
      # 3 claves xdg-open agarra el primer .desktop con x-scheme-handler que
      # encuentra en el perfil (antes cayó en chromium por accidente).
      "x-scheme-handler/http" = [ "firefox.desktop" ];
      "x-scheme-handler/https" = [ "firefox.desktop" ];
      "text/html" = [ "firefox.desktop" ];
      # Archivos/carpetas
      "inode/directory" = [ "nemo.desktop" ];
      # Texto y código → VS Code (comodin: cubre .py .js .md .nix .toml, etc)
      "text/*" = [ "code.desktop" ];
      "application/json" = [ "code.desktop" ];
      # Imágenes → Loupe
      "image/png" = [ "org.gnome.Loupe.desktop" ];
      "image/jpeg" = [ "org.gnome.Loupe.desktop" ];
      "image/gif" = [ "org.gnome.Loupe.desktop" ];
      "image/webp" = [ "org.gnome.Loupe.desktop" ];
      "image/svg+xml" = [ "org.gnome.Loupe.desktop" ];
      # PdfCraft está instalado como Flatpak de usuario en amd.
      "application/pdf" = lib.optional (hostName == "amd") "ai.storyteller.pdfcraft.desktop"
        ++ [ "okularApplication_pdf.desktop" "org.kde.okular.desktop" ];
      # Documentos de oficina → ArtCraft en amd, si no LibreOffice (writer/calc/impress).
      # OJO: en 26.8 los .desktop se llaman writer/calc/impress.desktop, sin el
      # prefijo "libreoffice-".
      "application/vnd.openxmlformats-officedocument.wordprocessingml.document" = craft "wordcraft" "writer.desktop";
      "application/msword" = craft "wordcraft" "writer.desktop";
      "application/rtf" = craft "wordcraft" "writer.desktop";
      "application/vnd.oasis.opendocument.text" = craft "wordcraft" "writer.desktop";
      "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" = craft "gridcraft" "calc.desktop";
      "application/vnd.ms-excel" = craft "gridcraft" "calc.desktop";
      "application/vnd.oasis.opendocument.spreadsheet" = craft "gridcraft" "calc.desktop";
      "text/csv" = craft "gridcraft" "calc.desktop";
      "application/vnd.openxmlformats-officedocument.presentationml.presentation" = craft "deckcraft" "impress.desktop";
      "application/vnd.ms-powerpoint" = craft "deckcraft" "impress.desktop";
      "application/vnd.oasis.opendocument.presentation" = [ "impress.desktop" ];
      # Modelos 3D → F3D. Los .desktop "plugin" son los que declaran MimeType
      # (el f3d.desktop pelado no trae ninguno); el plugin importa el formato:
      # native = mallas (stl/obj/ply/gltf), assimp = 3mf/fbx/dae/off, occt =
      # CAD (step/iges/brep), usd = usd/usdz. .FCStd se deja en FreeCAD.
      "model/stl" = [ "f3d-plugin-native.desktop" ];
      "model/obj" = [ "f3d-plugin-native.desktop" ];
      "application/vnd.ply" = [ "f3d-plugin-native.desktop" ];
      "model/gltf-binary" = [ "f3d-plugin-native.desktop" ];
      "model/gltf+json" = [ "f3d-plugin-native.desktop" ];
      "application/vnd.3ds" = [ "f3d-plugin-native.desktop" ];
      "application/vnd.vtk" = [ "f3d-plugin-native.desktop" ];
      "model/vrml" = [ "f3d-plugin-native.desktop" ];
      "model/3mf" = [ "f3d-plugin-assimp.desktop" ];
      "application/vnd.fbx" = [ "f3d-plugin-assimp.desktop" ];
      "application/vnd.dae" = [ "f3d-plugin-assimp.desktop" ];
      "application/vnd.off" = [ "f3d-plugin-assimp.desktop" ];
      "image/vnd.dxf" = [ "f3d-plugin-assimp.desktop" ];
      "model/step" = [ "f3d-plugin-occt.desktop" ];
      "application/vnd.step" = [ "f3d-plugin-occt.desktop" ];
      "model/iges" = [ "f3d-plugin-occt.desktop" ];
      "application/vnd.brep" = [ "f3d-plugin-occt.desktop" ];
      "application/vnd.usd" = [ "f3d-plugin-usd.desktop" ];
      "model/vnd.usda" = [ "f3d-plugin-usd.desktop" ];
      "model/vnd.usdz+zip" = [ "f3d-plugin-usd.desktop" ];
      # Comprimidos → File Roller (y "Extraer aquí" de Nemo)
      "application/zip" = [ "org.gnome.FileRoller.desktop" ];
      "application/x-compressed-tar" = [ "org.gnome.FileRoller.desktop" ];
      "application/x-tar" = [ "org.gnome.FileRoller.desktop" ];
      "application/gzip" = [ "org.gnome.FileRoller.desktop" ];
      "application/x-7z-compressed" = [ "org.gnome.FileRoller.desktop" ];
      "application/vnd.rar" = [ "org.gnome.FileRoller.desktop" ];
      # Ejecutables Windows (.exe) → Wine
      "application/x-msdownload" = [ "wine.desktop" ];
      "application/vnd.microsoft.portable-executable" = [ "wine.desktop" ];
      "application/x-ms-dos-executable" = [ "wine.desktop" ];
      # Video/Audio → mpv
      "video/mp4" = [ "mpv.desktop" ];
      "video/x-matroska" = [ "mpv.desktop" ];
      "video/webm" = [ "mpv.desktop" ];
      "audio/mpeg" = [ "mpv.desktop" ];
      "audio/mp4" = [ "mpv.desktop" ];
    };
  };

  # "Abrir en terminal" de Nemo usa org.cinnamon.desktop.default-applications.terminal
  # (configurado abajo en dconf.settings) apuntando a xdg-terminal-exec.
  # xdg-terminal-exec solo considera terminales con X-TerminalArgExec, y el
  # .desktop de WezTerm no lo declara -> caía en xterm (o fallaba si el
  # paquete ni estaba instalado). Sobrescribimos el entry con la clave que
  # espera el estándar y forzamos WezTerm como predeterminado.
  xdg.desktopEntries."org.wezfurlong.wezterm" = {
    name = "WezTerm";
    genericName = "Terminal Emulator";
    comment = "Wez's Terminal Emulator";
    exec = "wezterm start --cwd .";
    icon = "org.wezfurlong.wezterm";
    terminal = false;
    categories = [
      "System"
      "TerminalEmulator"
      "Utility"
    ];
    settings = {
      TryExec = "wezterm";
      StartupWMClass = "org.wezfurlong.wezterm";
      Keywords = "shell;prompt;command;commandline;cmd;";
      "X-TerminalArgExec" = "--";
    };
  };

  xdg.configFile."xdg-terminals.list".text = ''
    org.wezfurlong.wezterm.desktop
  '';

  # Acceso directo "Abrir con Wine" para ejecutar .exe con doble clic.
  xdg.desktopEntries.wine = {
    name = "Wine";
    comment = "Ejecuta programas de Windows";
    exec = "wine %f";
    icon = "wine";
    categories = [ "Utility" ];
    mimeType = [
      "application/x-msdownload"
      "application/vnd.microsoft.portable-executable"
      "application/x-ms-dos-executable"
    ];
    terminal = false;
  };

  # Acceso directo "Abrir con Proton" para ejecutar .exe con el Proton de Steam.
  xdg.desktopEntries.proton = {
    name = "Proton";
    comment = "Ejecuta programas de Windows con el Proton de Steam";
    exec = "proton-run %f";
    icon = "steam";
    categories = [ "Utility" ];
    mimeType = [
      "application/x-msdownload"
      "application/vnd.microsoft.portable-executable"
      "application/x-ms-dos-executable"
    ];
    terminal = false;
  };

  home.file.".local/bin/proton-run" = {
    executable = true;
    text = ''
      #!/usr/bin/env bash
      set -euo pipefail
      export PATH="${pkgs.python3}/bin:$PATH"

      if [ "$#" -lt 1 ]; then
        echo "Uso: proton-run archivo.exe [args]" >&2
        exit 1
      fi

      exe="$1"
      shift
      if [ ! -f "$exe" ]; then
        echo "No existe: $exe" >&2
        exit 1
      fi

      steam="$HOME/.steam/steam"
      if [ -x "$steam/steamapps/common/Proton - Experimental/proton" ]; then
        proton="$steam/steamapps/common/Proton - Experimental/proton"
      elif [ -x "$steam/steamapps/common/Proton 9.0 (Beta)/proton" ]; then
        proton="$steam/steamapps/common/Proton 9.0 (Beta)/proton"
      else
        echo "No encontré Proton en $steam/steamapps/common" >&2
        exit 1
      fi

      base="$(basename "$exe")"
      prefix="$HOME/.local/share/proton-prefixes/''${base%.*}"
      mkdir -p "$prefix"

      export STEAM_COMPAT_CLIENT_INSTALL_PATH="$steam"
      export STEAM_COMPAT_DATA_PATH="$prefix"
      export SteamAppId=0
      export SteamGameId=0

      exec "$HOME/.config/hypr/game-us.sh" "$proton" run "$exe" "$@"
    '';
  };

  home.file.".local/share/nemo/actions/proton-run.nemo_action" = {
    text = ''
      [Nemo Action]
      Name=Ejecutar con Proton
      Comment=Ejecutar .exe con el Proton de Steam
      Exec=proton-run %F
      Icon-Name=steam
      Selection=s
      Extensions=exe;msi;bat;cmd;
      Quote=double
    '';
  };

  home.file.".local/bin/rar-extract" = {
    executable = true;
    text = ''
      #!/usr/bin/env bash
      set -euo pipefail

      if [ "$#" -lt 1 ]; then
        echo "Uso: rar-extract archivo.rar" >&2
        exit 1
      fi

      archive="$1"
      if [ ! -f "$archive" ]; then
        zenity --error --text="No existe: $archive"
        exit 1
      fi

      # El destino conserva el nombre sin la extensión final (.rar, .RAR, etc.)
      dest="$(dirname "$archive")/$(basename "''${archive%.*}")"
      mkdir -p "$dest"

      log="$(mktemp)"
      trap 'rm -f "$log"' EXIT

      # Primero probamos SIN contraseña: la mayoría de RAR no está cifrado.
      # Antes se pedía clave siempre, y con la clave vacía unrar fallaba.
      if unrar t -p- "$archive" >"$log" 2>&1; then
        if unrar x -p- "$archive" "$dest/" >"$log" 2>&1; then
          zenity --info --text="Extraído en:\n$dest"
        else
          zenity --error --text="No se pudo extraer:\n$(tail -n 20 "$log")"
        fi
        exit 0
      fi

      # Si el archivo está dañado o no es un RAR, no tiene sentido pedir clave.
      if grep -qiE 'is not RAR archive|Cannot open' "$log"; then
        zenity --error --text="No es un RAR válido:\n$(tail -n 20 "$log")"
        exit 1
      fi

      # Está cifrado: pedir la contraseña y reintentar hasta que sea correcta.
      while :; do
        if ! password="$(zenity --password --title="Contraseña del RAR")"; then
          exit 1
        fi
        if [ -z "$password" ]; then
          zenity --error --text="La contraseña no puede estar vacía."
          continue
        fi
        if unrar t -p"$password" "$archive" >"$log" 2>&1; then
          break
        fi
        zenity --error --text="Contraseña incorrecta."
      done

      if unrar x -p"$password" "$archive" "$dest/" >"$log" 2>&1; then
        zenity --info --text="Extraído en:\n$dest"
      else
        zenity --error --text="No se pudo extraer:\n$(tail -n 20 "$log")"
      fi
    '';
  };

  home.file.".local/share/nemo/actions/zip-extract.nemo_action" = {
    text = ''
      [Nemo Action]
      Name=Extraer aquí
      Comment=Extrae el ZIP en la carpeta actual
      Exec=file-roller --extract-here %F
      Icon-Name=package-x-generic
      Selection=s
      Extensions=zip;
      Quote=double
    '';
  };

  # Comprimir: file-roller --add abre su diálogo (nombre, formato, contraseña)
  home.file.".local/share/nemo/actions/compress.nemo_action" = {
    text = ''
      [Nemo Action]
      Name=Comprimir…
      Comment=Crea un comprimido con los elementos seleccionados
      Exec=file-roller --add %F
      Icon-Name=package-x-generic
      Selection=notnone
      Extensions=any;
      Quote=double
    '';
  };

  home.file.".local/share/nemo/actions/rar-extract.nemo_action" = {
    text = ''
      [Nemo Action]
      Name=Extraer RAR
      Comment=Extrae un RAR (contraseña solo si está cifrado)
      Exec=rar-extract %F
      Icon-Name=package-x-generic
      Selection=s
      Extensions=rar;
      Quote=double
    '';
  };

  home.file.".local/bin/mount-iso.sh" = {
    executable = true;
    source = ./dotfiles/nemo/mount-iso.sh;
  };

  home.file.".local/share/nemo/actions/mount-iso.nemo_action" = {
    source = ./dotfiles/nemo/mount-iso.nemo_action;
  };

  home.file.".local/bin/unmount-iso.sh" = {
    executable = true;
    source = ./dotfiles/nemo/unmount-iso.sh;
  };

  home.file.".local/share/nemo/actions/unmount-iso.nemo_action" = {
    source = ./dotfiles/nemo/unmount-iso.nemo_action;
  };

  home.file.".local/bin/copy-path.sh" = {
    executable = true;
    source = ./dotfiles/nemo/copy-path.sh;
  };

  home.file.".local/share/nemo/actions/copy-path.nemo_action" = {
    source = ./dotfiles/nemo/copy-path.nemo_action;
  };

  # Config de Hyprland (force: sobrescribe los archivos manuales existentes).
  # La cabecera de monitores es POR HOST: en amd los puertos del laptop
  # (HDMI-A-2/eDP-1) no existen y rompen el arranque. El cuerpo de
  # hyprland.lua es compartido y no debe declarar monitores.
  xdg.configFile."hypr/hyprland.lua" = {
    text = ''
      ${builtins.readFile ./dotfiles/hypr/${if hostName == "amd" then "monitors-amd.lua" else "monitors-laptop.lua"}}

      ${builtins.readFile ./dotfiles/hypr/hyprland.lua}
    '';
    force = true;
  };

  # MangoHUD: overlay de rendimiento con FPS limit a 30 (reduce calor)
  xdg.configFile."MangoHUD/MangoHUD.conf" = {
    source = if hostName == "laptop" then ./dotfiles/mangohud/MangoHUD-laptop.conf else ./dotfiles/mangohud/MangoHUD-amd.conf;
    force = true;
  };

  # Tema GTK (Colloid-dark en vez de adw-gtk3-dark que ignora CSS custom)
  gtk = {
    enable = true;
    theme = {
      name = "Colloid-Dark";
      package = pkgs.colloid-gtk-theme;
    };
    iconTheme = {
      name = "Colloid-Dark";
      package = pkgs.colloid-gtk-theme;
    };
    font = {
      name = "Sans";
      size = 11;
    };
  };
  xdg.configFile."hypr/hyprland.conf" = {
    source = ./dotfiles/hypr/hyprland.conf;
    force = true;
  };
  xdg.configFile."hypr/hypridle.conf" = {
    source = ./dotfiles/hypr/hypridle.conf;
    force = true;
  };
  xdg.configFile."hypr/hyprlock.conf" = {
    source = ./dotfiles/hypr/hyprlock.conf;
    force = true;
  };
  xdg.configFile."hypr/hyprpaper.conf" = {
    source = ./dotfiles/hypr/hyprpaper.conf;
    force = true;
  };

  # Wallpapers versionados (carpeta entera): los estáticos que Caelestia bajó
  # por ID (~/Imágenes/wallpapers) y el live wallpaper mp4. Se declaran en el
  # repo para no perderlos al reinstalar; home-manager los hace symlinks al
  # store. Para añadir más solo hay que copiarlos a ./assets/wallpapers/
  # (añadir archivos nuevos en la carpeta lanza el rebuild sin tocar la config).
  home.file."Imágenes/wallpapers" = {
    source = ./assets/wallpapers;
    force = true;
  };

  # Scripts de Hyprland
  home.file.".config/hypr/autostart.sh" = {
    source = ./dotfiles/hypr/autostart.sh;
    executable = true;
    force = true;
  };
  # session-action.sh: lo enlazan los binds SUPER+CTRL+ESC / SUPER+CTRL+R de
  # hyprland.lua (poweroff/reboot). NO quitar el registro o los binds quedan
  # apuntando a un archivo inexistente.
  home.file.".config/hypr/session-action.sh" = {
    source = ./dotfiles/hypr/session-action.sh;
    executable = true;
    force = true;
  };
  home.file.".config/hypr/warmup.sh" = {
    source = ./dotfiles/hypr/warmup.sh;
    executable = true;
    force = true;
  };
  home.file.".config/hypr/monitor-watch.sh" = {
    source = ./dotfiles/hypr/monitor-watch.sh;
    executable = true;
    force = true;
  };
  home.file.".config/hypr/wallpaper-pick.sh" = {
    source = ./dotfiles/hypr/wallpaper-pick.sh;
    executable = true;
    force = true;
  };
  home.file.".config/hypr/rotate-wallpaper.sh" = {
    source = ./dotfiles/hypr/rotate-wallpaper.sh;
    executable = true;
    force = true;
  };
  home.file.".config/hypr/lock-screen.sh" = {
    source = ./dotfiles/hypr/lock-screen.sh;
    executable = true;
    force = true;
  };
  home.file.".config/hypr/game-us.sh" = {
    source = ./dotfiles/hypr/game-us.sh;
    executable = true;
    force = true;
  };

  # Proton-CachyOS para Heroic: aparece en Ajustes del juego > Versión de Proton.
  # Enlace al store (solo lectura): Proton escribe en el prefijo, no en su carpeta.
  home.file.".config/heroic/tools/proton/proton-cachyos" =
    let protonCachy = pkgs.callPackage ../packages/proton-cachyos { };
    in { source = protonCachy; };
  # DW-Proton: necesario para Duet Night Abyss (anticheat ACE).
  home.file.".config/heroic/tools/proton/dwproton" =
    let dwproton = pkgs.callPackage ../packages/dwproton { };
    in { source = dwproton; };
  home.file.".config/hypr/steam-launcher.sh" = {
    source = ./dotfiles/hypr/steam-launcher.sh;
    executable = true;
    force = true;
  };
  home.file.".local/bin/nini" = {
    source = ./scripts/nini;
    executable = true;
    force = true;
  };

  # Entorno de OpenCode por completo — config, instrucciones globales, agente,
  # comando y skills. EL CONTEXTO que opencode carga en cada chat nuevo vive aquí
  # (repo público, sin secretos). La API key NO va aquí: se guarda aparte en
  # ~/.local/share/opencode/auth.json (secreto, local).
  # VS Code / Copilot: enlaces EDITABLES al repo (mkOutOfStoreSymlink), porque
  # VS Code reescribe estos archivos desde su UI (Manage Language Models, MCP);
  # sus cambios quedan como diff en nixdots. Ruta fija ~/Dev/nixdots.
  # - chatLanguageModels.json: Qwen local via llama-think-proxy (:8092),
  #   vision, selector de razonamiento none/high. apiKey es relleno, no secreto.
  # - prompts/qwen-local.agent.md: agente "Qwen Local" con pocas tools.
  # - mcp.json: busqueda web con Exa (publico, sin clave), igual que opencode.
  home.file.".config/Code/User/chatLanguageModels.json" = lib.mkIf (hostName == "amd") {
    source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/Dev/nixdots/home/dotfiles/vscode/chatLanguageModels.json";
    force = true;
  };
  home.file.".config/Code/User/prompts/qwen-local.agent.md" = lib.mkIf (hostName == "amd") {
    source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/Dev/nixdots/home/dotfiles/vscode/prompts/qwen-local.agent.md";
    force = true;
  };
  home.file.".config/Code/User/mcp.json" = {
    source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/Dev/nixdots/home/dotfiles/vscode/mcp.json";
    force = true;
  };

  home.file.".config/opencode/opencode.jsonc" = {
    source = ./dotfiles/opencode/opencode.jsonc;
    force = true;
  };
  home.file.".config/opencode/INSTRUCTIONS.md" = {
    source = ./dotfiles/opencode/INSTRUCTIONS.md;
    force = true;
  };
  home.file.".config/opencode/agent/nixos.md" = {
    source = ./dotfiles/opencode/agent/nixos.md;
    force = true;
  };
  # Agente para el coder local (Qwen3-Coder). Va en `agents/` (plural): la ruta
  # canónica de V2; `agent/` (singular, arriba) es la de V1 y sigue leyéndose.
  home.file.".config/opencode/agents/local-dev.md" = {
    source = ./dotfiles/opencode/agents/local-dev.md;
    force = true;
  };
  home.file.".config/opencode/command/rebuild.md" = {
    source = ./dotfiles/opencode/command/rebuild.md;
    force = true;
  };
  # Script que disparan los timers de recordatorios (skill `memory`).
  # La DATA de la memoria (~/.config/opencode/memory/) NO se declara aquí:
  # es personal y sobrevive rebuilds intacta.
  home.file.".local/bin/reminder-fire.sh" = {
    source = ./dotfiles/opencode/scripts/reminder-fire.sh;
    executable = true;
    force = true;
  };

  # Skills de OpenCode — todas las del repo se despliegan (públicas, sin secretos).
  home.file.".config/opencode/skills" = {
    source = ./dotfiles/opencode/skills;
    recursive = true;
    force = true;
  };

  home.stateVersion = "26.05";

  # Rotación automática de wallpaper cada hora (con jitter ±15 min para no
  # ser mecánico). Importa el entorno de Hyprland vía el wrapper y recarga
  # Caelestia + WezTerm en caliente (el watch del scheme corre dentro de wezterm).
  systemd.user.services."rotate-wallpaper" = {
    Unit.Description = "Rota el wallpaper de Caelestia";
    Service = {
      Type = "oneshot";
      ExecStart = "${pkgs.bash}/bin/bash ${./dotfiles/hypr/rotate-wallpaper.sh}";
    };
    Install = {
      WantedBy = [ "default.target" ];
    };
  };

  systemd.user.timers."rotate-wallpaper" = {
    Unit.Description = "Timer de rotación de wallpaper";
    Timer = {
      OnCalendar = "hourly";
      RandomizedDelaySec = "15min";
      Persistent = true;
    };
    Install = {
      WantedBy = [ "timers.target" ];
    };
  };

  # --- Modelo local (solo host amd) --------------------------------------
  # Decision del usuario (2026-11-17): el modelo arranca APAGADO. Se prende a
  # mano con `local-ai chat` o el toggle de Caelestia (`ia-toggle`), y se apaga
  # con `local-ai off`. Asi la GPU queda libre para jugar/streaming por defecto.
  # (Historico) Qwen3.5-2B Q8_0 (2026-12-08): ctx 262144 (su nativo; solo 6/24 capas con KV,
  # ~6 KB/token en q8_0) y vision en GPU. Medido con escritorio + voxtype:
  # ~6.7 de 8 GB de VRAM; tg 87 tok/s (71 con 70k de prompt), pp ~2600 t/s,
  # imagen 1080p ~4 s (28 s con el mmproj en CPU). -ub 1024 no gana nada.
  # Notas del 9B (historicas):
  # Coste si esta prendido: ~7.5-7.7 de los 8 GB de VRAM tomados (ROCm).
  # Backend ROCm solo para gfx1102 (decision 2026-12-03): pp ~1023 t/s y tg
  # ~38 tok/s contra 209/16 en Vulkan; usa ~560 MB mas de VRAM, margen ~500 MB.
  # rocmGpuTargets debe ser lista. Contexto 65536 (mas contexto para opencode).
  # Referencia Vulkan con 65536: ~6.9 GB, pp ~208 t/s, tg ~16 tok/s. Con 131072 ocupa 7.86 GB (~330 MB de margen), se
  # derrama a GTT y cae a ~5 tok/s; con 32768 usa ~6.5 GB y da ~18 tok/s (su
  # techo). Solo 8/32 capas guardan KV (hibrido DeltaNet), por eso el KV es
  # barato aun asi.
  # -ub 256: en Vulkan 512 colgaba la GPU en prefill de 8k+ ("ring comp_1.1.1
  # timeout"); en ROCm 512/1024 no cuelgan pero solo ganan ~4%, se deja 256; -c es el tope de contexto,
  # -ub el microbatch de prefill, no lo confundas.
  # --jinja activa el template del GGUF y es REQUISITO para el tool calling.
  # Razonamiento apagado por defecto (2026-12-03): en Copilot, Qwen a veces dejaba
  # la respuesta solo dentro del bloque de pensamiento. Quien quiera pensar lo
  # pide por peticion (opencode spark-4b-think, nini) y eso pisa este default.
  systemd.user.services."llama-chat" = lib.mkIf (hostName == "amd") {
    Unit.Description = "llama.cpp con ${chatAlias} (modelo local, GPU completa)";
    Service = {
      Type = "simple";
      # Ruta absoluta (no `%h`): asi el comando se puede probar tal cual con
      # `systemd-run` antes de aplicar el rebuild, sin depender de especificadores.
      ExecStart = "${pkgs.llama-cpp.override { rocmSupport = true; vulkanSupport = false; rocmGpuTargets = [ "gfx1102" ]; }}/bin/llama-server -m ${config.home.homeDirectory}/Dev/models/${chatModel} --host 127.0.0.1 --port 8091 -ngl 99 -c 65536 -fa on -ub 256 -ctk q8_0 -ctv q8_0 --no-warmup -np 1 --alias ${chatAlias} --jinja --chat-template-kwargs '{\"enable_thinking\":false}' --mmproj ${config.home.homeDirectory}/Dev/models/${chatMmproj}";
      # Recupera cualquier salida inesperada; systemctl stop (Caelestia/local-ai off)
      # sigue siendo manual y no provoca un reinicio automático.
      Restart = "always";
      RestartSec = "15s";
      TimeoutStartSec = 180;
    };
    # SIN Install/WantedBy: no se habilita al login. `local-ai chat` (o el
    # toggle) lo arranca manualmente y Restart=always lo mantiene vivo mientras
    # este prendido; `local-ai off` lo detiene hasta el proximo arranque manual.
  };

  # Proxy :8092 -> llama-chat que traduce reasoning_effort a enable_thinking
  # (home/dotfiles/hypr/llama-think-proxy.py). Copilot apunta aqui y muestra un
  # selector de nivel: "none" = sin pensar (default), "high" = piensa. Es
  # liviano (python stdlib) y corre siempre; si llama-chat esta apagado da 502.
  systemd.user.services."llama-think-proxy" = lib.mkIf (hostName == "amd") {
    Unit.Description = "Proxy de razonamiento para llama-chat (Copilot)";
    Service = {
      ExecStart = "${pkgs.python3}/bin/python3 ${./dotfiles/hypr/llama-think-proxy.py}";
      Restart = "on-failure";
      RestartSec = "3s";
    };
    Install.WantedBy = [ "default.target" ];
  };

  # Dictado por voz local (voxtype + whisper): SUPER+D graba/transcribe y
  # escribe en la ventana enfocada (Hermes, VS Code...). Config en
  # home/dotfiles/voxtype/config.toml; el modelo whisper se baja aparte con
  # `voxtype setup --download --model small`.
  xdg.configFile."voxtype/config.toml".source = ./dotfiles/voxtype/config.toml;
  systemd.user.services."voxtype" = {
    Unit = {
      Description = "voxtype: dictado por voz (whisper local)";
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      # amd: whisper en la RX 7600 por Vulkan (~0.5 GB VRAM). En CPU tardaba
      # ~35 s por 2 s de audio; en Vulkan unos pocos segundos.
      ExecStart = "${if hostName == "amd" then pkgs.voxtype-vulkan else pkgs.voxtype}/bin/voxtype daemon";
      Restart = "on-failure";
      RestartSec = "3s";
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  # Servidor web de opencode (UI de escritorio via navegador + PWA del celular).
  # Corre siempre para que el celular tenga el agente apenas prende la PC; el
  # puerto es fijo porque Tailscale Serve apunta a 127.0.0.1:4096. La password
  # va por entorno (sin ella `serve` inventa una aleatoria por arranque).
  systemd.user.services."opencode-serve" = lib.mkIf (hostName == "amd") {
    Unit.Description = "opencode serve (web + PWA del celular)";
    Service = {
      ExecStart = "${pkgs.opencode}/bin/opencode serve --hostname 127.0.0.1 --port 4096";
      Environment = [ "OPENCODE_SERVER_PASSWORD=spark" ];
      Restart = "on-failure";
      RestartSec = "3s";
    };
    Install = {
      WantedBy = [ "default.target" ];
    };
  };

  # Toggle de la IA local: un toque prende/apaga Qwen local y avisa por notificacion.
  # Se usa desde el lanzador de Caelestia (entrada .desktop), el botón de la barra
  # o a mano. SUPER+I queda reservado al bloqueo de pantalla.
  home.file.".local/bin/ia-toggle" = lib.mkIf (hostName == "amd") {
    source = ./dotfiles/hypr/ia-toggle.sh;
    executable = true;
    force = true;
  };

  # Update del sistema para el botón de la barra de Caelestia (UpdateButton.qml):
  # mismo flujo que el alias `update`, con estado/log en ~/.cache/sys-update.
  home.file.".local/bin/sys-update" = {
    text = builtins.replaceStrings [ "@host@" ] [ hostName ]
      (builtins.readFile ./dotfiles/hypr/sys-update.sh);
    executable = true;
    force = true;
  };

  # El botón lo arranca con `systemctl --user start --no-block sys-update`.
  # Sin timer: el update automático al iniciar sesión se quitó a propósito
  # (molestaba al usar la PC); se actualiza solo a mano (botón o alias `update`).
  # keep-old: el propio rebuild activa home-manager; sin esto sd-switch podría
  # reiniciar la unidad y matar el nixos-rebuild que corre dentro.
  systemd.user.services.sys-update = {
    Unit = {
      Description = "Actualiza el sistema (flake update + rebuild)";
      X-SwitchMethod = "keep-old";
    };
    Service = {
      Type = "oneshot";
      ExecStart = "${config.home.homeDirectory}/.local/bin/sys-update";
      TimeoutStartSec = "infinity";
    };
  };

  home.file.".local/share/applications/ia-local.desktop" = lib.mkIf (hostName == "amd") {
    source = ./dotfiles/desktop/ia-local.desktop;
    force = true;
  };

  # Modo oscuro a la fuerza: la GUI de Caelestia usa el modo "smart" al cambiar
  # el wallpaper y con fondos claros pasa la interfaz a light. Este path unit
  # reacciona a cada reescritura del esquema y lo devuelve a dark.
  home.file.".local/bin/caelestia-dark-guard" = lib.mkIf (hostName == "amd") {
    source = ./dotfiles/hypr/caelestia-dark-guard.sh;
    executable = true;
    force = true;
  };

  systemd.user.services."caelestia-dark-guard" = lib.mkIf (hostName == "amd") {
    Unit.Description = "Devuelve Caelestia a modo oscuro si algo lo pasa a claro";
    Service = {
      Type = "oneshot";
      ExecStart = "${config.home.homeDirectory}/.local/bin/caelestia-dark-guard";
    };
  };

  systemd.user.paths."caelestia-dark-guard" = lib.mkIf (hostName == "amd") {
    Unit.Description = "Vigila el esquema de Caelestia (modo dark/light)";
    Path = {
      PathChanged = "${config.home.homeDirectory}/.local/state/caelestia/scheme.json";
      Unit = "caelestia-dark-guard.service";
    };
    Install = {
      WantedBy = [ "default.target" ];
    };
  };

  # Guardia: cada 10 min mira GTT (buffers caidos a RAM del sistema) y reinicia
  # el servidor solo si esta degradado y sin trabajo en curso. Asi no hay que
  # correr `local-ai restart` a mano (home/dotfiles/hypr/llama-guard.sh).
  home.file.".local/bin/llama-guard" = lib.mkIf (hostName == "amd") {
    source = ./dotfiles/hypr/llama-guard.sh;
    executable = true;
    force = true;
  };

  systemd.user.services."llama-guard" = lib.mkIf (hostName == "amd") {
    Unit.Description = "Vigila el modelo local y lo reinicia si cayo a GTT";
    Service = {
      Type = "oneshot";
      ExecStart = "${config.home.homeDirectory}/.local/bin/llama-guard";
    };
  };

  systemd.user.timers."llama-guard" = lib.mkIf (hostName == "amd") {
    Unit.Description = "Timer del guardia del modelo local";
    Timer = {
      OnCalendar = "*:0/10";
      AccuracySec = "1min";
      Persistent = false;
    };
    Install = {
      WantedBy = [ "timers.target" ];
    };
  };

  # `local-ai chat|off|status` = el que reparte la GPU entre Jan y el modelo.
  home.file.".local/bin/local-ai" = lib.mkIf (hostName == "amd") {
    source = ./dotfiles/hypr/local-ai.sh;
    executable = true;
    force = true;
  };

  # `oc-web` = la misma config de opencode pero en la interfaz web (v2).
  home.file.".local/bin/oc-web" = lib.mkIf (hostName == "amd") {
    source = ./dotfiles/hypr/oc-web.sh;
    executable = true;
    force = true;
  };

  # Quitado todo el extra de suspend/resume de esta sesion:
#  - la unidad systemd "caelestia-resume" (disparaba al entrar en suspend, no
#    al resume, y mataba el shell a mitad de suspension)
#  - el script/manual "reshell" (era pasivo, no toca suspend, pero se retira
#    para volver de lleno al sistema tal como estaba).
# El freeze al despertar NO es un bug de firmware de la placa: el journal si
# tiene los logs. Es el MODE1 reset que amdgpu hace en cada resume de s2idle
# (soc21_need_reset_on_resume => "S3 suspend aborted, resetting..."), que
# aquamarine no re-adquiere => CRTC congelada en el framebuffer viejo. Se
# auto-cura con el unit "amdgpu-resume-heal" de hosts/amd/configuration.nix,
# asi que aqui no hace falta ninguna pieza extra de suspend/resume.

  # Claude Remote Control: deja esta PC visible en la app Claude del celular
  # (claude.ai/code) para abrir sesiones nuevas en ~/Dev. Usa el binario del
  # instalador nativo (~/.local/bin/claude, se autoactualiza).
  systemd.user.services."claude-remote-control" = {
    Unit = {
      Description = "Claude Code Remote Control";
      After = [ "network-online.target" ];
      Wants = [ "network-online.target" ];
    };
    Service = {
      WorkingDirectory = "%h/Dev";
      ExecStart = "%h/.local/bin/claude remote-control --name ${hostName}";
      Restart = "on-failure";
      RestartSec = 30;
      Environment = [ "PATH=/etc/profiles/per-user/%u/bin:/run/current-system/sw/bin:%h/.local/bin" ];
    };
    Install.WantedBy = [ "default.target" ];
  };
}
