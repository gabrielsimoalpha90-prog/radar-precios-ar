#!/usr/bin/env python3
"""Lee una vez por día las ofertas que publican las tiendas online y recalcula las gangas.

Solo usa las búsquedas públicas que cada plataforma ofrece a cualquier navegador
(VTEX, Magento GraphQL y Shopify). Las tiendas que rechazan consultas automáticas
no se consultan desde acá. Si una tienda falla, se registra y se sigue con las demás.

Por tienda se guardan: las de mayor descuento, las más vendidas y algunas búsquedas
por rubro (sirven para comparar el mismo producto entre tiendas por código de barras).
"""
from __future__ import annotations

import json
import os
import re
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from urllib.parse import quote

import requests

sys.path.insert(0, os.path.dirname(__file__))
from sepa import conectar, log  # noqa: E402

UA = ("Mozilla/5.0 (Linux; Android 14; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) "
      "Chrome/131.0 Mobile Safari/537.36 RadarDePreciosAR/1.1")
PAUSA = float(os.environ.get("PAUSA_TIENDA", "0.4"))
MAX_POR_TIENDA = int(os.environ.get("MAX_POR_TIENDA", "700"))
TIEMPO_MAX = float(os.environ.get("TIEMPO_MAX_MIN", "9")) * 60

TERMINOS = {
    "supermercado": ["aceite", "yerba", "cafe", "leche", "arroz", "fideos", "detergente", "papel higienico",
                     "gaseosa", "cerveza"],
    "tecnologia": ["smart tv", "celular", "notebook", "auriculares", "parlante"],
    "hogar": ["heladera", "lavarropas", "aire acondicionado", "microondas", "cocina", "ventilador"],
    "ropa": ["zapatillas", "remera", "buzo", "campera"],
    "cosmetica": ["protector solar", "shampoo", "crema facial", "desodorante", "maquillaje"],
    "perfumes": ["perfume", "eau de parfum", "eau de toilette"],
}

# ----------------------------------------------------------------------------- medios de pago
_MEDIOS = [
    (r"mercado ?pago|mercado ?cr[eé]dito", "Mercado Pago"),
    (r"\bmodo\b", "MODO"),
    (r"cuenta ?dni", "Cuenta DNI"),
    (r"transferencia|dep[oó]sito", "Transferencia"),
    (r"efectivo|pago ?f[aá]cil|rapipago|\bcash\b", "Efectivo"),
    (r"maestro|debit|d[eé]bito|electron", "Débito"),
    (r"gocuotas", "GOcuotas"),
    (r"naranja", "Naranja X"),
    (r"american|amex", "American Express"),
    (r"master", "Mastercard"),
    (r"visa", "Visa"),
    (r"cabal", "Cabal"),
    (r"diners", "Diners"),
    (r"cencosud", "Tarjeta Cencosud"),
    (r"carrefour", "Tarjeta Carrefour"),
    (r"argencard", "Argencard"),
    (r"nativa", "Nativa"),
    (r"shopping", "Tarjeta Shopping"),
    (r"ual[aá]", "Ualá"),
]


def medio(nombre: str | None) -> str | None:
    if not nombre:
        return None
    n = nombre.lower()
    for rx, canon in _MEDIOS:
        if re.search(rx, n):
            return canon
    limpio = re.sub(r"\s+", " ", nombre).strip()
    return limpio[:30] if limpio else None


def ean_valido(v) -> str | None:
    v = re.sub(r"\D", "", str(v or ""))
    return v if 8 <= len(v) <= 14 and set(v) != {"0"} else None


def centavos(v) -> int | None:
    try:
        f = float(v)
    except (TypeError, ValueError):
        return None
    return int(round(f * 100)) if f > 0 else None


def imagen_chica(url: str | None) -> str | None:
    if not url or not url.startswith("https://"):
        return None
    return re.sub(r"/arquivos/ids/(\d+)(?:-\d+-\d+)?/", r"/arquivos/ids/\1-500-500/", url)


def teasers(of: dict) -> list[str]:
    nombres = []
    for t in (of.get("Teasers") or []) + (of.get("PromotionTeasers") or []) + (of.get("teasers") or []):
        if isinstance(t, dict):
            n = t.get("Name") or t.get("name") or t.get("<Name>k__BackingField")
            if isinstance(n, str):
                n = re.sub(r"\s+", " ", n).strip()
                n = re.sub(r"^[0-9]{2,}[A-Z]?\s+", "", n)  # códigos internos ("000A Pago con débito")
                if 3 <= len(n) <= 90 and n not in nombres:
                    nombres.append(n)
    return nombres[:4]


