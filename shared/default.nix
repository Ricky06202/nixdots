# Config compartida entre hosts (laptop + amd + omen).
# Lo específico de cada máquina vive en hosts/<nombre>/configuration.nix.

{ config, pkgs, lib, caelestiaShellAW, spotx-nix, ... }:

let

  # Shares CIFS del NAS (192.168.2.90, TrueNAS). Única fuente de verdad: de
  # aquí salen el fstab (fileSystems) y los drop-ins systemd (systemd.mounts /
  # systemd.automounts) de abajo, para que no puedan desincronizarse.
  nasShares = [ "Flix" "Familia" ];

  # Cancelar el botón "Actualizar" de Caelestia: el nixos-rebuild corre como
  # root (sudo) y el usuario no puede matarlo, así que sys-update llama a esto
  # con sudo al recibir SIGTERM. Mata solo el árbol de `sudo -n nixos-rebuild`
  # que lanza sys-update; si ya está en switch-to-configuration no toca nada
  # (cortar la activación a medias puede dejar el sistema inconsistente).
  sysUpdateCancel = pkgs.writeShellScriptBin "sys-update-cancel" ''
    set -u
    PATH=${lib.makeBinPath [ pkgs.procps pkgs.coreutils ]}
    tree() { local c; for c in $(pgrep -P "$1"); do tree "$c"; done; echo "$1"; }
    pids=""
    for p in $(pgrep -f '^sudo -n /run/current-system/sw/bin/nixos-rebuild '); do
      pids="$pids $(tree "$p")"
    done
    [ -z "$pids" ] && exit 0
    if pgrep -f switch-to-configuration >/dev/null; then
      echo "El switch ya se está aplicando: lo dejo terminar."
      exit 2
    fi
    echo "Deteniendo nixos-rebuild:$pids"
    # $pids sin comillas a propósito: lista de PIDs separados por espacio.
    # shellcheck disable=SC2086
    kill -TERM $pids 2>/dev/null
    for _ in 1 2 3 4 5 6 7 8 9 10; do
      alive=""
      for p in $pids; do kill -0 "$p" 2>/dev/null && alive=1; done
      [ -z "$alive" ] && exit 0
      sleep 1
    done
    # shellcheck disable=SC2086
    kill -KILL $pids 2>/dev/null
    exit 0
  '';
