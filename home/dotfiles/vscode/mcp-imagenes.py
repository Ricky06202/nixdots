#!/usr/bin/env python3
"""mcp-imagenes — MCP (stdio) para buscar y descargar imagenes libres de Openverse.

Pensado para modelos locales chicos (Qwen 9B en Copilot): el modelo nunca toca
URLs. `buscar_imagenes` devuelve una lista numerada y `descargar_imagen` baja la
elegida por numero, verifica que sea una imagen de verdad (si falla usa la
miniatura de Openverse) y devuelve la ruta local y la atribucion.
Solo stdlib; habla JSON-RPC 2.0 por stdin/stdout (una linea por mensaje).
"""
import json
import os
import re
import sys
import urllib.parse
import urllib.request

API = "https://api.openverse.org/v1/images/"
UA = "mcp-imagenes/1.0 (nixdots; uso personal)"
MAX_BYTES = 15 * 1024 * 1024
EXT = {"image/jpeg": ".jpg", "image/png": ".png", "image/gif": ".gif",
       "image/webp": ".webp", "image/svg+xml": ".svg", "image/avif": ".avif"}

ultimos = []  # resultados de la ultima busqueda (indice = numero - 1)

TOOLS = [
    {
        "name": "buscar_imagenes",
        "description": (
            "Busca imagenes con licencia libre en Openverse. Devuelve una lista numerada "
            "(titulo, licencia, autor, tamano). Despues usa descargar_imagen con el numero. "
            "Escribe la consulta en ingles para mejores resultados."
        ),
        "inputSchema": {
            "type": "object",
            "properties": {
                "consulta": {"type": "string", "description": "Que buscar, en ingles (ej: 'orange cat')"},
                "cantidad": {"type": "integer", "description": "Cuantos resultados (1-10, default 5)"},
                "comercial": {"type": "boolean", "description": "true = solo licencias que permiten uso comercial"},
            },
            "required": ["consulta"],
        },
    },
    {
        "name": "descargar_imagen",
        "description": (
            "Descarga a una carpeta del proyecto una imagen de la ultima busqueda, por su numero. "
            "Verifica que sea una imagen real. Devuelve la ruta del archivo y el texto de atribucion "
            "para poner en el codigo."
        ),
        "inputSchema": {
            "type": "object",
            "properties": {
                "numero": {"type": "integer", "description": "Numero de la lista de buscar_imagenes"},
                "carpeta": {"type": "string", "description": "Carpeta destino ABSOLUTA dentro del proyecto (ej: /home/usuario/proyecto/img)"},
                "nombre": {"type": "string", "description": "Nombre de archivo sin extension (opcional)"},
            },
            "required": ["numero", "carpeta"],
        },
    },
]


def http_get(url, accept=None):
    req = urllib.request.Request(url, headers={"User-Agent": UA, **({"Accept": accept} if accept else {})})
    return urllib.request.urlopen(req, timeout=30)


def buscar(args):
    global ultimos
    consulta = str(args.get("consulta", "")).strip()
    if not consulta:
        return "Falta la consulta."
    n = max(1, min(int(args.get("cantidad") or 5), 10))
    params = {"q": consulta, "page_size": n, "mature": "false"}
    if args.get("comercial"):
        params["license_type"] = "commercial"
    with http_get(API + "?" + urllib.parse.urlencode(params), "application/json") as r:
        data = json.load(r)
    ultimos = data.get("results", [])[:n]
    if not ultimos:
        return f"Sin resultados para '{consulta}'. Prueba otras palabras en ingles."
    lineas = [f"Resultados para '{consulta}' (usa descargar_imagen con el numero):"]
    for i, r in enumerate(ultimos, 1):
        lic = f"CC {r.get('license', '?').upper()} {r.get('license_version') or ''}".strip()
        if r.get("license") in ("cc0", "pdm"):
            lic = r["license"].upper()
        tam = f"{r.get('width')}x{r.get('height')}" if r.get("width") else "tamano ?"
        lineas.append(f"{i}. {r.get('title') or 'Sin titulo'} — {lic} — {r.get('creator') or 'autor desconocido'} — {tam}")
        lineas.append(f"   vista previa: {r.get('thumbnail')}")
    return "\n".join(lineas)


