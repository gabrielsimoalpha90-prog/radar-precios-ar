#!/usr/bin/env python3
"""Prueba qué tiendas se pueden consultar de forma estable y resume lo que traen.

Para cada dominio:
  1. Abre la portada y detecta la plataforma (VTEX, Magento, Shopify, WooCommerce, Tiendanube...).
  2. Prueba las búsquedas públicas que esa plataforma ofrece a cualquier navegador:
     VTEX (catálogo e Intelligent Search, también por el host *.vtexcommercestable.com.br),
     Magento 2 (GraphQL), Shopify (search/suggest.json) y WooCommerce (Store API).
No se salta ningún bloqueo: si una tienda responde 403/429 o pide verificación, queda como "bloquea".
Uso: TIENDAS="dominio1,dominio2" python tools/probar_tiendas.py "texto a buscar"
"""
import json, os, re, sys, time
from concurrent.futures import ThreadPoolExecutor
from urllib.parse import quote
import requests

UA = {"User-Agent": "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131 Mobile Safari/537.36",
      "Accept": "application/json, text/html;q=0.9, */*;q=0.8", "Accept-Language": "es-AR,es;q=0.9"}
TIEMPO = 10
Q = sys.argv[1] if len(sys.argv) > 1 else "perfume"
DOMINIOS = [d.strip() for d in os.environ.get("TIENDAS", "").split(",") if d.strip()]

HUELLAS = [
    ("vtex", r"vteximg\.com\.br|vtexassets\.com|vtex\.render|vtex-"),
    ("magento", r"Magento_|/static/version\d+/frontend/|mage/cookies"),
    ("shopify", r"cdn\.shopify\.com|Shopify\.theme"),
    ("woocommerce", r"woocommerce|wp-content/plugins/woo"),
    ("tiendanube", r"tiendanube|nuvemshop|d26lpennugtm8s\.cloudfront\.net|mitiendanube"),
    ("prestashop", r"prestashop"),
    ("salesforce", r"demandware|/on/demandware\.store/"),
    ("next", r"__NEXT_DATA__|/_next/static/"),
    ("oracle", r"/atg/|cotodigital|occ-"),
]


def pedir(url, **kw):
    t0 = time.time()
    try:
        r = requests.request(kw.pop("metodo", "GET"), url, headers={**UA, **kw.pop("headers", {})},
                             timeout=TIEMPO, allow_redirects=True, **kw)
        return r, int((time.time() - t0) * 1000), None
    except Exception as e:
        return None, int((time.time() - t0) * 1000), f"{type(e).__name__}: {str(e)[:90]}"


def es_json(r):
    return r is not None and r.status_code in (200, 206) and "json" in r.headers.get("content-type", "")


def resumen_vtex(p):
    it = (p.get("items") or [{}])[0]
    sel = (it.get("sellers") or [{}])[0]
    of = sel.get("commertialOffer") or {}
    cuotas = [c for c in (of.get("Installments") or []) if c.get("InterestRate") == 0 and c.get("NumberOfInstallments", 1) > 1]
    mx = max(cuotas, key=lambda c: c["NumberOfInstallments"]) if cuotas else None
    return {"nombre": (p.get("productName") or "")[:45], "ean": it.get("ean"), "img": bool(it.get("images")),
            "precio": of.get("Price"), "lista": of.get("ListPrice"),
            "csi": f'{mx["NumberOfInstallments"]}x {mx.get("PaymentSystemName")}' if mx else None,
            "medios": sorted({c.get("PaymentSystemName") for c in (of.get("Installments") or [])})[:6]}