# ----------------------------------------------------------------------------- VTEX
def item_vtex(p: dict, dom: str) -> dict | None:
    link = p.get("link") or ""
    if link.startswith("/"):
        link = f"https://{dom}{link}"
    if not link.startswith("https://") and p.get("linkText"):
        link = f"https://{dom}/{p['linkText']}/p"
    for it in (p.get("items") or [])[:3]:
        sellers = it.get("sellers") or []
        sel = next((s for s in sellers if (s.get("commertialOffer") or {}).get("AvailableQuantity", 0) > 0), None)
        if not sel:
            continue
        of = sel.get("commertialOffer") or {}
        precio = centavos(of.get("Price"))
        if not precio or precio >= 2_000_000_000:
            continue
        lista = max(centavos(of.get("ListPrice")) or 0, centavos(of.get("PriceWithoutDiscount")) or 0)
        if lista > precio * 3:  # algunas tiendas cargan un "antes" de relleno: no se usa
            lista = 0
        cuotas = [c for c in (of.get("Installments") or [])
                  if c.get("InterestRate") == 0 and (c.get("NumberOfInstallments") or 1) > 1]
        max_csi = max((c["NumberOfInstallments"] for c in cuotas), default=None)
        tarjetas = sorted({m for c in cuotas if c["NumberOfInstallments"] == max_csi
                           for m in [medio(c.get("PaymentSystemName"))] if m})
        medios = sorted({m for c in (of.get("Installments") or []) for m in [medio(c.get("PaymentSystemName"))] if m})
        imgs = it.get("images") or []
        return {
            "sku": str(it.get("itemId") or p.get("productId")),
            "ean": ean_valido(it.get("ean")),
            "nombre": (p.get("productName") or it.get("nameComplete") or it.get("name") or "").strip(),
            "marca": p.get("brand"),
            "imagen_url": imagen_chica(imgs[0].get("imageUrl")) if imgs else None,
            "url": link,
            "precio": precio,
            "precio_lista": lista if lista > precio else None,
            "cuotas_sin_interes": max_csi,
            "tarjetas_csi": tarjetas or None,
            "medios": medios or None,
            "descuentos": teasers(of) or None,
        }
    return None


def vtex_legacy(s: requests.Session, dom: str, extra: str) -> list[dict]:
    r = s.get(f"https://{dom}/api/catalog_system/pub/products/search?{extra}", timeout=20)
    if r.status_code not in (200, 206):
        raise RuntimeError(f"HTTP {r.status_code}")
    return [x for x in (item_vtex(p, dom) for p in r.json()) if x]


def vtex_is(s: requests.Session, dom: str, query: str, sort: str = "", count: int = 50) -> list[dict]:
    url = (f"https://{dom}/api/io/_v/api/intelligent-search/product_search/trade-policy/1"
           f"?query={quote(query)}&count={count}&page=1&locale=es-AR" + (f"&sort={sort}" if sort else ""))
    r = s.get(url, timeout=20)
    if r.status_code != 200:
        raise RuntimeError(f"HTTP {r.status_code}")
    return [x for x in (item_vtex(p, dom) for p in (r.json() or {}).get("products") or []) if x]


# ----------------------------------------------------------------------------- Magento / Shopify
_GQL = ('query($q:String!){products(search:$q,pageSize:20){items{name sku url_key url_suffix '
        'small_image{url} price_range{minimum_price{regular_price{value} final_price{value}}}}}}')


def magento(s: requests.Session, dom: str, q: str) -> list[dict]:
    r = s.post(f"https://{dom}/graphql", json={"query": _GQL, "variables": {"q": q}},
               headers={"Content-Type": "application/json"}, timeout=25)
    if r.status_code != 200:
        raise RuntimeError(f"HTTP {r.status_code}")
    out = []
    for it in ((((r.json() or {}).get("data") or {}).get("products") or {}).get("items") or []):
        pr = ((it.get("price_range") or {}).get("minimum_price") or {})
        precio = centavos((pr.get("final_price") or {}).get("value"))
        lista = centavos((pr.get("regular_price") or {}).get("value"))
        if not precio or precio >= 2_000_000_000 or not it.get("url_key"):
            continue
        if lista and lista > precio * 3:
            lista = None
        img = (it.get("small_image") or {}).get("url")
        out.append({"sku": str(it.get("sku")), "ean": None, "nombre": (it.get("name") or "").replace("&quot;", '"'),
                    "marca": None, "imagen_url": img if img and img.startswith("https://") else None,
                    "url": f"https://{dom}/{it['url_key']}{it.get('url_suffix') or '.html'}",
                    "precio": precio, "precio_lista": lista if lista and lista > precio else None,
                    "cuotas_sin_interes": None, "tarjetas_csi": None, "medios": None, "descuentos": None})
    return out


def shopify(s: requests.Session, dom: str, q: str) -> list[dict]:
    r = s.get(f"https://{dom}/search/suggest.json?q={quote(q)}&resources[type]=product&resources[limit]=10", timeout=20)
    if r.status_code != 200:
        raise RuntimeError(f"HTTP {r.status_code}")
    out = []
    for p in (((r.json() or {}).get("resources") or {}).get("results") or {}).get("products") or []:
        precio, lista = centavos(p.get("price")), centavos(p.get("compare_at_price_max"))
        if not precio or precio >= 2_000_000_000 or not p.get("available", True):
            continue
        if lista and lista > precio * 3:
            lista = None
        url = p.get("url") or ""
        out.append({"sku": str(p.get("id")), "ean": None, "nombre": p.get("title") or "", "marca": p.get("vendor"),
                    "imagen_url": p.get("image") if str(p.get("image") or "").startswith("https://") else None,
                    "url": f"https://{dom}{url.split('?')[0]}" if url.startswith("/") else url,
                    "precio": precio, "precio_lista": lista if lista and lista > precio else None,
                    "cuotas_sin_interes": None, "tarjetas_csi": None, "medios": None, "descuentos": None})
    return out


