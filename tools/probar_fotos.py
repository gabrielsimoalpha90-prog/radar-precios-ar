#!/usr/bin/env python3
"""Diagnóstico de la búsqueda de fotos por código de barras (sin tocar la base).

Uso: python tools/probar_fotos.py EAN1,EAN2,...
Muestra, por tienda y por Open Food Facts, qué responde cada consulta.
"""
from __future__ import annotations

import os
import sys
import time

import requests

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "ingest"))
from imagenes import TIENDAS_FOTO  # noqa: E402
from sepa import USER_AGENT  # noqa: E402
from tiendas import UA  # noqa: E402


def main() -> int:
    eans = [e for e in (sys.argv[1] if len(sys.argv) > 1 else "").split(",") if e]
    s = requests.Session()
    s.headers.update({"User-Agent": UA, "Accept": "application/json"})
    off = requests.Session()
    off.headers["User-Agent"] = USER_AGENT
    for ean in eans:
        for variante in dict.fromkeys([ean, ean.lstrip("0").rjust(13, "0"), ean.lstrip("0")]):
            for dom, nombre in TIENDAS_FOTO:
                for campo in ("alternateIds_Ean", "ean"):
                    t = time.time()
                    try:
                        r = s.get(f"https://{dom}/api/catalog_system/pub/products/search",
                                  params={"fq": f"{campo}:{variante}"}, timeout=12)
                        n = len(r.json()) if r.status_code in (200, 206) else "-"
                        print(f"{ean} {variante} {nombre:10} {campo:16} HTTP {r.status_code} productos={n} "
                              f"{time.time() - t:.1f}s")
                    except Exception as e:  # noqa: BLE001
                        print(f"{ean} {variante} {nombre:10} {campo:16} {type(e).__name__} {time.time() - t:.1f}s")
                    time.sleep(0.3)
        t = time.time()
        try:
            r = off.get(f"https://world.openfoodfacts.org/api/v2/product/{ean}.json",
                        params={"fields": "image_front_url"}, timeout=20)
            print(f"{ean} OFF HTTP {r.status_code} {time.time() - t:.1f}s {r.text[:120]!r}")
        except Exception as e:  # noqa: BLE001
            print(f"{ean} OFF {type(e).__name__} {time.time() - t:.1f}s")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