def probar_vtex(host):
    for tipo, url in [("vtex", f"https://{host}/api/catalog_system/pub/products/search?ft={quote(Q)}&_from=0&_to=2"),
                      ("vtex_is", f"https://{host}/api/io/_v/api/intelligent-search/product_search/trade-policy/1?query={quote(Q)}&count=2")]:
        r, ms, err = pedir(url)
        if es_json(r):
            j = r.json()
            prods = j if isinstance(j, list) else (j.get("products") or [])
            if prods:
                return {"api": tipo, "host": host, "ms": ms, "n": len(prods), "ejemplo": resumen_vtex(prods[0])}
            return {"api": tipo, "host": host, "ms": ms, "n": 0}
        yield_estado = err or (r.status_code if r is not None else None)
        probar_vtex.ultimo = f"{tipo}:{yield_estado}"
    return None


def probar_magento(dom):
    gql = ('{products(search:"%s",pageSize:2){total_count items{name sku url_key small_image{url} '
           'price_range{minimum_price{regular_price{value} final_price{value}}}}}}') % Q.replace('"', "")
    r, ms, err = pedir(f"https://{dom}/graphql", metodo="POST", json={"query": gql},
                       headers={"Content-Type": "application/json", "Store": "default"})
    if es_json(r) and isinstance(r.json().get("data"), dict) and r.json()["data"].get("products"):
        p = r.json()["data"]["products"]
        it = (p.get("items") or [{}])[0] if p.get("items") else {}
        pr = ((it.get("price_range") or {}).get("minimum_price") or {})
        return {"api": "magento_graphql", "ms": ms, "n": p.get("total_count"),
                "ejemplo": {"nombre": (it.get("name") or "")[:45], "precio": (pr.get("final_price") or {}).get("value"),
                            "lista": (pr.get("regular_price") or {}).get("value"), "img": bool(it.get("small_image"))}}
    return {"api": "magento_graphql", "estado": err or (r.status_code if r is not None else None)}


def probar_shopify(dom):
    r, ms, err = pedir(f"https://{dom}/search/suggest.json?q={quote(Q)}&resources[type]=product&resources[limit]=2")
    if es_json(r):
        prods = (((r.json().get("resources") or {}).get("results") or {}).get("products") or [])
        if prods:
            p = prods[0]
            return {"api": "shopify_suggest", "ms": ms, "n": len(prods),
                    "ejemplo": {"nombre": (p.get("title") or "")[:45], "precio": p.get("price"),
                                "lista": p.get("compare_at_price_max"), "img": bool(p.get("image"))}}
    return {"api": "shopify_suggest", "estado": err or (r.status_code if r is not None else None)}


def probar_woo(dom):
    r, ms, err = pedir(f"https://{dom}/wp-json/wc/store/v1/products?search={quote(Q)}&per_page=2")
    if es_json(r) and isinstance(r.json(), list):
        prods = r.json()
        if prods:
            p = prods[0]
            pr = p.get("prices") or {}
            return {"api": "woo_store", "ms": ms, "n": len(prods),
                    "ejemplo": {"nombre": (p.get("name") or "")[:45], "precio": pr.get("price"),
                                "lista": pr.get("regular_price"), "img": bool(p.get("images"))}}
        return {"api": "woo_store", "ms": ms, "n": 0}
    return {"api": "woo_store", "estado": err or (r.status_code if r is not None else None)}


def probar_doofinder(html):
    """Buscador Doofinder que la propia web usa desde el navegador (clave pública = hashid).
    Se prueba sin Origin/Referer: si el buscador exige el dominio de la tienda, no sirve."""
    m = re.search(r"//([a-z0-9]+)-config\.doofinder\.com/2\.x/([0-9a-f-]{36})\.js", html)
    if not m:
        return None
    zona, hashid = m.groups()
    for url in (f"https://{zona}-search.doofinder.com/6/{hashid}/_search?query={quote(Q)}&rpp=2",
                f"https://{zona}-search.doofinder.com/5/search?hashid={hashid}&query={quote(Q)}&rpp=2"):
        r, ms, err = pedir(url)
        if es_json(r) and r.json().get("results"):
            x = r.json()["results"][0]
            return {"api": "doofinder", "host": url.split("?")[0], "ms": ms, "n": r.json().get("total"),
                    "ejemplo": {k: (str(v)[:60] if isinstance(v, str) else v) for k, v in x.items()
                                if k in ("title", "price", "sale_price", "link", "image_link", "brand", "id", "gtin",
                                         "ean", "best_price", "cuotas", "installments")}}
        probar_doofinder.ultimo = f"doofinder:{err or (r.status_code if r is not None else None)} {(r.text[:80] if r is not None else '')}"
    return None


