"""Pruebas de la búsqueda de fotos (sin red ni base). Correr: python -m unittest ingest/test_imagenes.py"""
from __future__ import annotations

import os
import sys
import types
import unittest

sys.path.insert(0, os.path.dirname(__file__))
if "sepa" not in sys.modules:
    sys.modules["sepa"] = types.SimpleNamespace(conectar=None, log=lambda *a: None, USER_AGENT="x",
                                                resumen=lambda *a: None)
import imagenes  # noqa: E402

imagenes.PAUSA_TIENDA = 0


class Resp:
    def __init__(self, status, data):
        self.status_code, self._data = status, data

    def json(self):
        return self._data


class Sesion:
    def __init__(self, por_codigo):
        self.por_codigo, self.pedidos = por_codigo, []

    def get(self, url, params=None, **_):
        codigo = params["fq"].split(":", 1)[1]
        self.pedidos.append(codigo)
        return Resp(200, self.por_codigo.get(codigo, []))


def producto(ean):
    return [{"items": [{"ean": ean, "images": [{"imageUrl": "https://x.vteximg.com.br/arquivos/ids/1/a.jpg"}]}]}]


class Fotos(unittest.TestCase):
    def test_variantes_sin_ceros(self):
        self.assertEqual(imagenes.variantes("0040008650593"), ["0040008650593", "40008650593", "040008650593"])
        self.assertEqual(imagenes.variantes("7790387000329"), ["7790387000329"])

    def test_encuentra_el_codigo_corto_que_tiene_la_tienda(self):
        s = Sesion({"40008650593": producto("40008650593")})
        url = imagenes.foto_en_tienda(s, "t.com.ar", "0040008650593")
        self.assertEqual(url, "https://x.vteximg.com.br/arquivos/ids/1-500-500/a.jpg")
        self.assertEqual(s.pedidos, ["0040008650593", "40008650593"])

    def test_no_acepta_otro_codigo(self):
        s = Sesion({"7790387000329": producto("7790387000330")})
        self.assertIsNone(imagenes.foto_en_tienda(s, "t.com.ar", "7790387000329"))


if __name__ == "__main__":
    unittest.main()