# ----------------------------------------------------------------------------- por tienda
def leer_tienda(t: dict, limite_tiempo: float) -> tuple[dict, list[dict], list[str]]:
    s = requests.Session()
    s.headers.update({"User-Agent": UA, "Accept": "application/json", "Accept-Language": "es-AR,es;q=0.9"})
    dom, plat = t["dominio"], t["plataforma"]
    terminos = [q for r in t["rubros"] for q in TERMINOS.get(r, [])]
    pedidos: list[tuple[str, callable]] = []
    if plat == "vtex":
        pedidos += [("descuento 1", lambda: vtex_legacy(s, dom, "O=OrderByBestDiscountDESC&_from=0&_to=49")),
                    ("descuento 2", lambda: vtex_legacy(s, dom, "O=OrderByBestDiscountDESC&_from=50&_to=99")),
                    ("más vendidos", lambda: vtex_legacy(s, dom, "O=OrderByTopSaleDESC&_from=0&_to=49"))]
        pedidos += [(q, lambda q=q: vtex_legacy(s, dom, f"ft={quote(q)}&_from=0&_to=19")) for q in terminos]
    elif plat == "vtex_is":
        pedidos += [("descuento", lambda: vtex_is(s, dom, "", "discount:desc")),
                    ("más vendidos", lambda: vtex_is(s, dom, "", "orders:desc"))]
        pedidos += [(q, lambda q=q: vtex_is(s, dom, q, "", 20)) for q in terminos]
    elif plat == "magento":
        pedidos += [(q, lambda q=q: magento(s, dom, q)) for q in terminos]
    elif plat == "shopify":
        pedidos += [(q, lambda q=q: shopify(s, dom, q)) for q in terminos]

    items: dict[str, dict] = {}
    errores: list[str] = []
    for nombre, fn in pedidos:
        if time.time() > limite_tiempo or len(items) >= MAX_POR_TIENDA:
            break
        try:
            for x in fn():
                if x["nombre"] and x["url"].startswith("https://"):
                    items.setdefault(x["sku"], x)
        except Exception as e:  # noqa: BLE001 — una búsqueda que falla no frena a las demás
            errores.append(f"{nombre}: {type(e).__name__} {str(e)[:80]}")
            if len(errores) >= 4 and not items:
                break
        time.sleep(PAUSA)
    return t, list(items.values())[:MAX_POR_TIENDA], errores


def main() -> int:
    inicio = time.time()
    limite = inicio + TIEMPO_MAX
    con = conectar()
    with con.cursor() as cur:
        cur.execute("select id, nombre, plataforma, dominio, rubros from ingesta.tiendas_para_ingesta()")
        tiendas = [dict(zip(("id", "nombre", "plataforma", "dominio", "rubros"), r)) for r in cur.fetchall()]
    con.commit()
    log(f"{len(tiendas)} tiendas para leer")

    total, fallidas = 0, []
    with ThreadPoolExecutor(max_workers=int(os.environ.get("TIENDAS_EN_PARALELO", "6"))) as ex:
        for t, items, errores in ex.map(lambda t: leer_tienda(t, limite), tiendas):
            if errores:
                log(f"  {t['nombre']}: {len(errores)} búsquedas con error ({'; '.join(errores[:2])})")
            if not items:
                fallidas.append(t["nombre"])
                continue
            try:
                with con.cursor() as cur:
                    cur.execute("select ingesta.guardar_ofertas_online(%s, %s::jsonb)", (t["id"], json.dumps(items)))
                    n = cur.fetchone()[0]
                con.commit()
                total += n
                log(f"  {t['nombre']}: {n} ofertas guardadas")
            except Exception as e:  # noqa: BLE001
                con.rollback()
                fallidas.append(t["nombre"])
                log(f"  {t['nombre']}: no se pudo guardar ({str(e).splitlines()[0][:160]})")

    with con.cursor() as cur:
        cur.execute("select ingesta.calcular_gangas(current_date)")
        n_gangas = cur.fetchone()[0]
    con.commit()
    con.close()
    log(f"Listo: {total} ofertas de {len(tiendas) - len(fallidas)} tiendas, {n_gangas} gangas "
        f"en {int(time.time() - inicio)} s." + (f" Sin datos: {', '.join(fallidas)}." if fallidas else ""))
    resumen = os.environ.get("GITHUB_STEP_SUMMARY")
    if resumen:
        with open(resumen, "a", encoding="utf-8") as f:
            f.write(f"### Tiendas online\n\n{total} ofertas, {n_gangas} gangas."
                    + (f"\n\nSin datos: {', '.join(fallidas)}" if fallidas else "") + "\n")
    return 0 if total else 1


if __name__ == "__main__":
    raise SystemExit(main())
