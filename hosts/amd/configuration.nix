# PC AMD — specs reales:
#   CPU:  AMD Ryzen 5 5500 (6c/12t, Zen 3)
#   GPU:  ASRock Challenger OC RX 7600 8GB (RDNA3, amdgpu/Mesa nativos)
#   MB:   Gigabyte B550M K (Micro ATX, AM4)
#   RAM:  2x 16GB DDR4-3200 CL22 Silicon Power (32GB total)
#   SSD:  ADATA LEGEND 860 500GB NVMe PCIe 4.0
#   PSU:  MSI MAG A550BN 550W 80+ Bronze

{ pkgs, config, ... }:

let
  # Usuario de la sesión gráfica (greetd -> cage -> Hyprland).
  guiUser = "ricky";
  janRemoteIcon192 = ../../home/dotfiles/openhands/icons/jan-remoto-icon-192.png;
  janRemoteIcon512 = ../../home/dotfiles/openhands/icons/jan-remoto-icon-512.png;
  janRemoteChatPage = ../../home/dotfiles/openhands/jan-chat.html;
  janRemoteChatCss = ../../home/dotfiles/openhands/jan-chat.css;
  janRemoteChatJs = ../../home/dotfiles/openhands/jan-chat.js;

  # Manifest propio para que Canvas se pueda instalar como PWA desde el
  # teléfono. Las imágenes las sirve el frontend oficial de Agent Canvas.
  janRemoteManifest = pkgs.writeText "jan-remoto.webmanifest" (builtins.toJSON {
    id = "/chat";
    name = "Jan Remoto";
    short_name = "Jan";
    description = "Jan local en la PC de Ricky";
    start_url = "/chat";
    scope = "/";
    display = "standalone";
    orientation = "any";
    background_color = "#15141b";
    theme_color = "#15141b";
    icons = [
      {
        src = "/jan-remoto-icon-192.png";
        sizes = "192x192";
        type = "image/png";
      }
      {
        src = "/jan-remoto-icon-512.png";
        sizes = "512x512";
        type = "image/png";
        purpose = "any";
      }
    ];
  });

  # PWA installable, but intentionally no offline cache: the PC/model must be
  # reachable for conversations, and private chats must not be cached on-phone.
  janRemoteServiceWorker = pkgs.writeText "jan-remoto-service-worker.js" ''
    self.addEventListener("install", (event) => event.waitUntil(self.skipWaiting()));
    self.addEventListener("activate", (event) => event.waitUntil(self.clients.claim()));
  '';
  janRemotePwaRegister = pkgs.writeText "jan-remoto-pwa-register.js" ''
    if ("serviceWorker" in navigator) {
      navigator.serviceWorker.register("/service-worker.js", { scope: "/" })
        .catch((error) => console.warn("Jan Remote PWA registration failed", error));
    }
  '';

  # El reverse proxy es loopback-only; Tailscale Serve añade HTTPS privado.
  canvasProxyHeaders = ''
    proxy_http_version 1.1;
    proxy_set_header Host $host;
    proxy_set_header X-Real-IP $remote_addr;
    proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    proxy_set_header X-Forwarded-Proto https;
    proxy_set_header Upgrade $http_upgrade;
    proxy_set_header Connection $connection_upgrade;
    proxy_buffering off;
    proxy_request_buffering off;
    proxy_read_timeout 3600s;
    proxy_send_timeout 3600s;
  '';

  # Hook post-resume. Patrón documentado en systemd.special(7) para enganchar
  # código ANTES de dormir (ExecStart) y DESPUÉS de despertar (ExecStop):
  # el unit se activa con sleep.target y se para al deshacerlo.
  resumeHeal = pkgs.writeShellScript "amdgpu-resume-heal" ''
    set -euo pipefail

    runtime_dir="/run/user/$(id -u ${guiUser})"

    # margen para que el MODE1 reset asiente antes de tocar la KMS
    sleep 4

    # La dGPU (Navi 23 / SOC21) se resetea en cada resume de s2idle: el driver
    # lee dos veces el sign-of-life register del PSP (soc21_need_reset_on_resume)
    # y si cambió asume "suspend abortado" => MODE1 reset. El reset es correcto
    # en kernel, pero aquamarine no re-adquiere el estado de KMS, así que la
    # CRTC se queda con el framebuffer anterior al suspend. Un reload fuerza un
    # modeset limpio y repinta la pantalla.
    sig="$(ls "$runtime_dir"/hypr/ 2>/dev/null | grep -v '\.socket' | head -n1 || true)"

    if [ -n "$sig" ]; then
      for _ in 1 2 3; do
        if runuser -u ${guiUser} -- env \
             HYPRLAND_INSTANCE_SIGNATURE="$sig" \
             XDG_RUNTIME_DIR="$runtime_dir" \
             hyprctl reload
        then
          break
        fi
        sleep 3
      done
    else
      echo "amdgpu-resume-heal: Hyprland no corre, nada que re-modesetear" >&2
    fi

    # El xhci_hcd tambien se resetea al despertar ("xHC error in resume, Reinit")
    # y Hyprland se queda sin teclado/ratón. Re-disparar udev (solo input de
    # usuario, no power-button/video-bus) para que libinput los vuelva a leer.
    udevadm trigger --subsystem-match=input --property-match=ID_INPUT_KEYBOARD=1 || true
    udevadm trigger --subsystem-match=input --property-match=ID_INPUT_MOUSE=1 || true
    udevadm settle || true
  '';
