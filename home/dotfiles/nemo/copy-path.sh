#!/usr/bin/env bash
# Copia una ruta al portapapeles (acción de Nemo).
path="${1:-$PWD}"
printf '%s' "$path" | wl-copy
notify-send -a Nemo "Ruta copiada" "$path" -t 2000
