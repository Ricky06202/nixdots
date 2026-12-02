-- ===== MONITORES (host: amd) =====
-- RX 7600: el Samsung U28E590 4K esta conectado por DISPLAYPORT => el output
-- ahora es DP-1 (antes HDMI-A-1). Que GANA uno con el DP en este panel:
--   * 3840x2160 @ 60Hz: el HDMI del U28E590 es 1.4 y topa en 4K@30. El DP 1.2
--     si lleva 4K@60 con banda de sobra (RGB 4:4:4, sin compresion).
--   * Nada de VRR/FreeSync: este panel NO lo soporta (confirmado en vivo:
--     DRM "connector DP-1 incapable of vrr"). NO poner vrr=1 aqui.
--   * Hotplug y renegociacion mas fiables que HDMI (menos pantallas negras
--     al despertar del DPMS).
-- 1080p con scale=1 (2026-12): menos VRAM y menos trabajo de composicion que
-- 4K@scale2. El area logica sigue siendo 1920x1080, asi que caelestia, el
-- cursor (24) y las fuentes conservan el mismo tamano aparente; solo se pierde
-- nitidez. A 1080p el panel solo ofrece 60 Hz (60.00/59.94 en
-- `hyprctl monitors all`): 60 es el maximo.
hl.monitor({ output = "DP-1", mode = "1920x1080@60", position = "0x0", scale = 1 })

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
