#!/usr/bin/env bash
# Rota el wallpaper de Caelestia: elige una foto aleatoria de ~/Imágenes/wallpapers
# y delega en el CLI nativo (caelestia wallpaper -f), que regenera los colores
# Material You (dynamic) y el thumbnail, igual que la rotación desde la GUI.
# También copia el wallpaper a ~/.cache/hypr/wallpaper.jpg para que hyprlock
# (pantalla de bloqueo) muestre el mismo fondo.

WALL_DIR="$HOME/Imágenes/wallpapers"
LOCK_WALL="$HOME/.cache/hypr/wallpaper.jpg"
STATE_DIR="$HOME/.local/state/caelestia/wallpaper"

mkdir -p "$(dirname "$LOCK_WALL")"

if [ ! -d "$WALL_DIR" ] || [ -z "$(ls -A "$WALL_DIR" 2>/dev/null)" ]; then
    exit 0
fi

# Elige una imagen al azar (los wallpapers son symlinks al store: usar find -L /
# -type f o -type l para no dejarlos fuera, y excluir los .hm-bak de home-manager).
# Solo imagenes: los videos (Animated/) quedan fuera de la rotacion
# (consumen VRAM/GPU de forma continua). Siguen disponibles a mano desde la GUI.
PICK=$(find -L "$WALL_DIR" -maxdepth 2 -type f ! -name "*.hm-bak" \
    \( -iname "*.jpg" -o -iname "*.jpeg" -o -iname "*.png" -o -iname "*.webp" \) \
    2>/dev/null | shuf -n 1)

if [ -n "$PICK" ]; then
    # Delegar en el CLI nativo (actualiza current/path.txt/thumbnail y regenera
    # los colores dynamic). Si el CLI no está en el PATH, volver al symlink a mano.
    if command -v caelestia >/dev/null 2>&1; then
        # Asegurar scheme dynamic en modo OSCURO: la rotación devuelve colores
        # Material You sin salirse del dark (aunque el state traiga light).
        caelestia scheme set -n dynamic -m dark 2>/dev/null || true
        # --no-smart: regenera colores dynamic desde el wallpaper sin cambiar a
        # modo claro (evita flashbang). El modo/variant se mantienen como están.
        caelestia wallpaper -f "$PICK" --no-smart
        # Sin 'hyprctl reload': recargar la config resetea el layout de teclado
        # (y el estado por ventana, p.ej. Colemak con Super+Shift+T). Los bordes
        # toman los colores nuevos de scheme/current.lua en el próximo reload/login.
    else
        STATE_DIR="$HOME/.local/state/caelestia/wallpaper"
        mkdir -p "$STATE_DIR"
        ln -sf "$PICK" "$STATE_DIR/current"
        echo "$PICK" > "$STATE_DIR/path.txt"
    fi
    # El origen es 444 (store), así que cp heredaría el permiso de solo lectura
    # y bloquearía la siguiente rotación: copiar a temporal + mv.
    cp -f "$PICK" "$LOCK_WALL.tmp.$$" && mv -f "$LOCK_WALL.tmp.$$" "$LOCK_WALL"
fi