def bajar(url):
    """Devuelve (bytes, content_type) o lanza si no es una imagen valida."""
    with http_get(url) as r:
        ctype = (r.headers.get("Content-Type") or "").split(";")[0].strip().lower()
        if not ctype.startswith("image/"):
            raise ValueError(f"no es imagen ({ctype or 'sin tipo'})")
        data = r.read(MAX_BYTES + 1)
    if len(data) > MAX_BYTES:
        raise ValueError("pesa mas de 15 MB")
    if len(data) < 200:
        raise ValueError("archivo vacio o roto")
    return data, ctype


def descargar(args):
    if not ultimos:
        return "Primero usa buscar_imagenes."
    num = int(args.get("numero") or 0)
    if not 1 <= num <= len(ultimos):
        return f"Numero invalido: elige entre 1 y {len(ultimos)}."
    carpeta = os.path.abspath(os.path.expanduser(str(args.get("carpeta") or "")))
    home = os.path.expanduser("~")
    if not carpeta.startswith(home + os.sep):
        return f"La carpeta debe estar dentro de {home} (recibi: {carpeta})."
    r = ultimos[num - 1]
    errores = []
    data = ctype = None
    usada = None
    for etiqueta, url in (("original", r.get("url")), ("miniatura", r.get("thumbnail"))):
        if not url:
            continue
        try:
            data, ctype = bajar(url)
            usada = etiqueta
            break
        except Exception as e:  # noqa: BLE001 - se reporta al modelo
            errores.append(f"{etiqueta}: {e}")
    if data is None:
        return "No se pudo descargar: " + "; ".join(errores)
    base = args.get("nombre") or r.get("title") or f"imagen-{num}"
    base = re.sub(r"[^a-zA-Z0-9_-]+", "-", base).strip("-").lower()[:50] or f"imagen-{num}"
    os.makedirs(carpeta, exist_ok=True)
    ruta = os.path.join(carpeta, base + EXT.get(ctype, ".img"))
    i = 2
    while os.path.exists(ruta):
        ruta = os.path.join(carpeta, f"{base}-{i}{EXT.get(ctype, '.img')}")
        i += 1
    with open(ruta, "wb") as f:
        f.write(data)
    lic = r.get("license", "?")
    atrib = (f"\"{r.get('title') or 'Sin titulo'}\" por {r.get('creator') or 'autor desconocido'}, "
             f"licencia CC {lic.upper()} {r.get('license_version') or ''}".strip()
             + f" — {r.get('foreign_landing_url') or r.get('url')}")
    nota = "" if usada == "original" else f" (el original fallo: {'; '.join(errores)}; se uso la miniatura)"
    pide = lic not in ("cc0", "pdm")
    return (f"Guardada en: {ruta} ({len(data) // 1024} KB, {ctype}){nota}\n"
            f"Atribucion{' (obligatoria)' if pide else ' (opcional)'}: {atrib}\n"
            f"Usa la ruta relativa desde el archivo HTML/CSS que la muestre.")


def responder(id_, result=None, error=None):
    msg = {"jsonrpc": "2.0", "id": id_}
    if error:
        msg["error"] = error
    else:
        msg["result"] = result
    sys.stdout.write(json.dumps(msg, ensure_ascii=False) + "\n")
    sys.stdout.flush()


def main():
    for linea in sys.stdin:
        linea = linea.strip()
        if not linea:
            continue
        try:
            msg = json.loads(linea)
        except ValueError:
            continue
        metodo, id_ = msg.get("method"), msg.get("id")
        if id_ is None:  # notificacion (initialized, cancelled...)
            continue
        if metodo == "initialize":
            ver = (msg.get("params") or {}).get("protocolVersion") or "2025-06-18"
            responder(id_, {"protocolVersion": ver, "capabilities": {"tools": {}},
                            "serverInfo": {"name": "imagenes", "version": "1.0"}})
        elif metodo == "ping":
            responder(id_, {})
        elif metodo == "tools/list":
            responder(id_, {"tools": TOOLS})
        elif metodo == "tools/call":
            p = msg.get("params") or {}
            fn = {"buscar_imagenes": buscar, "descargar_imagen": descargar}.get(p.get("name"))
            if not fn:
                responder(id_, error={"code": -32602, "message": f"tool desconocida: {p.get('name')}"})
                continue
            try:
                texto, err = fn(p.get("arguments") or {}), False
            except Exception as e:  # noqa: BLE001
                texto, err = f"Error: {e}", True
            responder(id_, {"content": [{"type": "text", "text": texto}], "isError": err})
        else:
            responder(id_, error={"code": -32601, "message": f"metodo no soportado: {metodo}"})


if __name__ == "__main__":
    main()
