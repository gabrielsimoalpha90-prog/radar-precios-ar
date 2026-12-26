#!/usr/bin/env python3
"""Lee varias veces por día los precios que publican las tiendas online y recalcula las gangas.

Solo usa las búsquedas públicas que cada plataforma ofrece a cualquier navegador
(VTEX, Magento GraphQL y Shopify). Las tiendas que rechazan consultas automáticas
no se consultan desde acá. Si una tienda falla, se registra y se sigue con las demás.

Por tienda se guardan: las de mayor descuento, las más vendidas y algunas búsquedas
por rubro (sirven para comparar el mismo producto entre tiendas por código de barras).

Seguimiento: además, cada producto que ya estaba guardado se vuelve a leer de la página de
la tienda por su código (SKU), en tandas. Así, si la tienda cambia el precio, la app lo
muestra en la lectura siguiente aunque el producto ya no salga en la muestra del día; si la
tienda deja de venderlo, se saca.

Prueba sin tocar la base: `python ingest/tiendas.py --prueba carrefour.com.ar[,otra.com.ar]`.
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
MAX_POR_TIENDA = int(os.environ.get("MAX_POR_TIENDA", "1000"))
MAX_SEGUIMIENTO = int(os.environ.get("MAX_SEGUIMIENTO", "600"))  # productos ya vistos a releer por tienda
TANDA_VTEX = 40          # SKUs por consulta (la API devuelve hasta 50 productos)
TANDA_MAGENTO = 40
MAX_SHOPIFY = 60         # Shopify se relee de a un producto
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
def item_vtex(p: dict, dom: str, skus: set[str] | None = None) -> dict | None:
    """Primer SKU con stock del producto. Con `skus`, solo esos SKUs (al releer uno guardado)."""
    link = p.get("link") or ""
    if link.startswith("/"):
        link = f"https://{dom}{link}"
    if not link.startswith("https://") and p.get("linkText"):
        link = f"https://{dom}/{p['linkText']}/p"
    items = p.get("items") or []
    items = [it for it in items if str(it.get("itemId")) in skus] if skus is not None else items[:3]
    for it in items:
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


def _items_magento(j: dict, dom: str) -> list[dict]:
    out = []
    for it in ((((j or {}).get("data") or {}).get("products") or {}).get("items") or []):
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


def magento(s: requests.Session, dom: str, q: str) -> list[dict]:
    r = s.post(f"https://{dom}/graphql", json={"query": _GQL, "variables": {"q": q}},
               headers={"Content-Type": "application/json"}, timeout=25)
    if r.status_code != 200:
        raise RuntimeError(f"HTTP {r.status_code}")
    return _items_magento(r.json(), dom)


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


# ----------------------------------------------------------------------------- seguimiento
def _tandas(lista: list, n: int):
    for i in range(0, len(lista), n):
        yield lista[i:i + n]


def releer_vtex(s: requests.Session, dom: str, skus: list[str]) -> list[dict]:
    """Precio actual de SKUs ya conocidos (catálogo público de VTEX, varias `fq=skuId` en una consulta).

    Sirve también para las tiendas VTEX con Intelligent Search: el catálogo es el mismo."""
    pedidos = set(skus)
    fq = "&".join(f"fq=skuId:{quote(k)}" for k in skus)
    r = s.get(f"https://{dom}/api/catalog_system/pub/products/search?{fq}&_from=0&_to=49", timeout=20)
    if r.status_code not in (200, 206):
        raise RuntimeError(f"HTTP {r.status_code}")
    out = []
    for p in r.json() or []:
        for it in p.get("items") or []:
            k = str(it.get("itemId"))
            if k in pedidos:
                x = item_vtex(p, dom, {k})
                if x:
                    out.append(x)
    return out


_GQL_SKU = ('query($s:[String]){products(filter:{sku:{in:$s}},pageSize:50){items{name sku url_key url_suffix '
            'small_image{url} price_range{minimum_price{regular_price{value} final_price{value}}}}}}')


def releer_magento(s: requests.Session, dom: str, skus: list[str]) -> list[dict]:
    r = s.post(f"https://{dom}/graphql", json={"query": _GQL_SKU, "variables": {"s": skus}},
               headers={"Content-Type": "application/json"}, timeout=25)
    if r.status_code != 200:
        raise RuntimeError(f"HTTP {r.status_code}")
    return [x for x in _items_magento(r.json(), dom) if x["sku"] in set(skus)]


def releer_shopify(s: requests.Session, dom: str, sku: str, url: str) -> dict | None:
    """Página del producto en formato JSON (`/products/<handle>.js`). Precios en centavos."""
    m = re.search(r"/products/([^/?#]+)", url or "")
    if not m:
        return None
    r = s.get(f"https://{dom}/products/{m.group(1)}.js", timeout=20)
    if r.status_code == 404:
        return None  # la tienda lo sacó
    if r.status_code != 200:
        raise RuntimeError(f"HTTP {r.status_code}")
    p = r.json() or {}
    if str(p.get("id")) != str(sku) or not p.get("available", True):
        return None
    precio = p.get("price") if isinstance(p.get("price"), int) else None
    lista = p.get("compare_at_price") if isinstance(p.get("compare_at_price"), int) else None
    if not precio or precio <= 0 or precio >= 2_000_000_000:
        return None
    if lista and lista > precio * 3:
        lista = None
    img = p.get("featured_image") or ""
    if img.startswith("//"):
        img = "https:" + img
    return {"sku": str(p["id"]), "ean": None, "nombre": p.get("title") or "", "marca": p.get("vendor"),
            "imagen_url": img if img.startswith("https://") else None,
            "url": f"https://{dom}/products/{m.group(1)}",
            "precio": precio, "precio_lista": lista if lista and lista > precio else None,
            "cuotas_sin_interes": None, "tarjetas_csi": None, "medios": None, "descuentos": None}


def pedidos_seguimiento(s: requests.Session, t: dict, conocidos: list[tuple[str, str]]) -> list[tuple[str, callable]]:
    """Consultas para releer los productos ya guardados de la tienda (SKU y link)."""
    dom, plat = t["dominio"], t["plataforma"]
    skus = [k for k, _ in conocidos]
    if plat in ("vtex", "vtex_is"):
        return [(f"seguimiento {i + 1}", lambda b=b: releer_vtex(s, dom, b))
                for i, b in enumerate(_tandas(skus, TANDA_VTEX))]
    if plat == "magento":
        return [(f"seguimiento {i + 1}", lambda b=b: releer_magento(s, dom, b))
                for i, b in enumerate(_tandas(skus, TANDA_MAGENTO))]
    if plat == "shopify":
        return [(f"seguimiento {k}", lambda k=k, u=u: [x for x in [releer_shopify(s, dom, k, u)] if x])
                for k, u in conocidos[:MAX_SHOPIFY]]
    return []


# ----------------------------------------------------------------------------- por tienda
def leer_tienda(t: dict, limite_tiempo: float, conocidos: list[tuple[str, str]] | None = None
                ) -> tuple[dict, list[dict], list[str], int]:
    """Muestra del día + relectura de los productos ya conocidos. Devuelve también cuántos se releyeron."""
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

    def correr(lista: list[tuple[str, callable]], tope: int) -> None:
        for nombre, fn in lista:
            if time.time() > limite_tiempo or len(items) >= tope:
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

    # 1) Muestra del día, dejando lugar para el seguimiento.
    correr(pedidos, MAX_POR_TIENDA - min(len(conocidos or []), MAX_SEGUIMIENTO) // 2)
    # 2) Productos ya guardados que no salieron en la muestra: se releen por SKU.
    faltan = [(k, u) for k, u in (conocidos or []) if k not in items][:MAX_SEGUIMIENTO]
    antes = len(items)
    if faltan and not (len(errores) >= 4 and antes == 0):
        correr(pedidos_seguimiento(s, t, faltan), MAX_POR_TIENDA)
    return t, list(items.values())[:MAX_POR_TIENDA], errores, len(items) - antes


def main() -> int:
    inicio = time.time()
    limite = inicio + TIEMPO_MAX
    con = conectar()
    with con.cursor() as cur:
        cur.execute("select id, nombre, plataforma, dominio, rubros from ingesta.tiendas_para_ingesta()")
        tiendas = [dict(zip(("id", "nombre", "plataforma", "dominio", "rubros"), r)) for r in cur.fetchall()]
    con.commit()
    conocidos: dict[str, list[tuple[str, str]]] = {}
    try:
        with con.cursor() as cur:
            cur.execute("select tienda_id, sku, url from ingesta.skus_a_seguir(%s)", (MAX_SEGUIMIENTO,))
            for tid, sku, url in cur.fetchall():
                conocidos.setdefault(tid, []).append((sku, url))
        con.commit()
    except Exception as e:  # noqa: BLE001 — sin la migración 20261226000100 se lee solo la muestra
        con.rollback()
        log(f"Sin seguimiento por SKU ({str(e).splitlines()[0][:120]})")
    log(f"{len(tiendas)} tiendas para leer, {sum(map(len, conocidos.values()))} productos para seguir")

    total, fallidas = 0, []
    with ThreadPoolExecutor(max_workers=int(os.environ.get("TIENDAS_EN_PARALELO", "6"))) as ex:
        for t, items, errores, releidos in ex.map(lambda t: leer_tienda(t, limite, conocidos.get(t["id"])), tiendas):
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
                seguidos = len(conocidos.get(t["id"]) or [])
                log(f"  {t['nombre']}: {n} precios guardados"
                    + (f" ({releidos} releídos de {seguidos} que se seguían)" if seguidos else ""))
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


def prueba(dominios: list[str]) -> int:
    """Sin base: lee la muestra de cada tienda y vuelve a pedir esos mismos productos por SKU.

    Muestra cuántos se pudieron releer y si algún precio cambió entre una lectura y otra."""
    tiendas = [t for t in _tiendas_iniciales() if not dominios or any(d in t["dominio"] for d in dominios)]
    pudo = 0
    for t in tiendas:
        _, muestra, errores, _ = leer_tienda({**t, "rubros": t["rubros"][:1]}, time.time() + 60)
        conocidos = [(x["sku"], x["url"]) for x in muestra[:80]]
        s = requests.Session()
        s.headers.update({"User-Agent": UA, "Accept": "application/json", "Accept-Language": "es-AR,es;q=0.9"})
        releidos: dict[str, dict] = {}
        fallas = []
        for nombre, fn in pedidos_seguimiento(s, t, conocidos):
            try:
                for x in fn():
                    releidos.setdefault(x["sku"], x)
            except Exception as e:  # noqa: BLE001
                fallas.append(f"{nombre}: {e}")
            time.sleep(PAUSA)
        antes = {x["sku"]: x["precio"] for x in muestra}
        cambios = [k for k, x in releidos.items() if k in antes and antes[k] != x["precio"]]
        log(f"{t['dominio']} ({t['plataforma']}): muestra {len(muestra)}, releídos {len(releidos)} de "
            f"{len(conocidos)}, precios distintos {len(cambios)}"
            + (f" — errores: {'; '.join((errores + fallas)[:2])}" if errores or fallas else ""))
        pudo += bool(releidos)
    log(f"Relectura por SKU funcionó en {pudo} de {len(tiendas)} tiendas.")
    return 0 if pudo else 1


def _tiendas_iniciales() -> list[dict]:
    """Tiendas de las semillas de la base (para probar sin conectarse)."""
    carpeta = os.path.join(os.path.dirname(__file__), "..", "supabase", "migrations")
    out: dict[str, dict] = {}
    for archivo in sorted(os.listdir(carpeta)):
        sql = open(os.path.join(carpeta, archivo), encoding="utf-8").read()
        for m in re.finditer(r"\('([a-z0-9_]+)',\s*'([^']+)',\s*'\{([a-z,]*)\}',\s*'(vtex|vtex_is|magento|shopify)',"
                             r"\s*'([^']+)'", sql):
            out[m.group(1)] = {"id": m.group(1), "nombre": m.group(2), "rubros": m.group(3).split(",") or ["otros"],
                               "plataforma": m.group(4), "dominio": m.group(5)}
    return list(out.values())


if __name__ == "__main__":
    if len(sys.argv) > 1 and sys.argv[1] == "--prueba":
        raise SystemExit(prueba([d for d in (sys.argv[2] if len(sys.argv) > 2 else "").split(",") if d]))
    raise SystemExit(main())
