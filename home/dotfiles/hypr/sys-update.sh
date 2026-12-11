#!/usr/bin/env bash
# Actualiza el sistema (lo mismo que el alias `update`) dejando estado y log
# para el botón de la barra de Caelestia (UpdateButton.qml / UpdatePopout.qml).
#
# Corre dentro de sys-update.service (home/default.nix): lo arranca el botón o
# el timer al iniciar sesión, y sigue aunque el shell se reinicie a mitad.
#   ~/.cache/sys-update/state    -> "running <epoch>" | "ok <epoch>" | "error <epoch> <code>"
#   ~/.cache/sys-update/log      -> salida completa del último update
#   ~/.cache/sys-update/changes  -> "@<epoch>" + "paquete: vieja → nueva" del último OK
#
# nixos-rebuild va con `sudo -n`: la regla NOPASSWD está en shared/default.nix.
# @host@ lo reemplaza home/default.nix con el hostName del flake.
set -uo pipefail

export PATH="/run/wrappers/bin:/etc/profiles/per-user/$USER/bin:/run/current-system/sw/bin:$PATH"

repo=/home/ricky/Dev/nixdots
host=@host@
dir="$HOME/.cache/sys-update"
log="$dir/log"
state="$dir/state"

changes="$dir/changes"

mkdir -p "$dir"
: >"$log"
echo "running $(date +%s)" >"$state"

step() { printf '\n==> %s\n' "$*" >>"$log"; }

# Al arrancar (timer) la red puede no estar lista todavía.
step "Esperando red"
nm-online -q -t 120 >>"$log" 2>&1 || true

old=$(readlink -f /run/current-system)

(
  cd "$repo" &&
    step "nix flake update" && nix flake update &&
    step "ChatGPT" && ./packages/chatgpt-official/update.sh &&
    step "nixos-rebuild switch ($host)" &&
    sudo -n /run/current-system/sw/bin/nixos-rebuild switch --flake "$repo#$host" &&
    step "Flatpak" && flatpak update -y --noninteractive
) >>"$log" 2>&1
rc=$?

if [ "$rc" -eq 0 ]; then
  # Novedades para el popout: paquetes con cambio de versión entre el sistema
  # anterior y el nuevo. Primera línea "@<epoch>" = cuándo fue este update OK
  # (el archivo solo se reescribe si salió bien).
  new=$(readlink -f /run/current-system)
  {
    echo "@$(date +%s)"
    if [ "$old" != "$new" ]; then
      nix store diff-closures "$old" "$new" 2>/dev/null |
        sed -E 's/\x1b\[[0-9;]*m//g; s/, [-+]?[0-9.]+ [KMG]iB$//; s/\b([0-9a-f]{7})[0-9a-f]{33}\b/\1/g' |
        grep '→' || true
    fi
  } >"$changes.tmp" && mv "$changes.tmp" "$changes"
  n=$(($(wc -l <"$changes") - 1))

  # Limpieza tras cada update OK: dispara nix-gc.service (mismas opciones que
  # nix.gc en shared/default.nix) en segundo plano; el timer semanal queda de respaldo.
  step "Lanzando nix-gc"
  sudo -n /run/current-system/sw/bin/systemctl start --no-block nix-gc.service >>"$log" 2>&1 || true

  step "Listo ($n paquetes con versión nueva)"
  echo "ok $(date +%s)" >"$state"
  if [ "$n" -gt 0 ]; then
    notify-send -a "Sistema" -i system-software-update "Sistema actualizado" "$n paquetes con versión nueva."
  else
    notify-send -a "Sistema" -i system-software-update "Sistema al día" "No había nada nuevo."
  fi
else
  last=$(grep -v '^\s*$' "$log" | tail -n 3)
  step "Falló (código $rc)"
  echo "error $(date +%s) $rc" >"$state"
  notify-send -a "Sistema" -u critical -i dialog-error "Falló la actualización" "$last"
fi
exit "$rc"
