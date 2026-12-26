#!/usr/bin/env python3
"""Completa fotos de productos.

Toma los productos con precio y sin foto (los más vendidos primero) y busca la foto por código de
barras (EAN) en dos lugares:

1. Los catálogos públicos de los supermercados con tienda VTEX (Carrefour, Día, Jumbo, ChangoMás),
   de a una tienda por vez y con pausa: es la misma búsqueda que hace cualquier navegador y que ya
   usa la lectura diaria de tiendas.
   Ahí está la mayoría de los productos de la base SEPA. La foto queda con el nombre de la tienda
   como fuente.
2. Open Food Facts (contenido abierto, CC BY-SA), respetando su límite de uso, si las tiendas no
   tienen el producto.

Los que no tienen foto quedan marcados como revisados y se vuelven a consultar a los 30 días.

El código de barras se prueba tal cual y sin los ceros de adelante: la base SEPA guarda muchos
códigos cortos (UPC) completados con ceros ("0040008650593") y las tiendas los tienen sin ellos
("40008650593"). Se revisan varios productos a la vez (HILOS_FOTOS), sin pasar el ritmo por tienda
ni el límite de Open Food Facts.
"""
from __future__ import annotations

import json
import os
import sys
import threading
import time
from concurrent.futures import ThreadPoolExecutor

import requests

sys.path.insert(0, os.path.dirname(__file__))
from sepa import USER_AGENT, conectar, log, resumen  # noqa: E402
from tiendas import UA, ean_valido, imagen_chica  # noqa: E402

LIMITE = int(os.environ.get("LIMITE_IMAGENES", "5000"))  # la corrida corta antes por tiempo
PAUSA = float(os.environ.get("PAUSA_OFF", "0.75"))  # ~80 consultas por minuto (límite de OFF: 100)
PAUSA_TIENDA = float(os.environ.get("PAUSA_TIENDA", "0.25"))  # unas 3 consultas por segundo a cada tienda
TIEMPO_MAX = float(os.environ.get("TIEMPO_MAX_MIN", "22")) * 60  # corta antes del límite del workflow
HILOS = int(os.environ.get("HILOS_FOTOS", "3"))  # productos revisados a la vez


class Ritmo:
    """Separación mínima entre consultas a un mismo sitio, compartida entre hilos."""

    def __init__(self, segundos: float):
        self.segundos, self._lock, self._proxima = segundos, threading.Lock(), 0.0

    def esperar(self) -> None:
        with self._lock:
            ahora = time.monotonic()
            espera = self._proxima - ahora
            self._proxima = max(ahora, self._proxima) + self.segundos
        if espera > 0:
            time.sleep(espera)


RITMO_OFF = Ritmo(PAUSA)
RITMOS_TIENDA: dict[str, Ritmo] = {}


def variantes(ean: str) -> list[str]:
    """El código tal cual y sin ceros de adelante (las tiendas suelen guardar el UPC corto)."""
    sin_ceros = ean.lstrip("0")
    return [v for v in dict.fromkeys([ean, sin_ceros, sin_ceros.rjust(12, "0")]) if 8 <= len(v) <= 14]


def mismo_codigo(a: str | None, b: str | None) -> bool:
    return bool(a and b) and a.lstrip("0") == b.lstrip("0")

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
        RITMO_OFF.esperar()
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
    ritmo = RITMOS_TIENDA.setdefault(dominio, Ritmo(PAUSA_TIENDA))
    for codigo in variantes(ean):
        ritmo.esperar()
        try:
            r = sesion.get(f"https://{dominio}/api/catalog_system/pub/products/search",
                           params={"fq": f"alternateIds_Ean:{codigo}"}, timeout=12)
            if r.status_code not in (200, 206):
                continue
            productos = r.json() or []
        except (requests.RequestException, ValueError):
            continue
        if not isinstance(productos, list):
            continue
        for p in productos:
            for it in (p.get("items") or []) if isinstance(p, dict) else []:
                # Solo si el código coincide: algunas tiendas devuelven parecidos.
                if not mismo_codigo(ean_valido(it.get("ean")), ean):
                    continue
                for img in it.get("images") or []:
                    url = imagen_chica(img.get("imageUrl")) if isinstance(img, dict) else None
                    if url:
                        return url
    return None


def foto_tiendas(sesion: requests.Session, ean: str) -> tuple[str, str] | None:
    """Prueba las tiendas de a una, en orden, y corta en la primera que tenga la foto.

    Carrefour tiene casi todos los productos, así que casi siempre alcanza con una consulta
    (no se carga a las demás tiendas sin necesidad).
    """
    for dominio, nombre in TIENDAS_FOTO:
        url = foto_en_tienda(sesion, dominio, ean)
        if url:
            return url, nombre
    return None


def guardar(con, lote: list[dict]) -> int:
    with con.cursor() as cur:
        cur.execute("select ingesta.guardar_imagenes(%s::jsonb)", (json.dumps(lote),))
        return cur.fetchone()[0]


_local = threading.local()


def _sesiones() -> tuple[requests.Session, requests.Session]:
    if not hasattr(_local, "tiendas"):
        _local.tiendas = requests.Session()
        _local.tiendas.headers.update({"User-Agent": UA, "Accept": "application/json"})
        _local.off = requests.Session()
        _local.off.headers["User-Agent"] = USER_AGENT
    return _local.tiendas, _local.off


def revisar(pid: int, ean: str, limite: float) -> dict | None:
    """Busca la foto de un producto. None si se terminó el tiempo (queda para la próxima corrida)."""
    if time.time() > limite:
        return None
    tiendas, off = _sesiones()
    item: dict = {"producto_id": pid, "imagen_url": None}
    encontrada = foto_tiendas(tiendas, ean)
    if encontrada:
        item["imagen_url"], item["fuente"] = encontrada
    else:
        url = foto(off, ean)
        if url:
            item["imagen_url"], item["fuente"] = url, "Open Food Facts (CC BY-SA)"
    return item


def main() -> int:
    con = conectar()
    con.autocommit = True
    with con.cursor() as cur:
        cur.execute("select producto_id, ean from ingesta.productos_sin_imagen(%s)", (LIMITE,))
        pendientes = cur.fetchall()
    log(f"Productos sin foto a revisar: {len(pendientes)} ({HILOS} a la vez)")

    lote: list[dict] = []
    de_tiendas, de_off, guardadas, revisados = 0, 0, 0, 0
    limite = time.time() + TIEMPO_MAX
    with ThreadPoolExecutor(max_workers=max(1, HILOS)) as ex:
        for item in ex.map(lambda pe: revisar(pe[0], pe[1], limite), pendientes):
            if item is None:
                continue  # sin tiempo: ni se marca como revisado
            if item.get("fuente", "").startswith("Open Food Facts"):
                item.pop("fuente")
                de_off += 1
            elif item["imagen_url"]:
                de_tiendas += 1
            lote.append(item)
            revisados += 1
            if len(lote) >= 50:
                guardadas += guardar(con, lote)
                lote = []
                log(f"  {revisados}/{len(pendientes)} revisados: {de_tiendas} fotos de tiendas, "
                    f"{de_off} de Open Food Facts")
    if revisados < len(pendientes):
        log("Se alcanzó el tiempo máximo: el resto queda para la próxima corrida.")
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
