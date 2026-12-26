"""Pruebas del seguimiento de precios de tiendas online (sin red ni base).

Correr: python -m unittest ingest/test_tiendas.py
"""
from __future__ import annotations

import os
import sys
import time
import types
import unittest

sys.path.insert(0, os.path.dirname(__file__))
if "sepa" not in sys.modules:  # evita depender de duckdb/psycopg para probar
    sys.modules["sepa"] = types.SimpleNamespace(conectar=None, log=lambda *a: None)
import tiendas  # noqa: E402

tiendas.PAUSA = 0


class Resp:
    def __init__(self, status: int, data):
        self.status_code, self._data = status, data

    def json(self):
        return self._data


def producto_vtex(pid: str, items: list[tuple[str, float]], link="/prod/p") -> dict:
    return {"productId": pid, "productName": f"Producto {pid}", "brand": "Marca", "link": link,
            "items": [{"itemId": sku, "ean": "7790000000017", "images": [],
                       "sellers": [{"commertialOffer": {"Price": precio, "ListPrice": precio,
                                                        "AvailableQuantity": 5, "Installments": []}}]}
                      for sku, precio in items]}


class SesionFalsa:
    def __init__(self, rutas):
        self.rutas, self.pedidos, self.headers = rutas, [], {}

    def _r(self, url):
        self.pedidos.append(url)
        for clave, resp in self.rutas.items():
            if clave in url:
                return resp(url) if callable(resp) else resp
        return Resp(404, None)

    def get(self, url, **_):
        return self._r(url)

    def post(self, url, json=None, **_):
        self.pedidos.append(json)
        return self._r(url)


class ReleerVtex(unittest.TestCase):
    def test_toma_el_sku_pedido_y_no_otro_talle(self):
        # El producto tiene dos SKUs; se pidió el segundo: su precio es el que vale.
        s = SesionFalsa({"products/search": Resp(200, [producto_vtex("1", [("10", 1000.0), ("11", 1500.0)])])})
        out = tiendas.releer_vtex(s, "tienda.com.ar", ["11"])
        self.assertEqual([(x["sku"], x["precio"]) for x in out], [("11", 150000)])
        self.assertIn("fq=skuId:11", s.pedidos[0])

    def test_varios_skus_en_una_consulta(self):
        s = SesionFalsa({"products/search": Resp(200, [producto_vtex("1", [("10", 10.0)]),
                                                        producto_vtex("2", [("20", 20.0)])])})
        out = tiendas.releer_vtex(s, "tienda.com.ar", ["10", "20", "30"])
        self.assertEqual(sorted(x["sku"] for x in out), ["10", "20"])
        self.assertEqual(len(s.pedidos), 1)
        self.assertIn("fq=skuId:10&fq=skuId:20&fq=skuId:30", s.pedidos[0])

    def test_sin_stock_no_se_guarda(self):
        p = producto_vtex("1", [("10", 10.0)])
        p["items"][0]["sellers"][0]["commertialOffer"]["AvailableQuantity"] = 0
        s = SesionFalsa({"products/search": Resp(200, [p])})
        self.assertEqual(tiendas.releer_vtex(s, "tienda.com.ar", ["10"]), [])


class ReleerShopify(unittest.TestCase):
    def test_precio_en_centavos_de_la_pagina(self):
        s = SesionFalsa({"/products/perfume-x.js": Resp(200, {"id": 99, "title": "Perfume X", "price": 4599900,
                                                              "compare_at_price": 5000000, "available": True,
                                                              "featured_image": "//cdn.shopify.com/a.jpg"})})
        x = tiendas.releer_shopify(s, "t.com.ar", "99", "https://t.com.ar/products/perfume-x")
        self.assertEqual((x["precio"], x["precio_lista"]), (4599900, 5000000))
        self.assertEqual(x["imagen_url"], "https://cdn.shopify.com/a.jpg")

    def test_producto_borrado(self):
        s = SesionFalsa({})
        self.assertIsNone(tiendas.releer_shopify(s, "t.com.ar", "99", "https://t.com.ar/products/x"))


class ReleerMagento(unittest.TestCase):
    def test_filtra_por_sku(self):
        data = {"data": {"products": {"items": [
            {"name": "Heladera", "sku": "H1", "url_key": "heladera", "url_suffix": ".html", "small_image": {},
             "price_range": {"minimum_price": {"final_price": {"value": 900000}, "regular_price": {"value": 1000000}}}},
        ]}}}
        s = SesionFalsa({"/graphql": Resp(200, data)})
        out = tiendas.releer_magento(s, "m.com.ar", ["H1", "H2"])
        self.assertEqual([(x["sku"], x["precio"], x["precio_lista"]) for x in out], [("H1", 90000000, 100000000)])
        self.assertEqual(s.pedidos[0]["variables"], {"s": ["H1", "H2"]})


class LeerTienda(unittest.TestCase):
    def test_suma_los_conocidos_que_no_salieron_en_la_muestra(self):
        def buscar(url):
            if "fq=skuId" in url:  # seguimiento: devuelve el 77 con precio nuevo; el 88 ya no se vende
                return Resp(200, [producto_vtex("7", [("77", 123.0)])])
            return Resp(200, [producto_vtex("1", [("10", 10.0)])])

        sesion = SesionFalsa({"products/search": buscar})
        orig = tiendas.requests.Session
        tiendas.requests.Session = lambda: sesion
        try:
            t = {"id": "x", "nombre": "X", "plataforma": "vtex", "dominio": "x.com.ar", "rubros": []}
            _, items, errores, releidos = tiendas.leer_tienda(
                t, time.time() + 30, [("10", "https://x.com.ar/a/p"), ("77", "u"), ("88", "u")])
        finally:
            tiendas.requests.Session = orig
        self.assertEqual(errores, [])
        self.assertEqual({x["sku"]: x["precio"] for x in items}, {"10": 1000, "77": 12300})
        self.assertEqual(releidos, 1)
        seg = [u for u in sesion.pedidos if "fq=skuId" in u]
        self.assertEqual(len(seg), 1)
        self.assertNotIn("skuId:10", seg[0])  # el que ya vino en la muestra no se vuelve a pedir


if __name__ == "__main__":
    unittest.main()
