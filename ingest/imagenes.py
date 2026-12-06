#!/usr/bin/env python3
"""Completa fotos de productos desde Open Food Facts (contenido abierto, CC BY-SA).

Toma los productos con precio y sin foto (los más vendidos primero), consulta Open Food Facts
por código EAN respetando su límite de uso, y guarda la URL de la foto. Los que no tienen foto
quedan marcados como revisados y se vuelven a consultar a los 30 días.
"""
from __future__ import annotations

import json
import os
import sys
import time

import requests

sys.path.insert(0, os.path.dirname(__file__))
from sepa import USER_AGENT, conectar, log, resumen  # noqa: E402

LIMITE = int(os.environ.get("LIMITE_IMAGENES", "800"))
PAUSA = float(os.environ.get("PAUSA_OFF", "0.75"))  # ~80 consultas por minuto (límite de OFF: 100)
TIEMPO_MAX = float(os.environ.get("TIEMPO_MAX_MIN", "22")) * 60  # corta antes del límite del workflow


def foto(sesion: requests.Session, ean: str) -> str | None:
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


def main() -> int:
    con = conectar()
    con.autocommit = True
    with con.cursor() as cur:
        cur.execute("select producto_id, ean from ingesta.productos_sin_imagen(%s)", (LIMITE,))
        pendientes = cur.fetchall()
    log(f"Productos sin foto a revisar: {len(pendientes)}")
    sesion = requests.Session()
    sesion.headers["User-Agent"] = USER_AGENT
    lote, encontradas, guardadas = [], 0, 0
    inicio = time.time()
    for i, (pid, ean) in enumerate(pendientes, 1):
        if time.time() - inicio > TIEMPO_MAX:
            log("Se alcanzó el tiempo máximo: el resto queda para la próxima corrida.")
            break
        url = foto(sesion, ean)
        encontradas += 1 if url else 0
        lote.append({"producto_id": pid, "imagen_url": url})
        if len(lote) >= 50 or i == len(pendientes):
            with con.cursor() as cur:
                cur.execute("select ingesta.guardar_imagenes(%s::jsonb)", (json.dumps(lote),))
                guardadas += cur.fetchone()[0]
            log(f"  {i}/{len(pendientes)} revisados, {encontradas} con foto")
            lote = []
        time.sleep(PAUSA)
    if lote:
        with con.cursor() as cur:
            cur.execute("select ingesta.guardar_imagenes(%s::jsonb)", (json.dumps(lote),))
            guardadas += cur.fetchone()[0]
    con.close()
    resumen(f"## Fotos de productos\n\nCon foto nueva: {encontradas}")
    log(f"Listo: {encontradas} fotos nuevas ({guardadas} productos revisados).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
