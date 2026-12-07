#!/usr/bin/env bash
# Actualiza version y hash del .deb oficial de ChatGPT en default.nix.
# OpenAI solo publica una URL /latest: cada release nueva rompe el hash fijo.
# Este script descarga el deb, lee su version y reescribe default.nix.
# Uso: packages/chatgpt-official/update.sh   (lo llama el alias `update`)
set -euo pipefail

nix_file="$(dirname "$(readlink -f "$0")")/default.nix"
url="https://persistent.oaistatic.com/codex-app-prod/linux/deb/latest/chatgpt_amd64.deb"

json=$(nix store prefetch-file --json --name chatgpt_amd64.deb "$url")
hash=$(sed -E 's/.*"hash":"([^"]+)".*/\1/' <<<"$json")
path=$(sed -E 's/.*"storePath":"([^"]+)".*/\1/' <<<"$json")
version=$(nix shell nixpkgs#dpkg --command dpkg-deb -f "$path" Version)

if grep -qF "hash = \"$hash\";" "$nix_file"; then
  echo "chatgpt: ya esta en $version"
  exit 0
fi

sed -i -E \
  -e "s|^(  version = )\"[^\"]+\";|\1\"$version\";|" \
  -e "s|^(      hash = )\"sha256-[^\"]+\";|\1\"$hash\";|" \
  "$nix_file"

grep -qF "hash = \"$hash\";" "$nix_file" || { echo "chatgpt: no pude actualizar $nix_file" >&2; exit 1; }
echo "chatgpt: actualizado a $version"
