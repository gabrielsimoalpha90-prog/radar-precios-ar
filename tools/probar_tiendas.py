#!/usr/bin/env python3
"""Prueba qué tiendas responden a una búsqueda pública (VTEX, Mercado Libre, otras) y resume lo que traen."""
import json, os, sys, time
import requests

UA = {"User-Agent": "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131 Mobile Safari/537.36",
      "Accept": "application/json, text/plain, */*", "Accept-Language": "es-AR,es;q=0.9"}
TIENDAS = [
    ("Carrefour", "www.carrefour.com.ar"), ("Disco", "www.disco.com.ar"), ("Jumbo", "www.jumbo.com.ar"),
    ("Vea", "www.vea.com.ar"), ("Día", "diaonline.supermercadosdia.com.ar"), ("ChangoMás", "www.masonline.com.ar"),
    ("Coto", "www.cotodigital.com.ar"), ("La Anónima", "supermercado.laanonimaonline.com"), ("Cordiez", "www.cordiez.com.ar"),
    ("Frávega", "www.fravega.com"), ("Musimundo", "www.musimundo.com"), ("Megatone", "www.megatone.net"), ("On City", "www.oncity.com"),
    ("Dafiti", "www.dafiti.com.ar"), ("Falabella", "www.falabella.com.ar"), ("Netshoes", "www.netshoes.com.ar"),
    ("Grimoldi", "www.grimoldi.com"), ("Moov", "www.moov.com.ar"), ("Dexter", "www.dexter.com.ar"), ("Stock Center", "www.stockcenter.com.ar"),
    ("Farmacity", "www.farmacity.com"), ("Simplicity", "www.simplicity.com.ar"), ("Juleriaque", "www.juleriaque.com.ar"),
    ("Perfumerías Rouge", "www.perfumeriasrouge.com"), ("Parfumerie", "www.parfumerie.com.ar"),
]
Q = sys.argv[1] if len(sys.argv) > 1 else "perfume"
if os.environ.get("TIENDAS"):
    TIENDAS = [(d.split(".")[1] if d.startswith("www.") else d.split(".")[0], d) for d in os.environ["TIENDAS"].split(",") if d]

def resumen_vtex(p):
    it = (p.get("items") or [{}])[0]
    sel = (it.get("sellers") or [{}])[0]
    of = sel.get("commertialOffer") or {}
    cuotas = [c for c in (of.get("Installments") or []) if c.get("InterestRate") == 0 and c.get("NumberOfInstallments", 1) > 1]
    mx = max(cuotas, key=lambda c: c["NumberOfInstallments"]) if cuotas else None
    sistemas = sorted({c.get("PaymentSystemName") for c in (of.get("Installments") or [])})
    return {"nombre": (p.get("productName") or "")[:50], "ean": it.get("ean"), "img": bool(it.get("images")),
            "precio": of.get("Price"), "lista": of.get("ListPrice"), "stock": of.get("AvailableQuantity"),
            "csi": f'{mx["NumberOfInstallments"]}x {mx.get("PaymentSystemName")}' if mx else None,
            "medios": sistemas[:8], "teasers": [t.get("Name") or t.get("<Name>k__BackingField") for t in (of.get("Teasers") or [])][:3],
            "link": p.get("link")}

def probar(nombre, dom):
    out = {"tienda": nombre, "dominio": dom}
    for tipo, url in [("vtex", f"https://{dom}/api/catalog_system/pub/products/search?ft={Q}&_from=0&_to=2"),
                      ("vtex_is", f"https://{dom}/api/io/_v/api/intelligent-search/product_search/trade-policy/1?query={Q}&count=2")]:
        t0 = time.time()
        try:
            r = requests.get(url, headers=UA, timeout=15, allow_redirects=True)
            ct = r.headers.get("content-type", "")
            dato = {"estado": r.status_code, "ms": int((time.time() - t0) * 1000), "tipo": ct.split(";")[0], "final": r.url[:80]}
            if r.status_code in (200, 206) and "json" in ct:
                j = r.json()
                prods = j if isinstance(j, list) else (j.get("products") or [])
                dato["n"] = len(prods)
                if prods:
                    dato["ejemplo"] = resumen_vtex(prods[0])
            else:
                dato["texto"] = r.text[:120].replace("\n", " ")
            out[tipo] = dato
            if dato.get("n"):
                break
        except Exception as e:
            out[tipo] = {"error": f"{type(e).__name__}: {str(e)[:120]}", "ms": int((time.time() - t0) * 1000)}
    return out

res = [probar(n, d) for n, d in TIENDAS]
t0 = time.time()
try:
    r = requests.get(f"https://api.mercadolibre.com/sites/MLA/search?q={Q}&limit=2", headers=UA, timeout=15)
    res.append({"tienda": "Mercado Libre", "api": {"estado": r.status_code, "texto": r.text[:200]}})
except Exception as e:
    res.append({"tienda": "Mercado Libre", "api": {"error": str(e)[:120]}})
print(json.dumps(res, ensure_ascii=False, indent=1))
with open(os.environ.get("GITHUB_STEP_SUMMARY", "/dev/null"), "a") as f:
    f.write("```json\n" + json.dumps(res, ensure_ascii=False, indent=1) + "\n```\n")