def probar(dom):
    out = {"dominio": dom}
    r, ms, err = pedir(f"https://{dom}/")
    if r is None:
        out["portada"] = err
        return out
    html = r.text[:400000] if "html" in r.headers.get("content-type", "") else ""
    final = re.sub(r"^https?://", "", r.url).split("/")[0]
    out["portada"] = f"{r.status_code} {ms}ms" + (f" -> {final}" if final != dom else "")
    plataformas = [n for n, rx in HUELLAS if re.search(rx, html, re.I)]
    out["plataforma"] = ",".join(plataformas) or ("bloqueo/verificación" if r.status_code in (403, 429, 503) else "?")
    host = final or dom
    intentos = []
    if "vtex" in plataformas or not plataformas:
        res = probar_vtex(host)
        if not res:
            cuentas = sorted(set(re.findall(r"//([a-z0-9]+)\.(?:vteximg\.com\.br|vtexassets\.com)", html)))
            for c in cuentas[:2]:
                res = probar_vtex(f"{c}.vtexcommercestable.com.br")
                if res:
                    break
        if res:
            out["resultado"] = res
            return out
        intentos.append(getattr(probar_vtex, "ultimo", "vtex:?"))
    res = probar_doofinder(html)
    if res:
        out["resultado"] = res
        return out
    if "doofinder" in html:
        intentos.append(getattr(probar_doofinder, "ultimo", "doofinder:?"))
    for nombre, fn in [("magento", probar_magento), ("shopify", probar_shopify), ("woocommerce", probar_woo)]:
        if nombre in plataformas or not plataformas:
            res = fn(host)
            if res.get("n"):
                out["resultado"] = res
                return out
            intentos.append(f'{res["api"]}:{res.get("estado", res.get("n"))}')
    out["sin_api"] = intentos
    if os.environ.get("PISTAS"):
        # Buscadores externos que la web usa desde el navegador (Algolia, Doofinder, etc.) y rutas de API.
        rx = r"https?://[^\"'\s<>]*(?:api|search|algolia|doofinder|searchanise|klevu|empathy|bloomreach|constructor|graphql)[^\"'\s<>]{0,80}"
        out["pistas"] = sorted(set(re.findall(rx, html, re.I)))[:15]
        out["scripts"] = sorted(set(re.findall(r"<script[^>]+src=\"([^\"]+)\"", html)))[:12]
    return out


with ThreadPoolExecutor(max_workers=8) as ex:
    res = list(ex.map(probar, DOMINIOS))

lineas = []
for x in res:
    if "resultado" in x:
        y = x["resultado"]
        lineas.append(f'OK    {x["dominio"]:38} {x.get("plataforma",""):12} {y["api"]}@{y.get("host", x["dominio"])} n={y.get("n")} '
                      f'{y.get("ms")}ms {json.dumps(y.get("ejemplo"), ensure_ascii=False)}')
    else:
        lineas.append(f'NO    {x["dominio"]:38} {x.get("plataforma","")} portada={x.get("portada")} {x.get("sin_api", "")}')
        for k in ("pistas", "scripts"):
            for u in x.get(k) or []:
                lineas.append(f'      {k}: {u}')
texto = "\n".join(lineas)
print(texto)
with open(os.environ.get("GITHUB_STEP_SUMMARY", "/dev/null"), "a") as f:
    f.write("```\n" + texto + "\n```\n")
