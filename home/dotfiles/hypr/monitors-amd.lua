-- ===== MONITORES (host: amd) =====
-- RX 7600: el Samsung U28E590 4K esta conectado por DISPLAYPORT => el output
-- ahora es DP-1 (antes HDMI-A-1). Que GANA uno con el DP en este panel:
--   * 3840x2160 @ 60Hz: el HDMI del U28E590 es 1.4 y topa en 4K@30. El DP 1.2
--     si lleva 4K@60 con banda de sobra (RGB 4:4:4, sin compresion).
--   * Nada de VRR/FreeSync: este panel NO lo soporta (confirmado en vivo:
--     DRM "connector DP-1 incapable of vrr"). NO poner vrr=1 aqui.
--   * Hotplug y renegociacion mas fiables que HDMI (menos pantallas negras
--     al despertar del DPMS).
-- 4K NATIVO con scale=2: area logica 1920x1080 (mismo tamano de UI que el
-- viejo 1080p) pero nitido de verdad. Los juegos siguen renderizando a la
-- resolucion que elijas DENTRO del juego (1080p recomendado en la RX 7600);
-- el modo del monitor no los limita. Escala ENTERA => sin borrosidad ni en
-- XWayland. (Por HDMI esto era imposible: el 1.4 del panel solo daba 4K@30.)
hl.monitor({ output = "DP-1", mode = "3840x2160@60", position = "0x0", scale = 2 })

-- ===== WORKSPACES ANCLADOS AL MONITOR PRINCIPAL =====
-- El host amd solo tiene un monitor fisico (DP-1): los workspaces 1-10 quedan
-- anclados a DP-1.
hl.workspace_rule({ workspace = "1", monitor = "DP-1", persistent = true })
hl.workspace_rule({ workspace = "2", monitor = "DP-1", persistent = true })
hl.workspace_rule({ workspace = "3", monitor = "DP-1", persistent = true })
hl.workspace_rule({ workspace = "4", monitor = "DP-1", persistent = true })
hl.workspace_rule({ workspace = "5", monitor = "DP-1", persistent = true })
hl.workspace_rule({ workspace = "6", monitor = "DP-1", persistent = true })
hl.workspace_rule({ workspace = "7", monitor = "DP-1", persistent = true })
hl.workspace_rule({ workspace = "8", monitor = "DP-1", persistent = true })
hl.workspace_rule({ workspace = "9", monitor = "DP-1", persistent = true })
hl.workspace_rule({ workspace = "10", monitor = "DP-1", persistent = true })