in

{
  imports = [
    ../../shared
    ./hardware-configuration.nix
  ];

  networking.hostName = "amd";

  # App oficial ChatGPT: solo en la PC principal (clausura Nix ~2.7 GiB).
  # Jan YA NO se instala (2026-11-16): era solo chat, no sirve como agente, y su
  # unico modelo util (TwIL 8B) se borro. El modelo local es Qwen3.5-4B (antes 9B)
  # servido por llama-server (:8091); la PWA del celular va derecho a ese
  # endpoint via jan-openai-bridge, asi que NO depende de Jan.
  environment.systemPackages = [
    # Blender con HIP para Cycles en la RX 7600 (blender-hip se quito de nixpkgs;
    # pkgsRocm.blender viene de la cache binaria). Grupos video/render en shared.
    pkgs.pkgsRocm.blender
    (pkgs.callPackage ../../packages/chatgpt-official { inherit pkgs; })
    # opencode-desktop: la app oficial (Electron) de opencode, misma versión que
    # la CLI y mismo config/agentes/provider `local`. Empaqueta el binario de
    # `opencode`, así que hereda el override de bun 1.3.13 (ver shared/default.nix).
    pkgs.opencode-desktop
    # Plugin `docker compose` (el daemon/CLI lo trae virtualisation.docker).
    pkgs.docker-compose
  ];

  # Canvas web privado para programar desde el celular. El agente corre como
  # usuario sin privilegios; solo puede modificar /srv/agent-canvas y su estado
  # privado. Los modelos siguen siendo los de Jan (puerto estable por el bridge).
  services.tailscale.enable = true;

  users.users.agentcanvas = {
    isSystemUser = true;
    group = "users";
    home = "/var/lib/agent-canvas";
    createHome = true;
    homeMode = "0700";
    description = "OpenHands Agent Canvas sin privilegios";
  };

  systemd.tmpfiles.rules = [
    # Workspace compartido entre ricky y el agente, separado de ~/Dev/keys.
    "d /srv/agent-canvas 2770 ricky users - -"
  ];

  # --- Salud btrfs de forma permanente (host amd, único con este NVMe) ---
  # Scrub mensual detecta corrupción antes de que se convierta en un problema
  # de arranque. No balancea: el módulo de nixpkgs avisa que eso no hace falta
  # en uso normal mientras el filesystem no esté cerca de su capacidad.
  services.btrfs.autoScrub = {
    enable = true;
    fileSystems = [ "/" ];
    interval = "monthly";
  };

  # Balance ligero mensual como red de seguridad: solo mueve block groups con
  # menos del 5% de uso y devuelve el espacio al pool sin asignar. Con el
  # swapfile de 18 GB, btrfs omite esos block groups automáticamente.
  systemd.services.btrfs-balance = {
    description = "Btrfs light balance (salud de metadatos)";
    serviceConfig.Type = "oneshot";
    script = "${pkgs.btrfs-progs}/bin/btrfs balance start -dusage=5 -musage=5 /";
  };
  systemd.timers.btrfs-balance = {
    description = "Btrfs light balance mensual";
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "monthly";
      RandomizedDelaySec = "1h";
      Persistent = true;
    };
  };

  systemd.services.agent-canvas = {
    description = "OpenHands Agent Canvas (Jan Remoto)";
    wantedBy = [ "multi-user.target" ];
    wants = [ "network-online.target" ];
    after = [ "network-online.target" "systemd-tmpfiles-setup.service" ];
    path = with pkgs; [ nodejs_24 uv bashInteractive bun git gh wrangler curl openssh ];
    environment = {
      HOME = "/var/lib/agent-canvas";
      NPM_CONFIG_CACHE = "/var/lib/agent-canvas/.npm";
      UV_CACHE_DIR = "/var/lib/agent-canvas/.cache/uv";
      UV_PYTHON_INSTALL_DIR = "/var/lib/agent-canvas/.local/share/uv/python";
      # LiteLLM no reconoce todavía el ID local de Qwen3-VL; el usuario
      # seleccionará el perfil Qwen antes de adjuntar fotos.
      OPENHANDS_FORCE_VISION = "true";
      CANVAS_VPS_KEY = "%d/vps_key";
    };
    serviceConfig = {
      Type = "simple";
      User = "agentcanvas";
      Group = "users";
      WorkingDirectory = "/srv/agent-canvas";
      ExecStart = "${pkgs.nodejs_24}/bin/npx --yes @openhands/agent-canvas@1.40.0 --host 127.0.0.1 --port 8000";
      Restart = "on-failure";
      RestartSec = "30s";
      UMask = "0007";
      StateDirectory = "agent-canvas";
      StateDirectoryMode = "0700";
      LoadCredential = [ "vps_key:/home/ricky/Dev/keys/agent-canvas/vps_ed25519" ];
      ProtectSystem = "strict";
      ProtectHome = true;
      PrivateTmp = true;
      PrivateDevices = true;
      NoNewPrivileges = true;
      ProtectKernelTunables = true;
      ProtectKernelModules = true;
      ProtectControlGroups = true;
      ProtectClock = true;
      ProtectHostname = true;
      RestrictSUIDSGID = true;
      LockPersonality = true;
      RestrictRealtime = true;
      RestrictAddressFamilies = [ "AF_UNIX" "AF_INET" "AF_INET6" ];
      ReadWritePaths = [ "/srv/agent-canvas" ];
    };
  };

  # Stable, loopback-only OpenAI endpoint for OpenHands. It discovers Jan's
  # random llama.cpp port/key and loads TwIL or Qwen on demand.
  systemd.services.jan-openai-bridge = {
    description = "OpenAI-compatible loopback bridge to Jan";
    wantedBy = [ "multi-user.target" ];
    after = [ "network.target" ];
    path = [ pkgs.bun pkgs.iproute2 ];
    serviceConfig = {
      Type = "simple";
      User = guiUser;
      Group = "users";
      ExecStart = "${pkgs.bun}/bin/bun run ${../../home/dotfiles/openhands/jan-api-bridge.ts}";
      Restart = "on-failure";
      RestartSec = "3s";
      UMask = "0077";
      NoNewPrivileges = true;
      RestrictAddressFamilies = [ "AF_UNIX" "AF_INET" "AF_INET6" "AF_NETLINK" ];
    };
  };

  # PWA façade: adds a named manifest/mobile metadata while proxying Canvas.
  # Only loopback listens here; the phone will reach it through Tailscale Serve.
  services.nginx = {
    enable = true;
    virtualHosts."jan-remoto" = {
      serverName = "localhost";
      listen = [ { addr = "127.0.0.1"; port = 8001; } ];
      extraConfig = ''
        client_max_body_size 25m;
      '';
      locations."= /site.webmanifest" = {
        alias = "${janRemoteManifest}";
        extraConfig = ''
          default_type application/manifest+json;
          add_header Cache-Control "no-cache";
        '';
      };
      locations."= /jan-remoto-icon-192.png" = {
        alias = "${janRemoteIcon192}";
        extraConfig = ''
          default_type image/png;
          add_header Cache-Control "no-cache";
        '';
      };
      locations."= /jan-remoto-icon-512.png" = {
        alias = "${janRemoteIcon512}";
        extraConfig = ''
          default_type image/png;
          add_header Cache-Control "no-cache";
        '';
      };
      locations."= /pwa-register.js" = {
        alias = "${janRemotePwaRegister}";
        extraConfig = ''
          default_type application/javascript;
          add_header Cache-Control "no-cache";
        '';
      };
      locations."= /service-worker.js" = {
        alias = "${janRemoteServiceWorker}";
        extraConfig = ''
          default_type application/javascript;
          add_header Service-Worker-Allowed "/" always;
          add_header Cache-Control "no-cache";
        '';
      };
      locations."= /chat" = {
        alias = "${janRemoteChatPage}";
        extraConfig = ''
          default_type text/html;
          add_header Cache-Control "no-store";
        '';
      };
      locations."= /jan-chat.css" = {
        alias = "${janRemoteChatCss}";
        extraConfig = ''
          default_type text/css;
          add_header Cache-Control "no-cache";
        '';
      };
      locations."= /jan-chat.js" = {
        alias = "${janRemoteChatJs}";
        extraConfig = ''
          default_type application/javascript;
          add_header Cache-Control "no-cache";
        '';
      };
      locations."/jan-api/" = {
        proxyPass = "http://127.0.0.1:14040/";
        extraConfig = ''
          proxy_http_version 1.1;
          proxy_set_header Host $host;
          proxy_set_header X-Real-IP $remote_addr;
          proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
          proxy_set_header Authorization $http_authorization;
          proxy_set_header Accept-Encoding "";
          proxy_buffering off;
          proxy_request_buffering off;
          proxy_read_timeout 900s;
          proxy_send_timeout 900s;
        '';
      };
      locations."/assets/" = {
        proxyPass = "http://127.0.0.1:8000";
        extraConfig = canvasProxyHeaders;
      };
      locations."/" = {
        proxyPass = "http://127.0.0.1:8000";
        extraConfig = ''
          ${canvasProxyHeaders}
          proxy_set_header Accept-Encoding "";
          sub_filter_once on;
          sub_filter '<title>OpenHands</title>' '<title>Jan Remoto</title>';
          sub_filter '</head>' '<link rel="manifest" href="/site.webmanifest"><link rel="icon" type="image/png" sizes="192x192" href="/jan-remoto-icon-192.png"><link rel="apple-touch-icon" href="/jan-remoto-icon-192.png"><meta name="theme-color" content="#15141b"><meta name="apple-mobile-web-app-title" content="Jan"><meta name="apple-mobile-web-app-capable" content="yes"><meta name="mobile-web-app-capable" content="yes"><script src="/pwa-register.js" defer></script></head>';
        '';
      };
    };
  };

  # The systemd unit is deliberately not enabled: first join the PC to your
  # tailnet with `tailscale up`, then start this once. Serve stays private and
  # Tailscale persists the HTTPS route across reboots.
  systemd.services.jan-remoto-tailscale-serve = {
    description = "Expose Jan Remoto PWA over private Tailscale HTTPS";
    after = [ "tailscaled.service" "nginx.service" ];
    requires = [ "tailscaled.service" "nginx.service" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${pkgs.tailscale}/bin/tailscale serve --bg http://127.0.0.1:8001";
    };
  };

  # Microcode AMD (estabilidad/seguridad del CPU).
  hardware.cpu.amd.updateMicrocode = true;

  zramSwap.memoryPercent = 25;

  swapDevices = [ { device = "/swap/swapfile"; size = 8192; } ];

  # docker: acceso al socket /run/docker.sock (equivalente a root en el host).
  users.users.ricky.extraGroups = [ "dialout" "docker" ];

  # Docker daemon + CLI. docker compose se instala arriba en systemPackages.
  virtualisation.docker.enable = true;

  # Blacklistear nouveau: si hay una NVIDIA físicamente presente, no se usa y
  # nouveau solo gasta RAM/CPU.
  boot.blacklistedKernelModules = [ "nouveau" ];

  # Estabilidad de suspend en esta placa (B550M + RX 7600):
  # - mem_sleep_default=s2idle: el handoff al S3 "deep" de la BIOS cuelga el
  #   sistema justo tras "Suspending console(s)" (firmware AM4 con S3 mal
  #   implementado). s2idle usa la ruta de idle del SoC, que sí funciona.
  # - amdgpu.sg_display=0: workaround del hang de display DC en suspend/resume
  #   (el boot ya muestra REG_WAIT timeout en optc32_disable_crtc, DCN 3.2).
  # - secretmem.enable=false: si algun proceso mantiene memfd_secret viva
  #   (p.ej. GnuPG >=2.4), hibernation_available() del kernel 7.x se vuelve
  #   false => /sys/power/disk=[disabled] y suspend-then-hibernate muere con
  #   EPERM. Apagandolo, esos usuarios caen a mlock y la hibernacion revierte.
  # - amdgpu.aspm=0 + pcie_aspm.policy=performance: la dGPU mantiene vivo el
  #   firmware TOS del PSP a traves del s2idle, que es lo que hace que el driver
  #   detecte el "suspend abortado" al despertar. Sin ASPM la cadena no se
  #   apaga y el abort es menos frecuente. NO lo elimina: el MODE1 reset es una
  #   mitigacion deliberada de upstream, asi que ademas hace falta el heal de
  #   abajo para que el modo1 reset no rompa el escritorio.
  boot.kernelParams = [
    "mem_sleep_default=s2idle"
    "amdgpu.sg_display=0"
    "secretmem.enable=false"
    "amdgpu.aspm=0"
    "pcie_aspm.policy=performance"
  ];

  # El MODE1 reset de amdgpu al despertar es correcto en kernel, pero el backend
  # DRM de Hyprland (aquamarine) no lo maneja: tras el reset la CRTC conserva el
  # framebuffer previo al suspend y el escritorio queda congelado, y el xhci_hcd
  # tambien se resetea dejando a Hyprland sin teclado/ratón. Este unit se
  # engancha a sleep.target y devuelve la sesion sola al despertar, sin TTY.
  systemd.services.amdgpu-resume-heal = {
    description = "Re-modeset del compositor tras el MODE1 reset de amdgpu";
    wantedBy = [ "sleep.target" ];
    before = [ "sleep.target" ];
    unitConfig = {
      DefaultDependencies = false;
      StopWhenUnneeded = true;
    };
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${pkgs.coreutils}/bin/true";
      ExecStop = "${resumeHeal}";
    };
    path = with pkgs; [ coreutils hyprland udev util-linux ];
  };
}
