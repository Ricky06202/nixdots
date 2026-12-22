#!/usr/bin/env bash
# Bloquea la sesion sin apagar la pantalla.
# El idle de Caelestia esta desactivado (timeouts=[]).

if ! caelestia shell lock lock >/dev/null 2>&1; then
    hyprctl eval 'hl.dispatch(hl.dsp.global("caelestia:lock"))' >/dev/null 2>&1
fi
