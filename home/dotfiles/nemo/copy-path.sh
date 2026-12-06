#!/usr/bin/env bash
# Copia una ruta al portapapeles (acción de Nemo) lista para pegar en terminal.
path="${1:-$PWD}"
escaped=${path//\'/\'\\\'\'}
printf "cd '%s'" "$escaped" | wl-copy
notify-send -a Nemo "Ruta copiada" "cd '$escaped'" -t 2000
