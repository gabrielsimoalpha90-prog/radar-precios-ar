#!/usr/bin/env python3
"""Completa fotos de productos.

Toma los productos con precio y sin foto (los más vendidos primero) y busca la foto por código de
barras (EAN) en dos lugares:

1. Los catálogos públicos de los supermercados con tienda VTEX (Carrefour, Día, Jumbo, ChangoMás):
   es la misma búsqueda que hace cualquier navegador y que ya usa la lectura diaria de tiendas.
   Ahí está la mayoría de los productos de la base SEPA. La foto queda con el nombre de la tienda
   como fuente.
2. Open Food Facts (contenido abierto, CC BY-SA), respetando su límite de uso, si las tiendas no
   tienen el producto.

Los que no tienen foto quedan marcados como revisados y se vuelven a consultar a los 30 días.
"""
from __future__ import annotations

import json
import os
import sys
import time
from concurrent.futures import ThreadPoolExecutor

import requests

sys.path.insert(0, os.path.dirname(__file__))
from sepa import USER_AGENT, conectar, log, resumen  # noqa: E402
from tiendas import UA, ean_valido, imagen_chica  # noqa: E402

LIMITE = int(os.environ.get("LIMITE_IMAGENES", "2500"))
PAUSA = float(os.environ.get("PAUSA_OFF", "0.75"))  # ~80 consultas por minuto (límite de OFF: 100)
TIEMPO_MAX = float(os.environ.get("TIEMPO_MAX_MIN", "22")) * 60  # corta antes del límite del workflow

# Supermercados con catálogo VTEX público, en orden de preferencia (el primero que tenga la foto).
TIENDAS_FOTO = [
    ("www.carrefour.com.ar", "Carrefour"),
    ("diaonline.supermercadosdia.com.ar", "Día"),
    ("www.jumbo.com.ar", "Jumbo"),
    ("www.masonline.com.ar", "ChangoMás"),
]


def foto(sesion: requests.Session, ean: str) -> str | None:
    """Foto de Open Food Facts por código de barras."""
    url = f"https://world.openfoodfacts.org/api/v2/product/{ean}.json"
    for intento in range(3):
        try:
            r = sesion.get(url, params={"fields": "image_front_url,image_url,image_front_small_url"}, timeout=20)
            if r.status_code == 404:
                return None
            if r.status_code == 429:
                time.sleep(30 * (intento + 1))
                continue
            r.raise_for_status()
            p = (r.json() or {}).get("product") or {}
            for k in ("image_front_url", "image_url", "image_front_small_url"):
                v = p.get(k)
                if isinstance(v, str) and v.startswith("https://"):
                    return v
            return None
        except requests.RequestException:
            time.sleep(5 * (intento + 1))
    return None


def foto_en_tienda(sesion: requests.Session, dominio: str, ean: str) -> str | None:
    """Foto del producto con ese código de barras en el catálogo público de una tienda VTEX."""
    try:
        r = sesion.get(f"https://{dominio}/api/catalog_system/pub/products/search",
                       params={"fq": f"alternateIds_Ean:{ean}"}, timeout=12)
        if r.status_code not in (200, 206):
            return None
        productos = r.json() or []
    except (requests.RequestException, ValueError):
        return None
    if not isinstance(productos, list):
        return None
    for p in productos:
        for it in (p.get("items") or []) if isinstance(p, dict) else []:
            # Solo si el código coincide: algunas tiendas devuelven parecidos.
            if ean_valido(it.get("ean")) != ean:
                continue
            for img in it.get("images") or []:
                url = imagen_chica(img.get("imageUrl")) if isinstance(img, dict) else None
                if url:
                    return url
    return None


def foto_tiendas(pool: ThreadPoolExecutor, sesion: requests.Session, ean: str) -> tuple[str, str] | None:
    """Consulta las tiendas en paralelo y se queda con la primera de la lista que tenga foto."""
    resultados = list(pool.map(lambda t: foto_en_tienda(sesion, t[0], ean), TIENDAS_FOTO))
    for (_, nombre), url in zip(TIENDAS_FOTO, resultados):
        if url:
            return url, nombre
    return None


def guardar(con, lote: list[dict]) -> int:
    with con.cursor() as cur:
        cur.execute("select ingesta.guardar_imagenes(%s::jsonb)", (json.dumps(lote),))
        return cur.fetchone()[0]


def main() -> int:
    con = conectar()
    con.autocommit = True
    with con.cursor() as cur:
        cur.execute("select producto_id, ean from ingesta.productos_sin_imagen(%s)", (LIMITE,))
        pendientes = cur.fetchall()
    log(f"Productos sin foto a revisar: {len(pendientes)}")
    sesion_off = requests.Session()
    sesion_off.headers["User-Agent"] = USER_AGENT
    sesion_tiendas = requests.Session()
    sesion_tiendas.headers.update({"User-Agent": UA, "Accept": "application/json"})
    adaptador = requests.adapters.HTTPAdapter(pool_connections=len(TIENDAS_FOTO), pool_maxsize=len(TIENDAS_FOTO) * 2)
    sesion_tiendas.mount("https://", adaptador)

    lote: list[dict] = []
    de_tiendas, de_off, guardadas, revisados = 0, 0, 0, 0
    inicio = time.time()
    with ThreadPoolExecutor(max_workers=len(TIENDAS_FOTO)) as pool:
        for i, (pid, ean) in enumerate(pendientes, 1):
            if time.time() - inicio > TIEMPO_MAX:
                log("Se alcanzó el tiempo máximo: el resto queda para la próxima corrida.")
                break
            item: dict = {"producto_id": pid, "imagen_url": None}
            encontrada = foto_tiendas(pool, sesion_tiendas, ean)
            if encontrada:
                item["imagen_url"], item["fuente"] = encontrada
                de_tiendas += 1
            else:
                url = foto(sesion_off, ean)
                if url:
                    item["imagen_url"] = url
                    de_off += 1
                time.sleep(PAUSA)  # la pausa es por Open Food Facts
            lote.append(item)
            revisados = i
            if len(lote) >= 50:
                guardadas += guardar(con, lote)
                lote = []
                log(f"  {i}/{len(pendientes)} revisados: {de_tiendas} fotos de tiendas, {de_off} de Open Food Facts")
    if lote:
        guardadas += guardar(con, lote)
    con.close()
    total = de_tiendas + de_off
    resumen(f"## Fotos de productos\n\nRevisados: {revisados}. Con foto nueva: {total} "
            f"({de_tiendas} de tiendas, {de_off} de Open Food Facts).")
    log(f"Listo: {total} fotos nuevas ({de_tiendas} de tiendas, {de_off} de Open Food Facts); "
        f"{guardadas} productos actualizados.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
