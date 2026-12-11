#!/usr/bin/env bash
# Apps de inicio con arranque escalonado para no saturar la RAM.
# Cada app cae en su workspace automáticamente por window rules (hyprland.lua).
# OBS se abre manual (saturaba la GPU al inicio).

/run/current-system/sw/libexec/polkit-gnome-authentication-agent-1 &
xsettingsd &
firefox &
blueman-applet &
sleep 8
vesktop &
zapzap &
# VS Code (editor principal): ventana propia, siempre en el ws 5 por la regla de
# hyprland.lua. opencode ya NO auto-arranca; se abre manualmente cuando se quiera.
if command -v code >/dev/null 2>&1; then
  setsid nohup code >/dev/null 2>&1 &
fi
disown -a

# --- Feishin (musica) al inicio ------------------------------------------------
# Feishin (cliente Navidrome) reemplazo a Spotify.
# Steam no auto-arranca: se abre a mano cuando se juega.
nohup feishin >/dev/null 2>&1 &

# --- Claude Desktop (Remote Control) ------------------------------------------
# Arranca al inicio para que Remote Control esté disponible desde otros dispositivos.
nohup claude-desktop >/dev/null 2>&1 &

# --- Motrix (gestor de descargas) ----------------------------------------------
nohup motrix >/dev/null 2>&1 &
disown -a
