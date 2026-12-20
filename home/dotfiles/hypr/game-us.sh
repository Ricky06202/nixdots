#!/usr/bin/env bash
# Los juegos de Proton corren en XWayland y leen el keymap del servidor X.
# Hyprland lo inicializa en Colemak-DH (XKB_DEFAULT_VARIANT), y cambiar el
# layout del compositor con `hyprctl switchxkblayout` NO toca ese keymap: hay
# que usar `setxkbmap`. Este wrapper pone US en XWayland ANTES de lanzar el
# juego y restaura Colemak al salir. Las apps Wayland no se tocan.
#
# Uso en Steam (Propiedades > Opciones de lanzamiento):
#   /home/ricky/.config/hypr/game-us.sh %command%
#
# Con GAME_US_HYPR=1 también cambia el keymap de Hyprland a US, para apps
# Wayland nativas como el Epic Games Launcher. No basta `switchxkblayout`:
# muchos juegos (SDL, etc.) ignoran el grupo activo y siempre usan el grupo 0,
# así que se intercambian las variantes ("colemak_dh," -> ",colemak_dh") para
# que el grupo 0 sea US. Mientras corre, TODAS las apps Wayland quedan en US;
# al salir se restauran las variantes originales.

layout="${XKB_DEFAULT_LAYOUT:-us,us}"
variant="${XKB_DEFAULT_VARIANT:-colemak_dh,}"
options="${XKB_DEFAULT_OPTIONS:-}"

restore() {
    if [ -n "$options" ]; then
        setxkbmap -layout "$layout" -variant "$variant" -option "$options" >/dev/null 2>&1
    else
        setxkbmap -layout "$layout" -variant "$variant" >/dev/null 2>&1
    fi
    if [ "${GAME_US_HYPR:-0}" = 1 ]; then
        hyprctl eval "hl.config({ input = { kb_variant = \"$variant\" } })" >/dev/null 2>&1
    fi
}
trap restore EXIT INT TERM HUP

if [ "${GAME_US_HYPR:-0}" = 1 ]; then
    hyprctl eval 'hl.config({ input = { kb_variant = ",colemak_dh" } })' >/dev/null 2>&1 || true
fi

setxkbmap -layout us >/dev/null 2>&1 || true
# Algunos juegos/Proton resetean el keymap al arrancar; reaplicar un poco después.
(sleep 4 && setxkbmap -layout us >/dev/null 2>&1) &
(sleep 10 && setxkbmap -layout us >/dev/null 2>&1) &

"$@"