in
{
  # Nix con flakes y nix-command habilitados (necesario para home-manager y caelestia)
  nix.settings = {
    experimental-features = [ "nix-command" "flakes" ];
    # Red de seguridad: si baja de 16 GiB libres, Nix dispara su propio GC y
    # para cuando vuelve a haber 32 GiB. Evita llegar a ENOSPC en btrfs.
    min-free = "17179869184"; # 16 GiB, en bytes
    max-free = "32212254720"; # 32 GiB, en bytes
    # Descargas mas rapidas desde cache.nixos.org: mas paths en paralelo y
    # buffer grande (el default de 1 MiB se llena y frena con "download
    # buffer is full").
    max-substitution-jobs = 64;   # default 16
    http-connections = 128;       # default 25
    download-buffer-size = 268435456; # 256 MiB
  };

  # --- Mantenimiento automático (solución permanente a la saturación) ---
  # Antes se acumularon 45 generaciones y 954 MB de journal hasta que btrfs
  # se quedó sin chunks para metadatos y Nix falló con "No space left" pese a
  # tener 83 GB libres. Política agresiva: conservar solo 1 generación vieja
  # para rollback (actual + 1).
  nix.gc = {
    automatic = true;
    dates = "weekly";
    randomizedDelaySec = "30min";
    options = "--delete-older-than 3d";
  };

  # Journal con techo duro: 200 MB y 7 días de retención.
  # (services.journald.extraConfig fue eliminado; se usa settings.Journal.)
  services.journald.settings.Journal = {
    SystemMaxUse = "200M";
    MaxRetentionSec = "7day";
  };

  # Bootloader: GRUB con tema Himeko-Nova.
  boot.loader.grub.enable = true;
  boot.loader.grub.device = "nodev";
  boot.loader.grub.efiSupport = true;
  boot.loader.grub.efiInstallAsRemovable = true;
  boot.loader.grub.theme = ../home/assets/grub-theme;
  # Solo actual + 1 generación para rollback (evita acumular generaciones).
  boot.loader.grub.configurationLimit = 2;

  # Firmware redistribuible (necesario para AMD GPU y otros dispositivos)
  hardware.enableRedistributableFirmware = true;

  # WiFi USB (TP-Link Archer T2U, chipset Realtek RTL8821AU) — capta 5GHz y es
  # más estable que la Atheros AR9565 integrada. En el kernel 7.2 el driver
  # rtw88_8821au viene nativo. La integrada (ath9k) se deja como respaldo.
  # "cifs": montaje del NAS (ver fileSystems /mnt/flix).
  boot.kernelModules = [ "rtw88_8821au" "cifs" ];

  # Kernel latest: USB WiFi + GPUs funcionan nativos.
  boot.kernelPackages = pkgs.linuxPackages_latest;

  hardware.graphics = {
    enable = true;
    enable32Bit = true;
    extraPackages = with pkgs; [
      intel-vaapi-driver    # VA-API para Intel Broadwell (i965, NO iHD)
      libvdpau-va-gl       # VDPAU → VA-API para apps que lo necesiten
      mangohud             # Vulkan layer para overlay de rendimiento
    ];
    extraPackages32 = with pkgs; [
      driversi686Linux.intel-vaapi-driver
    ];
  };

  # Optimizaciones de memoria para 7.2GB RAM.
  boot.kernel.sysctl = {
    "vm.dirty_ratio" = 15;
    "vm.dirty_background_ratio" = 5;
    "vm.vfs_cache_pressure" = 50;
    # SysRq (501=todas las funciones seguras): si el grafo se congela,
    # ALT+PrintScr+S, U (sync + remontar ro) y luego B (reboot) => apagon
    # limpio sin tocar el boton y sin corromper el ESP (ver fix-grub.sh).
    "kernel.sysrq" = 501;
  };

  # Bluetooth: deshabilitar autosuspend del adaptador btusb para evitar
  # desconexiones de audífonos (AZ09 y otros dispositivos BT se desconectaban
  # cuando el kernel suspendía el adaptador para ahorrar batería).
  boot.extraModprobeConfig = ''
    options btusb enable_autosuspend=0
  '';

  # networking.wireless.enable = true;  # Enables wireless support via wpa_supplicant.

  # Configure network proxy if necessary
  # networking.proxy.default = "http://user:password@proxy:port/";
  # networking.proxy.noProxy = "127.0.0.1,localhost,internal.domain";

  # Enable networking
  networking.networkmanager.enable = true;

  # --- Bluetooth ---
  hardware.bluetooth.enable = true;   # kernel + servicio bluetoothd
  hardware.bluetooth.settings = {
    General.Experimental = true;     # habilita funciones experimentales de BlueZ (necesario para algunos dispositivos)
  };
  hardware.xpadneo.enable = true;    # driver Bluetooth para mandos Xbox One / Series X|S
  services.blueman.enable = true;     # applet en bandeja + interfaz gráfica (blueman-manager)

  # upower: servicio de batería/power (Caelestia lo usa para detectar la batería).
  services.upower.enable = true;

  # udisks2: montaje automático de USB/unidades extraíbles (Nemo lo usa).
  services.udisks2.enable = true;

  # --- NAS de la casa (192.168.2.90, TrueNAS) ---
  # Montajes CIFS reales de los shares "Flix" y "Familia": Nemo los ve como
  # carpetas normales en /mnt/* y NUNCA pide clave. Antes, vía browsing smb://
  # (GVfs), pedía credenciales en cada entrada porque el NAS rechaza guest
  # (NT_STATUS_ACCESS_DENIED). La credencial (misma cuenta para ambos shares)
  # vive FUERA del repo (repo público): ~/.config/nas/nas.cred (chmod 600),
  # creada por el usuario con username=.../password=... . Automount: monta al
  # primer acceso y no frena el boot si el NAS está apagado.
  fileSystems = lib.listToAttrs (map (s: {
    name = "/mnt/${lib.toLower s}";
    value = {
      device = "//192.168.2.90/${s}";
      fsType = "cifs";
      options = [
        "credentials=/home/ricky/.config/nas/nas.cred"
        "uid=1000"
        "gid=100"
        "file_mode=0664"
        "dir_mode=0775"
        "_netdev"
        "noauto"
        "x-systemd.automount"
      ];
    };
  }) nasShares);

  # El link de red tarda ~15s en subir al boot (y negotiate a 100Mbps, ver
  # cable). Si algo toca /mnt/* antes de que haya carrier — Caelestia lo hace
  # con los bookmarks de la barra lateral — mount.cifs aborta con ENETUNREACH
  # ("CIFS: Error connecting to socket", -101) y a los 5 intentos systemd
  # marca start-limit-hit: el .automount queda muerto en `failed` y los shares
  # no aparecen en Nemo hasta el reboot siguiente.
  #
  # Estos drop-ins quitan el límite de arranques y reintentan cada 20s, así el
  # montaje se recupera solo en cuanto la red está lista.
  #
  # `overrideStrategy = "asDropin"` es OBLIGATORIO y no negociable: el .mount y
  # el .automount los genera systemd-fstab-generator en /run, y sin el drop-in
  # en /etc su configuración se perdería. NixOS instala /etc/systemd/system
  # como symlink al path del store (read-only), por eso NO se pueden escribir
  # drop-ins con environment.etc (el builder hace mkdir y falla con EACCES);
  # asDropin los crea dentro del propio path del store al compilar.
  systemd.mounts = map (s: {
    name = "mnt-${lib.toLower s}.mount";
    where = "/mnt/${lib.toLower s}";
    what = "//192.168.2.90/${s}";
    overrideStrategy = "asDropin";
    unitConfig = {
      StartLimitIntervalSec = 0;
      Restart = "on-failure";
      RestartSec = "20s";
    };
  }) nasShares;

  systemd.automounts = map (s: {
    name = "mnt-${lib.toLower s}.automount";
    where = "/mnt/${lib.toLower s}";
    overrideStrategy = "asDropin";
    unitConfig.StartLimitIntervalSec = 0;
  }) nasShares;

  # flatpak: necesario para Sober (Roblox en Linux). Contenido y reversible.
  services.flatpak.enable = true;

  # gnome-keyring: guarda claves SSH/contraseñas en memoria (sin dialogos feos).
  services.gnome.gnome-keyring.enable = true;
  security.pam.services.login.enableGnomeKeyring = true;

  # --- Rendimiento: zram (swap comprimido en RAM) ---
  # El % de RAM y el swapfile de disco son específicos por host
  # (ver hosts/<nombre>/): laptop 7.2GB → zram 50%; amd 32GB → 25%.
  # En Btrfs el swapfile conviene aislado en el subvolúmen @swap.
  zramSwap.enable = true;
  zramSwap.algorithm = "zstd";
  boot.kernel.sysctl."vm.swappiness" = 10;

  # Set your time zone.
  time.timeZone = "America/Panama";

  # Select internationalisation properties.
  i18n.defaultLocale = "es_PA.UTF-8";

  i18n.extraLocaleSettings = {
    LC_ADDRESS = "es_PA.UTF-8";
    LC_IDENTIFICATION = "es_PA.UTF-8";
    LC_MEASUREMENT = "es_PA.UTF-8";
    LC_MONETARY = "es_PA.UTF-8";
    LC_NAME = "es_PA.UTF-8";
    LC_NUMERIC = "es_PA.UTF-8";
    LC_PAPER = "es_PA.UTF-8";
    LC_TELEPHONE = "es_PA.UTF-8";
    LC_TIME = "es_PA.UTF-8";
  };

  # Enable the X11 windowing system (necesario para keymap y XWayland).
  services.xserver.enable = true;

  # Portales Wayland (captura de pantalla, file pickers, etc.)
  xdg.portal.enable = true;

  # Hyprland con UWSM para integración correcta con systemd.
  programs.hyprland = {
    enable = true;
    withUWSM = true;
  };

  # ReGreet: greeter gráfico GTK (Rust) — personalizable, fácil y estable.
  # El módulo configura greetd + cage automáticamente.
  # IMPORTANTE: ReGreet corre DENTRO de cage (compositor propio). NO lanza Hyprland.
  # Hyprland se inicia DESPUÉS del login, como sesión del usuario (elegida en el menú).
  services.displayManager.regreet = {
    enable = true;

    # cage usa solo el último monitor conectado (evita estirar el greeter
    # sobre ambas pantallas).
    cageArgs = [ "-s" "-d" ];

    # Tema GTK (Colloid-Dark ya instalado en systemPackages).
    theme = {
      package = pkgs.colloid-gtk-theme;
      name = "Colloid-Dark";
    };
    iconTheme.name = "Colloid-Dark";
    cursorTheme.name = "Bibata-Modern-Classic";
    font = {
      name = "IosevkaTerm Nerd Font";
      size = 22;
    };

    # Config TOML de ReGreet (opciones reales del sample).
    settings = {
      # Salta la pantalla de selección de usuario/sesión: va directo a pedir
      # la contraseña del último usuario autenticado.
      skip_selection = true;

      # Forzar tema oscuro (sin esto GTK usa el tema claro por defecto).
      GTK.application_prefer_dark_theme = true;

      # SIN background.path: ReGreet 0.5 lo abre con gtk_media_file (GStreamer
      # + GL compartido con GTK). Tras unos minutos en el greeter el hilo
      # principal de GTK se quedaba bloqueado (GstPlay seguía girando) y la
      # pantalla dejaba de aceptar teclado. El fondo va por CSS (textura
      # estática, sin GStreamer) más abajo en extraCss.

      appearance.greeting_msg = "Bienvenido de vuelta";

      widget.clock = {
        format = "%a %H:%M";
        resolution = "500ms";
      };

      commands = {
        reboot = [ "systemctl" "reboot" ];
        poweroff = [ "systemctl" "poweroff" ];
      };
    };

    # CSS extra (se aplica sobre el tema GTK).
    extraCss = ''
      window {
        background-color: #0e1117;
        background-image: url("file:///var/lib/regreet/background.jpg");
        background-size: cover;
        background-position: center;
      }
      #welcome-label {
        font-size: 48px;
        font-weight: bold;
        color: #fff;
        margin-top: 60px;
      }
      #clock-label {
        font-family: monospace;
        font-size: 56px;
        color: #64c8ff;
      }
      #date-label {
        font-size: 22px;
        color: rgba(255, 255, 255, 0.6);
        margin-bottom: 20px;
      }
      #form-box {
        background-color: rgba(14, 17, 23, 0.75);
        border: 1px solid rgba(100, 200, 255, 0.12);
        border-radius: 24px;
        padding: 32px;
      }
      entry {
        background-color: rgba(255, 255, 255, 0.06);
        border: 1px solid rgba(100, 200, 255, 0.15);
        border-radius: 14px;
        padding: 18px 22px;
        color: #fff;
        font-size: 18px;
      }
      entry:focus {
        border-color: rgba(100, 200, 255, 0.5);
      }
      button {
        background: rgba(100, 200, 255, 0.15);
        border: 1px solid rgba(100, 200, 255, 0.3);
        border-radius: 14px;
        padding: 18px;
        color: #fff;
        font-weight: bold;
        font-size: 18px;
      }
      button:hover {
        background-color: rgba(100, 200, 255, 0.25);
      }
      button:active {
        background-color: rgba(100, 200, 255, 0.35);
      }
    '';
  };

  # Wallpaper random: elige una imagen de ~/Imágenes/wallpapers/ al arrancar
  # y la pone en /var/lib/regreet/background.jpg para el greeter ReGreet.
  systemd.services.pick-wallpaper = {
    description = "Pick random wallpaper for ReGreet greeter";
    before = [ "greetd.service" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${pkgs.bash}/bin/bash ${../home/scripts/pick-wallpaper.sh}";
    };
  };

  # Cierre limpio de Firefox: al apagar el sistema, envía SIGTERM y espera
  # a que se cierre por su cuenta antes de que systemd lo mate con SIGKILL.
  # Evita el diálogo de "sesión caída" tras apagones normales.
  systemd.services.graceful-firefox = {
    description = "Cierra Firefox limpiamente antes de apagar";
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${pkgs.coreutils}/bin/true";
      ExecStop = "${pkgs.bash}/bin/bash -c 'pkill -TERM -x firefox 2>/dev/null; for i in $(seq 1 10); do pgrep -x firefox >/dev/null 2>&1 || exit 0; sleep 1; done'";
      TimeoutStopSec = 15;
    };
  };

  # Firefox "limpio": navegador principal (antes LibreWolf; se dejó porque
  # había que deshacer su endurecimiento: RFP/canvas, WebGPU). Políticas:
  # sin telemetría/estudios/patrocinados/recomendaciones y uBlock Origin
  # instalado (desinstalable). Los datos se migran con Firefox Sync.
  programs.firefox = {
    enable = true;
    policies = {
      DisableTelemetry = true;
      DisableFirefoxStudies = true;
      DisablePocket = true;
      DontCheckDefaultBrowser = true;
      FirefoxHome = {
        SponsoredTopSites = false;
        Pocket = false;
        SponsoredPocket = false;
      };
      FirefoxSuggest = {
        SponsoredSuggestions = false;
        ImproveSuggest = false;
      };
      UserMessaging = {
        ExtensionRecommendations = false;
        FeatureRecommendations = false;
        MoreFromMozilla = false;
        SkipOnboarding = true;
      };
      ExtensionSettings = {
        "uBlock0@raymondhill.net" = {
          installation_mode = "normal_installed";
          install_url = "https://addons.mozilla.org/firefox/downloads/latest/ublock-origin/latest.xpi";
        };
        "{446900e4-71c2-419f-a6a7-df9c091e268b}" = { # Bitwarden
          installation_mode = "normal_installed";
          install_url = "https://addons.mozilla.org/firefox/downloads/latest/bitwarden-password-manager/latest.xpi";
        };
      };
      # WebGPU activado (editable en about:config).
      Preferences."dom.webgpu.enabled" = {
        Value = true;
        Status = "default";
      };
    };
  };

  # Configure keymap in X11
  services.xserver.xkb = {
    # ANTERIOR: QWERTY US
    # layout = "us";
    # variant = "";

    # COLEMAK-DH ANSI por defecto; US como segunda opción.
    # El toggle SUPER+Space se hace en Hyprland/Lua; no se usa grp:win_space_toggle.
    layout = "us,us";
    variant = "colemak_dh,";
    options = "terminate:ctrl_alt_bksp";
  };

  # ANTERIOR: la consola no usaba el keymap de X11.
  # console.useXkbConfig = false;
  console.useXkbConfig = true;

  # Enable CUPS to print documents.
  services.printing.enable = true;

  # Enable sound with pipewire.
  services.pulseaudio.enable = false;
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;

    # --- Fix Bluetooth (AZ09 se desconectaban) SIN perder el micrófono ---
    # El perfil HFP se mantiene activo (necesario para hablar), pero se usa
    # mSBC (banda ancha) que es el códec estable. No se desactiva nada.
    wireplumber.extraConfig = {
      "10-bluez-hfp-fix" = {
        "wireplumber.settings" = {
          "bluez5.enable-hfp-mic" = true;
          "bluez5.enable-hsp" = true;
          "bluez5.hfphsp-backend" = "native";
          "bluez5.hfphsp-role" = "source";
          "bluez5.codecs" = [ "aac" "sbc" "sbc_xq" "msbc" ];
          "bluez5.default.rate" = 48000;
          "bluez5.default.channels" = 2;
        };
      };
      # --- Fix karere (WhatsApp Desktop): el volumen se quedaba pegado en 0 ---
      # WirePlumber restaura/guarda el volumen por aplicación desde
      # ~/.local/state/wireplumber/stream-properties; karere quedó con 0 y cada
      # stream nuevo (sonidos, llamadas) renacía silenciado. Con esta regla sus
      # streams ignoran ese estado y arrancan siempre al 100%.
      # Probado en vivo con wireplumber 0.5.17 (formato actions/update-props
      # validado; update-props a secas o apply-args los rechaza pw.conf).
      "20-karere-volume" = {
        "stream.rules" = [
          {
            matches = [ { "application.name" = "karere"; } ];
            actions = {
              update-props = { "state.restore-props" = "false"; };
            };
          }
        ];
      };
    };
  };

  # Enable touchpad support (enabled default in most desktopManager).
  # services.xserver.libinput.enable = true;

  # Usuario "greeter": necesario para que ReGreet corra bajo greetd.
  users.users.greeter = {
    isSystemUser = true;
    group = "greeter";
    extraGroups = [ "input" "video" "render" ];
    description = "Greeter user for ReGreet";
  };

  users.groups.greeter = { };

  # Define a user account. Don't forget to set a password with ‘passwd’.
  users.users."ricky" = {
    isNormalUser = true;
    description = "Ricardo A Sanjur G";
    shell = pkgs.zsh; # shell por defecto: zsh (con plugins de home-manager)
    extraGroups = [ "networkmanager" "wheel" "input" "video" "render" ];
    packages = with pkgs; [
      #  thunderbird
    ];
  };

  # Botón "Actualizar" de Caelestia (~/.local/bin/sys-update): el rebuild corre
  # en segundo plano sin terminal, así que nixos-rebuild va sin contraseña.
  # Ojo: quien tenga la sesión de ricky puede hacer rebuild (= root) sin clave.
  # El script usa esta ruta exacta; sudo solo matchea ese comando.
  security.sudo.extraRules = [{
    users = [ "ricky" ];
    commands = [{
      command = "/run/current-system/sw/bin/nixos-rebuild";
      options = [ "NOPASSWD" ];
    } {
      # sys-update lanza el GC (nix.gc, más arriba) tras cada update exitoso.
      command = "/run/current-system/sw/bin/systemctl start --no-block nix-gc.service";
      options = [ "NOPASSWD" ];
    } {
      # sys-update poda generaciones viejas del sistema (conserva actual + 1).
      command = "/run/current-system/sw/bin/nix-env";
      options = [ "NOPASSWD" ];
    } {
      # Clic en el botón mientras actualiza = cancelar (sysUpdateCancel, arriba).
      command = "/run/current-system/sw/bin/sys-update-cancel";
      options = [ "NOPASSWD" ];
    }];
  }];

  # Shells válidas para el usuario (zsh es la default)
  environment.shells = [ pkgs.zsh ];
  programs.zsh.enable = true; # zsh como shell del sistema (login/terminals)



  # Allow unfree packages
  nixpkgs.config.allowUnfree = true;

  # SpotX-Nix overlay: parchea Spotify para bloquear anuncios.
  nixpkgs.overlays = [
    spotx-nix.overlays.default
    (final: prev:
      let
        lutris-unwrapped = prev.lutris-unwrapped.overrideAttrs (old: {
          postPatch = (old.postPatch or "") + ''
            substituteInPlace lutris/util/display.py \
              --replace-fail 'LIB_GNOME_DESKTOP_AVAILABLE = True' 'LIB_GNOME_DESKTOP_AVAILABLE = hasattr(GnomeDesktop, "RRScreen")'
          '';
        });
      in {
        inherit lutris-unwrapped;
        lutris = prev.lutris.override { inherit lutris-unwrapped; };
      })
  ];

  # nix-ld: permite correr binarios dinámicos "tal cual vienen de internet"
  # (Electron/npm run dev, node_modules/.bin, AppImages sin parchear) que
  # buscan /lib64/ld-linux-x86-64.so.2 — NixOS no lo trae por diseño.
  # `libraries` = las .so típicas que Electron/Chromium pide al arrancar;
  # si algo sigue quejándose de una lib faltante, se añade aquí.
  programs.nix-ld = {
    enable = true;
    libraries = with pkgs; [
      stdenv.cc.cc.lib
      zlib
      glib
      gtk3
      nss
      nspr
      atk
      at-spi2-atk
      cups
      dbus
      libdrm
      libgbm
      pango
      cairo
      alsa-lib
      mesa
      wayland            # apps GUI nativas wayland (airshipper/winit)
      libxkbcommon       # input de teclado para winit/wgpu
      vulkan-loader      # render wgpu (veloren usa Vulkan)
      libGL              # fallback OpenGL
      udev               # gamepads/input del cliente
      # Albion Online launcher (QtWebEngine): kerberos + stack de fuentes/X11
      krb5.lib           # libgssapi_krb5 (red del launcher)
      libxtst            # input sintético X11
      freetype
      expat
      fontconfig.lib     # fuentes (el default es .bin sin libs)
      libxrender
      libxau
      libxdmcp
      libxcursor
      libxi
      libx11
      libxcomposite
      libxdamage
      libxext
      libxfixes
      libxrandr
      libxcb
      libxkbfile
    ];
  };

  # Fuentes: registrar en fontconfig para que fc-list las encuentre.
  fonts.packages = with pkgs; [
    nerd-fonts.iosevka-term
  ];

  # earlyoom: mata procesos pesados cuando la RAM se llena, evita que la PC se congele.
  services.earlyoom = {
    enable = true;
    enableNotifications = true;
  };

  # --- Steam ---
  # (El wrapper de PRIME offload para el laptop vive en hosts/laptop/configuration.nix)
  programs.steam.enable = true;

  # --- GameMode (optimización de rendimiento en juegos, usado por Steam/Lutris) ---
  programs.gamemode.enable = true;

  # --- AppImages: ejecutar .AppImage con doble clic (appimage-run + FUSE) ---
  programs.appimage.enable = true;
  programs.appimage.binfmt = true;

  # --- Java (necesario para PrismLauncher / Minecraft) ---
  programs.java.enable = true;
  programs.java.package = pkgs.jdk21;

  # List packages installed in system profile. To search, run:
  # $ nix search wget
  environment.systemPackages = with pkgs; [
    sysUpdateCancel # sudo NOPASSWD, ver security.sudo.extraRules

    # Launcher generico para juegos nativos de Lutris en NixOS:
    # Lutris inyecta su propio LD_LIBRARY_PATH (gamemode/runtime) y con esa
    # variable definida el loader de nix-ld ignora sus rutas por defecto,
    # asi que al binario le faltan TODAS las libs del sistema (exit 127).
    # Uso en Lutris: exe = nixld-exec, args = /ruta/al/binario [args del juego]
    (pkgs.writeShellScriptBin "nixld-exec" ''
      export LD_LIBRARY_PATH="''${LD_LIBRARY_PATH:+''${LD_LIBRARY_PATH}:}/run/current-system/sw/share/nix-ld/lib"
      exec "$@"
    '')
    vulkan-tools       # vulkaninfo: Lutris lo consulta para listar GPUs
    gamescope          # capa de juego: FSR1 universal + FSR3 FG en algunos títulos (útil en amd)
    opencode          # asistente de IA (este)
    # ZapZap (Qt WebEngine) sin aceleracion GPU: ahorra VRAM en reposo.
    # ZapZap fusiona QTWEBENGINE_CHROMIUM_FLAGS del entorno con los suyos.
    (symlinkJoin {
      name = "zapzap-nogpu";
      # Parche: ZapZap se muteaba solo (mute interno persistente, no PipeWire).
      # Se fuerza audio siempre activo y se quita "mute" del menu de bandeja.
      paths = [ (zapzap.overrideAttrs (old: {
        postPatch = (old.postPatch or "") + ''
          substituteInPlace zapzap/app/main_window_controller.py \
            --replace-fail "muted = bool(muted)" "muted = False"
          substituteInPlace zapzap/features/tray/sys_tray_manager.py \
            --replace-fail 'tray_menu.addAction(self._actions["mute"])' 'pass'
        '';
      })) ];
      nativeBuildInputs = [ makeWrapper ];
      postBuild = ''
        wrapProgram $out/bin/zapzap --set QTWEBENGINE_CHROMIUM_FLAGS "--disable-gpu"
      '';
    })                # cliente de WhatsApp para Linux
    lutris            # gestor de juegos
    epic-games-launcher # launcher para Epic Games
    wineWow64Packages.stableFull  # wine completo (wow64: 32+64 bits) para ejecutar .exe
    winetricks        # instala complementos de wine (DirectX, VC++, etc.)
    wezterm           # terminal
    xdg-terminal-exec # Nemo "Abrir terminal" (gsettings default-applications.terminal usa este comando)
    git
    gh                # GitHub CLI (PRs, repos e issues)
    grim              # captura de pantalla (wayland)
    slurp             # selector de región para grim
    wl-clipboard      # portapapeles wayland (wl-copy / wl-paste)
    hyprpaper         # fondos de pantalla (wayland)
    swaynotificationcenter # notificaciones (sway notification center)
    hypridle          # daemon de inactividad (bloqueo automatico)
    hyprlock          # pantalla de bloqueo
    hyprpicker        # selector de color
    pulseaudio        # provee pactl (Steam lo necesita para audio)
    bibata-cursors    # tema de cursor (Bibata Modern Classic)
    colloid-gtk-theme # tema GTK oscuro (adw-gtk3 causa headerbar blanco en Thunar)
    polkit_gnome       # agente polkit (dialogos de autenticacion con tema)
    xsettingsd         # propaga tema GTK a apps X11
    waybar            # barra de estado (workspaces, reloj, bateria, etc.)
    iw                # info/diagnóstico de WiFi (frecuencia, señal, canal)
    blueman           # gestor de bluetooth (applet en bandeja + interfaz)
    nerd-fonts.iosevka-term # fuente Iosevka Term (Nerd Font) para terminal/wofi (también en fonts.packages)
    vscode            # editor PRINCIPAL (default en mimeApps text/* + $EDITOR + git core.editor)
                      # Copilot NO se usa: VS Code queda solo como editor
    nodejs_24         # Node.js + npm
    bun               # runtime JS rapido
    python3           # nini (~/.local/bin/nini) es un script python3
    prismlauncher     # launcher de Minecraft
    wofi              # lanzador de apps (wayland)
    winetricks        # utilidades wine (complemento de Lutris)
    # Evince YA NO es el visor de PDFs (eso lo hace Okular); sigue instalado
    # solo porque su paquete trae el thumbnailer de Nemo para PDF, comics
    # (cbz/cbr), djvu, dvi, ps/eps, tiff y xps. Okular no aporta thumbnailer
    # de freedesktop, así que sin evince se perderían esas miniaturas.
    evince
    # LibreOffice ya no es compartido: en amd se usa la suite ArtCraft
    # (WordCraft/GridCraft/DeckCraft, Flatpak). Va en hosts/{laptop,omen}.
    # nemo-preview lo sigue usando headless (referencia directa, sin menú).
    # PDFs → Okular (anotaciones, formularios, firmas, render por página).
    kdePackages.okular
    nemo-with-extensions  # gestor de archivos principal (con extensiones GVFS: network, MTP, etc.)
    # Visor 3D (VTK): abre modelos al doble clic y aporta los thumbnailers de
    # Nemo (stl, obj, 3mf, ply, gltf/glb, fbx, dae, step/iges/brep, fcstd, usd).
    f3d
    # Vista previa rápida de Nemo: Espacio sobre un archivo abre un visor
    # (código/texto, imágenes, audio, vídeo, fuentes, HTML, PDF y ebooks via
    # xreader). Es X11 puro (clutter + move_to_current_desktop): con el backend
    # Wayland de GTK SEGFAULTEA al mostrar, así que el script fuerza XWayland.
    # Además se le añaden pkgs/nemo-preview/{model,doc,svg}.js: viewers propios
    # para que Espacio también sirva en modelos 3D (render con f3d), documentos
    # de oficina (LibreOffice → PDF → páginas + barra lateral de miniaturas) y
    # SVG (rasterizado nítido con rsvg-convert + tablero de transparencia).
    (nemo-preview.overrideAttrs (oa: {
      postInstall = (oa.postInstall or "") + ''
        sed -i '2i export GDK_BACKEND=x11' $out/bin/nemo-preview

        install -Dm644 ${../pkgs/nemo-preview/model.js} \
          $out/share/nemo-preview/js/viewers/model.js
        substituteInPlace $out/share/nemo-preview/js/viewers/model.js \
          --replace-fail "@f3d@" "${f3d}/bin/f3d"

        install -Dm644 ${../pkgs/nemo-preview/doc.js} \
          $out/share/nemo-preview/js/viewers/doc.js
        substituteInPlace $out/share/nemo-preview/js/viewers/doc.js \
          --replace-fail "@soffice@" "${libreoffice}/bin/libreoffice" \
          --replace-fail "@pdftoppm@" "${poppler-utils}/bin/pdftoppm"

        install -Dm644 ${../pkgs/nemo-preview/svg.js} \
          $out/share/nemo-preview/js/viewers/svg.js
        substituteInPlace $out/share/nemo-preview/js/viewers/svg.js \
          --replace-fail "@rsvg@" "${librsvg}/bin/rsvg-convert"
      '';
    }))
    file-roller       # gestor de comprimidos — la extensión "Extraer aquí" de Nemo lo necesita
    p7zip             # backends 7z/rar para file-roller (comprimir/extraer zip, rar, 7z...)
    unrar             # soporte RAR en file-roller
    zip               # crear archivos zip desde la terminal / file-roller
    loupe             # visor de imágenes (GNOME, ligero, Wayland nativo)
    gvfs              # daemon de red para Nemo (SMB, MTP, network browsing)
    cifs-utils        # mount.cifs para el NAS (/mnt/flix, ver fileSystems)
    # vesktop sin aceleracion GPU (flag de Chromium, pisa el ajuste de la GUI).
    (symlinkJoin {
      name = "vesktop-nogpu";
      paths = [ vesktop ];
      nativeBuildInputs = [ makeWrapper ];
      postBuild = ''
        wrapProgram $out/bin/vesktop --add-flags "--disable-gpu"
      '';
    })                # Discord con Vencord (reemplaza a discord, más estable en Wayland)
    # Escritorio Caelestia AW (fork con live wallpapers; quickshell de nixpkgs
    # precompilado + CLI fork). Evita compilar el quickshell-git (~1h). Ver flake.nix.
    caelestiaShellAW
    # --- Uso offline / multimedia ---
    mpv               # reproductor de video local
    (symlinkJoin {
      name = "rustdesk";
      paths = [ (pkgs.callPackage ../packages/rustdesk-official { }) ];
      nativeBuildInputs = [ makeWrapper ];
      postBuild = ''
        # xdg-user-dir al PATH: el frontend Flutter de RustDesk llama a
        # getApplicationDocumentsDirectory() (path_provider) que ejecuta
        # xdg-user-dir DOCUMENTS. Sin ese binario (NixOS no trae
        # xdg-user-dirs) lanza MissingPlatformDirectoryException, _dir queda
        # vacio y mainInit(appDir vacio) deja config::APP_DIR vacio. Como
        # main_load_recent_peers() solo lista peers si APP_DIR no esta vacio,
        # la pestana Recent queda SIEMPRE vacia aunque los peers si se
        # guarden en ~/.config/rustdesk/peers/. Esto arregla ese bug.
        wrapProgram $out/bin/rustdesk --unset WAYLAND_DISPLAY --unset WAYLAND_SOCKET --set XDG_SESSION_TYPE x11 --set GDK_BACKEND x11 --prefix PATH : ${pkgs.xdg-user-dirs}/bin
      '';
    })  # escritorio remoto (fix teclado Wayland: XWayland; binario oficial precompilado, sin compilación)
    ffmpeg            # herramienta multimedia
    gpu-screen-recorder # backend de grabación de Caelestia (botón de grabar pantalla)
    mangohud          # overlay de rendimiento (FPS, temps, GPU/CPU) — necesita systemPackages para Vulkan layer
    btop              # monitor del sistema
    lm_sensors        # monitoreo de temperatura (sensors, sensors-detect)
    upower            # servicio de batería/power (lo usa Caelestia para detectar la batería)
    udisks2           # montaje automático de USBs/discos (lo traía GNOME)    wget              # descargas desde terminal
    unzip             # descomprimir archivos
  ];

  # Some programs need SUID wrappers, can be configured further or are
  # started in user sessions.
  # programs.mtr.enable = true;
  # programs.gnupg.agent = {
  #   enable = true;
  #   enableSSHSupport = true;
  # };

  # List services that you want to enable:

  # --- Descubrimiento de red (para que Nemo muestre "Network") ---
  services.samba = {
    enable = true;
    openFirewall = true;
    settings = {
      global = {
        "workgroup" = "WORKGROUP";
        "server string" = "nixos";
        "netbios name" = "nixos";
        "security" = "user";
        "hosts allow" = "192.168. 127.0.0.1 localhost";
        "hosts deny" = "0.0.0.0/0";
        "guest account" = "nobody";
        "map to guest" = "Bad User";
      };
    };
  };

  services.samba-wsdd = {
    enable = true;
    openFirewall = true;
  };

  services.avahi = {
    enable = true;
    nssmdns4 = true;
    openFirewall = true;
  };

  # avahi 0.8 deja /run/avahi-daemon/pid huérfano cuando muere por SIGHUP
  # (pasa al reiniciar tras un rebuild). En el siguiente arranque lo detecta
  # como obsoleto, avisa "trying to remove PID file" pero no logra borrarlo, y
  # muere con 255/EXCEPTION en "open(...pid): File exists" — con
  # Type=dbus eso además hace fallar el switch-to-configuration entero.
  # Borrarlo antes de arrancar (el "-" ignora el error si no existe; ruta
  # absoluta porque el PATH de la unidad no trae coreutils; "+" lo corre con
  # privilegios completos porque CapabilityBoundingSet le quita
  # CAP_DAC_OVERRIDE y root no puede borrar el pid de avahi) deja el
  # servicio autorecoverable. El archivo lo crea nixpkgs vía
  # systemd.tmpfiles.rules, de ahí la ruta fija.
  systemd.services.avahi-daemon.serviceConfig.ExecStartPre =
    "-+${pkgs.coreutils}/bin/rm -f /run/avahi-daemon/pid";

  # Enable the OpenSSH daemon.
  # services.openssh.enable = true;

  # Open ports in the firewall.
  # networking.firewall.allowedTCPPorts = [ ... ];
  # networking.firewall.allowedUDPPorts = [ ... ];
  # Or disable the firewall altogether.
  # networking.firewall.enable = false;

  # This value determines the NixOS release from which the default
  # settings for stateful data, like file locations and database versions
  # on your system were taken. It‘s perfectly fine and recommended to leave
  # Performance mode: power-profiles-daemon (Caelestia lo lee por D-Bus)
  services.power-profiles-daemon.enable = true;

  # Variables de cursor a nivel de sesión: se exportan ANTES de que arranquen
  # XWayland y las apps X11, para que todas usen el tema Bibata (incluido Steam/Spotify).
  environment.sessionVariables = {
    XCURSOR_THEME = "Bibata-Modern-Classic";
    XCURSOR_SIZE = "24";
    # ANTERIOR: sesión Wayland/X11 en QWERTY US
    # XKB_DEFAULT_LAYOUT = "us";
    # XKB_DEFAULT_VARIANT = "";
    XKB_DEFAULT_LAYOUT = "us,us";
    XKB_DEFAULT_VARIANT = "colemak_dh,";
    XKB_DEFAULT_OPTIONS = "terminate:ctrl_alt_bksp";
    # MangoHUD: ruta del config + dlsym para OpenGL (juegos 2D/GameMaker)
    MANGOHUD_CONFIGFILE = "/home/ricky/.config/MangoHUD/MangoHUD.conf";
    MANGOHUD_DLSYM = "1";
  };



  # python3.14-doc no compila (sphinx 9.2: falta tools/static/search_scorer.js).
  # documentation.doc.enable mete la salida "doc" de todo en system-path.
  documentation.doc.enable = false;

  # this value at the release version of the first install of this system.
  # Before changing this value read the documentation for this option
  # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
  system.stateVersion = "26.05"; # Did you read the comment?

}
