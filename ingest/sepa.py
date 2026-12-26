#!/usr/bin/env python3
"""Ingesta diaria de precios SEPA (Precios Claros) para Radar de Precios AR.

Qué hace:
  1. Busca en el portal oficial de datos (CKAN) el archivo diario más reciente.
  2. Si esa fecha ya está cargada en la base, termina (salvo --forzar).
  3. Descarga y descomprime (un ZIP que trae un ZIP por comercio).
  4. Procesa con DuckDB: comercios, sucursales, productos con código EAN,
     promociones, precios por sucursal (provincias con detalle), precios por cadena,
     precios nacionales e historial.
  5. Carga las tablas de staging como `sepa_ingestor` y llama a ingesta.aplicar_snapshot(),
     que reemplaza los datos en una sola transacción.

No se inventa nada: si un dato falta o es inconsistente, se descarta.

Uso:
  python ingest/sepa.py                 # corrida normal
  python ingest/sepa.py --forzar        # recarga aunque la fecha ya esté
  python ingest/sepa.py --archivo x.zip --fecha 2026-12-05 --sin-carga   # prueba local
"""
from __future__ import annotations

import argparse
import csv
import datetime as dt
import json
import math
import os
import re
import shutil
import sys
import time
import unicodedata
import zipfile
from pathlib import Path

import duckdb
import requests

CKAN_PAQUETE = "https://datos.produccion.gob.ar/api/3/action/package_show?id=sepa-precios"
USER_AGENT = "RadarDePreciosAR/1.0 (+https://github.com/gabrielsimoalpha90-prog/radar-precios-ar)"
REF_PROYECTO = os.environ.get("SUPABASE_REF", "estcvpmrqingzmuztbfq")
SUPABASE_URL = os.environ.get("SUPABASE_URL", f"https://{REF_PROYECTO}.supabase.co")
SUPABASE_ANON_KEY = os.environ.get("SUPABASE_ANON_KEY", "")

# Límites para no pasarse del plan gratuito de la base (500 MB).
MAX_FILAS_DETALLE = int(os.environ.get("MAX_FILAS_DETALLE", "1200000"))
MAX_FILAS_CADENA = int(os.environ.get("MAX_FILAS_CADENA", "1500000"))
MIN_SUCURSALES_HISTORIAL = int(os.environ.get("MIN_SUCURSALES_HISTORIAL", "3"))
TAMANO_MAXIMO_MB = float(os.environ.get("TAMANO_MAXIMO_MB", "430"))

# Centro de referencia para priorizar sucursales cuando hay que recortar el detalle.
CENTROS_PROVINCIA = {
    "AR-X": (-31.4167, -64.1833),  # Córdoba capital
    "AR-C": (-34.6037, -58.3816),
    "AR-B": (-34.9215, -57.9545),
    "AR-S": (-32.9468, -60.6393),
    "AR-M": (-32.8895, -68.8458),
}

PROVINCIAS_ISO = {
    "ciudad autonoma de buenos aires": "AR-C", "caba": "AR-C", "capital federal": "AR-C",
    "buenos aires": "AR-B", "catamarca": "AR-K", "chaco": "AR-H", "chubut": "AR-U",
    "cordoba": "AR-X", "corrientes": "AR-W", "entre rios": "AR-E", "formosa": "AR-P",
    "jujuy": "AR-Y", "la pampa": "AR-L", "la rioja": "AR-F", "mendoza": "AR-M",
    "misiones": "AR-N", "neuquen": "AR-Q", "rio negro": "AR-R", "salta": "AR-A",
    "san juan": "AR-J", "san luis": "AR-D", "santa cruz": "AR-Z", "santa fe": "AR-S",
    "santiago del estero": "AR-G", "tierra del fuego": "AR-V", "tucuman": "AR-T",
}

DIAS = ["lunes", "martes", "miercoles", "jueves", "viernes", "sabado", "domingo"]


# ---------------------------------------------------------------------------
# Utilidades
# ---------------------------------------------------------------------------
def log(msg: str) -> None:
    print(f"[{dt.datetime.now().strftime('%H:%M:%S')}] {msg}", flush=True)


def resumen(md: str) -> None:
    """Agrega texto al resumen visible de la corrida en GitHub Actions."""
    ruta = os.environ.get("GITHUB_STEP_SUMMARY")
    if ruta:
        with open(ruta, "a", encoding="utf-8") as f:
            f.write(md + "\n")


def sin_acentos(s: str) -> str:
    return "".join(c for c in unicodedata.normalize("NFD", s) if unicodedata.category(c) != "Mn")


def normalizar_espacios(s: str | None) -> str:
    return re.sub(r"\s+", " ", (s or "")).strip()


def provincia_iso(valor: str | None) -> str | None:
    v = normalizar_espacios(valor)
    if not v:
        return None
    if re.fullmatch(r"AR-[A-Z]", v.upper()):
        return v.upper()
    clave = sin_acentos(v).lower().replace("provincia de ", "").strip()
    return PROVINCIAS_ISO.get(clave)


# Capitales y ciudades grandes: se usan solo si la sucursal no informa su provincia.
REFERENCIAS_PROVINCIA = [
    ("AR-C", -34.6037, -58.3816), ("AR-B", -34.9215, -57.9545), ("AR-B", -38.0055, -57.5426),
    ("AR-B", -38.7183, -62.2663), ("AR-B", -34.7, -58.6), ("AR-B", -34.45, -58.9), ("AR-B", -36.8927, -60.3225),
    ("AR-K", -28.4696, -65.7795), ("AR-H", -27.4512, -58.9866), ("AR-U", -43.3002, -65.1023),
    ("AR-U", -45.8641, -67.4966), ("AR-X", -31.4201, -64.1888), ("AR-X", -33.1232, -64.3493),
    ("AR-X", -32.4075, -63.2402), ("AR-X", -31.4271, -62.0827), ("AR-X", -31.2453, -64.4625),
    ("AR-W", -27.4692, -58.8306), ("AR-E", -31.7319, -60.5238), ("AR-E", -32.4846, -58.2321),
    ("AR-P", -26.1775, -58.1781), ("AR-Y", -24.1858, -65.2995), ("AR-L", -36.6167, -64.2833),
    ("AR-F", -29.4131, -66.8558), ("AR-M", -32.8895, -68.8458), ("AR-M", -34.6177, -68.3301),
    ("AR-N", -27.3671, -55.8961), ("AR-Q", -38.9516, -68.0591), ("AR-R", -40.8135, -62.9967),
    ("AR-R", -41.1335, -71.3103), ("AR-R", -39.0333, -67.5833), ("AR-A", -24.7821, -65.4232),
    ("AR-J", -31.5375, -68.5364), ("AR-D", -33.2950, -66.3356), ("AR-D", -33.6757, -65.4578),
    ("AR-Z", -51.6230, -69.2168), ("AR-S", -31.6107, -60.6973), ("AR-S", -32.9468, -60.6393),
    ("AR-S", -29.15, -59.65), ("AR-G", -27.7951, -64.2615), ("AR-V", -54.8019, -68.3030),
    ("AR-V", -53.7877, -67.7097), ("AR-T", -26.8083, -65.2176),
]


def distancia_a_provincia(lat: float, lng: float, codigo: str) -> float:
    """Distancia (en grados aprox.) al punto de referencia más cercano de esa provincia."""
    puntos = [(plat, plng) for c, plat, plng in REFERENCIAS_PROVINCIA if c == codigo]
    if not puntos:
        return 0.0
    return min(math.hypot(lat - a, (lng - b) * math.cos(math.radians(lat))) for a, b in puntos)


def provincia_por_coordenadas(lat: float | None, lng: float | None) -> str | None:
    if lat is None or lng is None:
        return None
    mejor, dist = None, 1e9
    for codigo, plat, plng in REFERENCIAS_PROVINCIA:
        d = math.hypot(lat - plat, (lng - plng) * math.cos(math.radians(lat)))
        if d < dist:
            mejor, dist = codigo, d
    return mejor if dist < 3.0 else None


def ean_normalizado(codigo: str | None) -> str | None:
    """Mismo criterio que la app y la función producto_por_ean: UPC-A → EAN-13."""
    c = re.sub(r"\D", "", codigo or "")
    if len(c) == 14 and c.startswith("0"):
        c = c[1:]
    if len(c) == 12:
        c = "0" + c
    if len(c) not in (8, 13, 14) or set(c) == {"0"}:
        return None
    suma, peso = 0, 3
    for ch in reversed(c[:-1]):
        suma += int(ch) * peso
        peso = 1 if peso == 3 else 3
    if (10 - suma % 10) % 10 != int(c[-1]):
        return None
    return c


_MINUSCULAS = {"de", "del", "la", "las", "el", "los", "con", "sin", "en", "y", "x", "para", "al", "a", "o", "e", "p/", "c/", "s/"}
_UNIDADES = {"ml", "cc", "gr", "g", "kg", "lt", "l", "cm", "mm", "mt", "m", "un", "u", "uni", "unid", "grs", "lts", "kgs"}


def titulo(s: str | None) -> str:
    """Pasa textos en MAYÚSCULAS a un formato legible, sin tocar los que ya vienen bien."""
    s = normalizar_espacios(s)
    if not s:
        return s
    letras = [c for c in s if c.isalpha()]
    if letras and sum(c.isupper() for c in letras) / len(letras) < 0.7:
        return s  # ya viene con mayúsculas y minúsculas
    palabras = []
    for i, w in enumerate(s.lower().split(" ")):
        if any(ch.isdigit() for ch in w) or w in _UNIDADES:
            palabras.append(w)
        elif i > 0 and w in _MINUSCULAS:
            palabras.append(w)
        else:
            palabras.append(re.sub(r"[^\W\d_]", lambda m: m.group(0).upper(), w, count=1))
    return " ".join(palabras)


def numero_corto(x: float | None) -> str | None:
    if x is None or (isinstance(x, float) and (math.isnan(x) or math.isinf(x))):
        return None
    if abs(x - round(x)) < 1e-9:
        return str(int(round(x)))
    return f"{x:.3f}".rstrip("0").rstrip(".")


_UNIDAD_TEXTO = {"gr": "g", "grs": "g", "g": "g", "kg": "kg", "kgs": "kg", "cc": "ml", "ml": "ml", "lt": "l",
                 "lts": "l", "l": "l", "un": "u.", "u": "u.", "uni": "u.", "unid": "u.", "mt": "m", "m": "m",
                 "cm": "cm", "mm": "mm"}


def presentacion(cantidad: float | None, unidad: str | None) -> tuple[str | None, float | None, str | None]:
    u = sin_acentos(normalizar_espacios(unidad)).lower().rstrip(".")
    u = _UNIDAD_TEXTO.get(u, u or None)
    n = numero_corto(cantidad)
    if n is None or cantidad is None or cantidad <= 0:
        return (None, None, u)
    return (f"{n} {u}" if u else n, round(float(cantidad), 3), u)


# ---------------------------------------------------------------------------
# Clasificación de promociones
# ---------------------------------------------------------------------------
_CONDICIONES = re.compile(
    r"\b(tarj(?:eta)?s?|banco|bco|visa|master(?:card)?|maestro|amex|american express|naranja|cabal|"
    r"mercado ?pago|modo|cuenta dni|club|comunidad|socios?|clientes?|mi (?:carrefour|coto|dia|vea|disco|jumbo)|"
    r"app|aplicacion|billetera|jubilad[oa]s?|debito|credito|cuotas|bna|nacion|santander|galicia|macro|bbva|"
    r"frances|icbc|hsbc|patagonia|supervielle|credicoop|bancor|cordobesa|ciudad|provincia|cencopay|cencosud|"
    r"online|web|e-?commerce|pagando|abonando|efectivo|cupon|codigo|reintegro|personal pay|uala|prex|brubank|"
    r"lunes|martes|miercoles|jueves|viernes|sabados?|domingos?|fin de semana|finde)\b"
)
_NXM = re.compile(r"\b(\d{1,2})\s*x\s*(\d{1,2})\b")
_ENESIMA_AL = re.compile(r"\b([2-6])\s*(?:da|do|ra|ro|ta|to|°|º|a|o)?\.?\s*(?:unid(?:ad)?\.?|u\.?)?\s*al\s*\d{1,3}\s*%")
_PCT_EN_ENESIMA = re.compile(r"\d{1,3}\s*%[^0-9]{0,25}?\b([2-6])\s*(?:da|do|ra|ro|ta|to|°|º)\b")
_ENESIMA_PALABRA = {"segunda": 2, "tercera": 3, "cuarta": 4}
_LLEVANDO = re.compile(r"\bllevando\s*(\d{1,2})\b")
_UMBRAL = re.compile(r"\b(?:a partir de|desde|minimo(?: de)?|mas de)\s*(\d{1,2})\s*(?:u\b|unid|unidades|productos)|\b(\d{1,2})\s*(?:u|unid\.?|unidades)?\s*o\s*mas\b")


def clasificar_promo(leyenda: str) -> tuple[str, int, str | None]:
    """Devuelve (tipo, cantidad_minima, condicion) con el mismo criterio que calcular_total()."""
    t = sin_acentos(leyenda).lower()
    minimo, tipo = 1, "directo"

    m = _NXM.search(t)
    if m and int(m.group(1)) > int(m.group(2)) >= 1:
        minimo, tipo = int(m.group(1)), "grupo"
    else:
        m = _ENESIMA_AL.search(t) or _PCT_EN_ENESIMA.search(t)
        if m:
            minimo, tipo = int(m.group(1)), "grupo"
        else:
            for palabra, n in _ENESIMA_PALABRA.items():
                if re.search(rf"\b{palabra}\s+unidad", t):
                    minimo, tipo = n, "grupo"
                    break
    if tipo == "directo":
        m = _UMBRAL.search(t)
        if m:
            minimo, tipo = int(m.group(1) or m.group(2)), "umbral"
        else:
            m = _LLEVANDO.search(t)
            if m and int(m.group(1)) > 1:
                minimo, tipo = int(m.group(1)), ("umbral" if "o mas" in t else "grupo")
    minimo = max(1, min(minimo, 99))

    if _CONDICIONES.search(t):
        return ("condicional", minimo, normalizar_espacios(leyenda)[:120])
    return (tipo, minimo, None)


# ---------------------------------------------------------------------------
# Backend (lectura pública y conexión de carga)
# ---------------------------------------------------------------------------
def estado_backend() -> dict:
    if not SUPABASE_ANON_KEY:
        return {}
    r = requests.post(
        f"{SUPABASE_URL}/rest/v1/rpc/estado_datos",
        headers={"apikey": SUPABASE_ANON_KEY, "Authorization": f"Bearer {SUPABASE_ANON_KEY}",
                 "Content-Type": "application/json"},
        json={}, timeout=30,
    )
    r.raise_for_status()
    return r.json() or {}


def conectar():
    import psycopg

    password = os.environ.get("PGPASSWORD")
    if not password:
        raise SystemExit("Falta PGPASSWORD (credencial de sepa_ingestor).")
    hosts = [h for h in os.environ.get("PGHOSTS", "").split(",") if h] or [
        "aws-1-sa-east-1.pooler.supabase.com",
        "aws-0-sa-east-1.pooler.supabase.com",
    ]
    usuario = os.environ.get("PGUSER", f"sepa_ingestor.{REF_PROYECTO}")
    ultimo_error = None
    for intento in range(1, 7):
        for host in hosts:
            try:
                con = psycopg.connect(
                    host=host, port=int(os.environ.get("PGPORT", "5432")), dbname="postgres",
                    user=usuario, password=password, sslmode="require", connect_timeout=20,
                    application_name="radar-ingesta-sepa",
                )
                log(f"Conectado a la base por {host}")
                return con
            except Exception as e:  # noqa: BLE001
                ultimo_error = e
                log(f"  Conexión fallida por {host} (intento {intento}): {str(e).splitlines()[0][:200]}")
        time.sleep(min(10 * intento, 40))
    raise SystemExit(f"No se pudo conectar a la base: {ultimo_error}")


# ---------------------------------------------------------------------------
# Descarga
# ---------------------------------------------------------------------------
def _leer_portal() -> requests.Response:
    """El portal del gobierno a veces no responde por un rato: se reintenta antes de rendirse."""
    esperas = [int(x) for x in os.environ.get("ESPERAS_PORTAL", "30,90,240").split(",") if x.strip()]
    for intento in range(len(esperas) + 1):
        try:
            r = requests.get(CKAN_PAQUETE, headers={"User-Agent": USER_AGENT}, timeout=(30, 90))
            r.raise_for_status()
            return r
        except requests.RequestException as e:
            if intento >= len(esperas):
                raise SystemExit(
                    "El portal de datos del gobierno (datos.produccion.gob.ar) no responde "
                    f"({type(e).__name__}). Quedan los precios de la última carga; se reintenta en la próxima corrida."
                ) from e
            log(f"  El portal no responde ({type(e).__name__}); reintento en {esperas[intento]} s")
            time.sleep(esperas[intento])
    raise AssertionError("inalcanzable")


def recurso_mas_reciente(fecha_pedida: dt.date | None) -> tuple[dt.date, str, str]:
    r = _leer_portal()
    recursos = r.json()["result"]["resources"]
    candidatos = []
    for rec in recursos:
        nombre = normalizar_espacios(rec.get("name"))
        url = (rec.get("url") or "").strip()
        textos = " ".join(normalizar_espacios(str(rec.get(k) or "")) for k in ("name", "description", "url"))
        es_zip = ".zip" in url.lower() or (rec.get("format") or "").lower() == "zip"
        if not es_zip or "sepa" not in textos.lower():
            continue
        m = re.search(r"(\d{4})-(\d{2})-(\d{2})", textos) or re.search(r"(\d{2})/(\d{2})/(\d{4})", textos)
        fecha = None
        if m and len(m.group(1)) == 4:
            fecha = dt.date(int(m.group(1)), int(m.group(2)), int(m.group(3)))
        elif m:
            fecha = dt.date(int(m.group(3)), int(m.group(2)), int(m.group(1)))
        if fecha is None:
            # Sin fecha en el nombre: se usa el día de la semana del archivo y su última modificación.
            modif = (rec.get("last_modified") or rec.get("created") or "")[:10]
            dia = re.search(r"sepa_(lunes|martes|miercoles|jueves|viernes|sabado|domingo)", sin_acentos(textos).lower())
            if modif and dia:
                fecha = dt.date.fromisoformat(modif)
                objetivo = DIAS.index(dia.group(1))
                while fecha.weekday() != objetivo:
                    fecha -= dt.timedelta(days=1)
        if fecha:
            candidatos.append((fecha, url, nombre or url.rsplit("/", 1)[-1]))
    if not candidatos:
        for rec in recursos[:12]:
            log(f"  recurso: name={rec.get('name')!r} url={rec.get('url')!r} format={rec.get('format')!r} "
                f"modif={rec.get('last_modified')!r}")
        raise SystemExit("El portal no lista archivos diarios de SEPA.")
    candidatos.sort(reverse=True)
    log("Archivos disponibles: " + ", ".join(f"{f.isoformat()}" for f, _, _ in candidatos))
    if fecha_pedida:
        for c in candidatos:
            if c[0] == fecha_pedida:
                return c
        raise SystemExit(f"No hay archivo para {fecha_pedida}.")
    return candidatos[0]


def descargar(url: str, destino: Path) -> None:
    for intento in range(1, 5):
        try:
            with requests.get(url, headers={"User-Agent": USER_AGENT}, stream=True, timeout=(30, 300)) as r:
                r.raise_for_status()
                total = int(r.headers.get("Content-Length") or 0)
                hecho, ultimo = 0, time.time()
                with open(destino, "wb") as f:
                    for chunk in r.iter_content(chunk_size=1 << 20):
                        f.write(chunk)
                        hecho += len(chunk)
                        if time.time() - ultimo > 15:
                            log(f"  descargados {hecho / 1e6:.0f} MB" + (f" de {total / 1e6:.0f} MB" if total else ""))
                            ultimo = time.time()
            if total and destino.stat().st_size != total:
                raise IOError("Descarga incompleta")
            log(f"Descarga completa: {destino.stat().st_size / 1e6:.0f} MB")
            return
        except Exception as e:  # noqa: BLE001
            log(f"  Error de descarga (intento {intento}): {e}")
            time.sleep(15 * intento)
    raise SystemExit("No se pudo descargar el archivo de SEPA.")


def descomprimir(zip_path: Path, destino: Path) -> int:
    """Extrae un ZIP que trae un ZIP por comercio. Devuelve cuántos comercios encontró."""
    n = 0

    def extraer(zf: zipfile.ZipFile, carpeta: Path) -> None:
        nonlocal n
        carpeta.mkdir(parents=True, exist_ok=True)
        hubo_csv = False
        for info in zf.infolist():
            nombre = info.filename
            base = Path(nombre).name.lower()
            if info.is_dir() or base.startswith("._") or "__macosx" in nombre.lower():
                continue
            if base.endswith(".zip"):
                sub = carpeta / f"z{len(list(carpeta.iterdir()))}"
                with zf.open(info) as fz:
                    tmp = carpeta / "_tmp.zip"
                    with open(tmp, "wb") as out:
                        shutil.copyfileobj(fz, out, 1 << 20)
                try:
                    with zipfile.ZipFile(tmp) as interno:
                        extraer(interno, sub)
                except zipfile.BadZipFile:
                    log(f"  ZIP dañado, se omite: {nombre}")
                tmp.unlink(missing_ok=True)
            elif base in ("comercio.csv", "sucursales.csv", "productos.csv"):
                with zf.open(info) as fz, open(carpeta / base, "wb") as out:
                    shutil.copyfileobj(fz, out, 1 << 20)
                hubo_csv = True
        if hubo_csv:
            n += 1

    with zipfile.ZipFile(zip_path) as zf:
        extraer(zf, destino)
    return n


# ---------------------------------------------------------------------------
# Procesamiento
# ---------------------------------------------------------------------------
LECTOR = ("delim='|', header=true, all_varchar=true, union_by_name=true, ignore_errors=true, "
          "null_padding=true, quote='\"', escape='\"', strict_mode=false, max_line_size=4194304")


def procesar(carpeta: Path, trabajo: Path, provincias_detalle: list[str]) -> dict:
    """Arma los CSV de staging en `trabajo/salida`. Devuelve estadísticas."""
    salida = trabajo / "salida"
    salida.mkdir(parents=True, exist_ok=True)
    db = duckdb.connect(str(trabajo / "sepa.duckdb"))
    db.execute(f"SET temp_directory='{trabajo / 'tmp'}'")
    db.execute(f"SET memory_limit='{os.environ.get('DUCKDB_MEMORIA', '4GB')}'")
    db.execute("SET preserve_insertion_order=false")
    db.execute("""
        create or replace macro num(x) as try_cast(
          case when x like '%,%' and x like '%.%' then replace(replace(x, '.', ''), ',', '.')
               when x like '%,%' then replace(x, ',', '.') else x end as double);
        create or replace macro centavos(x) as case
          when num(trim(x)) between 0.01 and 20000000 then cast(round(num(trim(x)) * 100) as integer) end;
    """)
    est: dict = {}
    g = lambda nombre: str(carpeta / "**" / nombre)  # noqa: E731

    # ---- Comercios
    log("Leyendo comercios…")
    comercios = db.execute(f"""
        select trim(id_comercio) id_comercio, trim(id_bandera) id_bandera, trim(comercio_cuit) cuit,
               trim(comercio_razon_social) razon_social, trim(comercio_bandera_nombre) nombre,
               trim(comercio_bandera_url) url, trim(comercio_ultima_actualizacion) actualizado
          from read_csv('{g('comercio.csv')}', {LECTOR})
         where regexp_matches(trim(id_comercio), '^[0-9]+$') and regexp_matches(trim(id_bandera), '^[0-9]+$')
    """).fetchall()
    filas_com = {}
    for idc, idb, cuit, razon, nombre, url, actualizado in comercios:
        nom = normalizar_espacios(nombre) or normalizar_espacios(razon)
        if not nom:
            continue
        fecha = None
        m = re.search(r"\d{4}-\d{2}-\d{2}", actualizado or "")
        if m:
            fecha = m.group(0)
        if url and not re.match(r"^https?://", url.strip(), re.I):
            url = "https://" + url.strip()
        filas_com[(idc, idb)] = [idc, idb, normalizar_espacios(cuit) or None, normalizar_espacios(razon) or None,
                                 nom, (url or "").strip() or None, "supermercado", fecha]
    est["comercios"] = len(filas_com)

    # ---- Sucursales
    log("Leyendo sucursales…")
    cols_horario = ", ".join(f"trim(sucursales_{d}_horario_atencion) h_{d}" for d in DIAS)
    sucs = db.execute(f"""
        select trim(id_comercio), trim(id_bandera), trim(id_sucursal), trim(sucursales_nombre), trim(sucursales_tipo),
               trim(sucursales_calle), trim(sucursales_numero), num(trim(sucursales_latitud)), num(trim(sucursales_longitud)),
               trim(sucursales_observaciones), trim(sucursales_barrio), trim(sucursales_codigo_postal),
               trim(sucursales_localidad), trim(sucursales_provincia), {cols_horario}
          from read_csv('{g('sucursales.csv')}', {LECTOR})
         where regexp_matches(trim(id_comercio), '^[0-9]+$') and regexp_matches(trim(id_sucursal), '^[0-9]+$')
    """).fetchall()
    filas_suc = {}
    for r in sucs:
        idc, idb, ids, nombre, tipo, calle, numero, lat, lng, obs, barrio, cp, loc, prov = r[:14]
        horarios = {d: normalizar_espacios(h) for d, h in zip(DIAS, r[14:]) if normalizar_espacios(h)}
        if lat is not None and lng is not None and not (-56 <= lat <= -21 and -74 <= lng <= -53):
            lat, lng = None, None  # coordenadas fuera de Argentina: no se inventan
        direccion = normalizar_espacios(f"{calle or ''} {numero or ''}") or None
        loc = None if normalizar_espacios(loc) in ("", "-", ".", "0") else loc
        informada = provincia_iso(prov)
        por_coord = provincia_por_coordenadas(lat, lng)
        provincia = informada or provincia_iso(loc) or por_coord
        if informada and por_coord and informada != por_coord and distancia_a_provincia(lat, lng, informada) > 2.5:
            provincia = por_coord  # la provincia informada no coincide con las coordenadas (error de origen)
            est["provincias_corregidas"] = est.get("provincias_corregidas", 0) + 1
        elif not informada and provincia:
            est["provincias_inferidas"] = est.get("provincias_inferidas", 0) + 1
        filas_suc[(idc, idb, ids)] = {
            "fila": [idc, idb, ids, titulo(nombre) or None, normalizar_espacios(tipo) or None, titulo(direccion) or None,
                     titulo(barrio) or None, normalizar_espacios(cp) or None, titulo(loc) or None, provincia,
                     lat, lng, json.dumps(horarios, ensure_ascii=False) if horarios else None,
                     normalizar_espacios(obs) or None],
            "prov": provincia, "lat": lat, "lng": lng,
        }
    est["sucursales"] = len(filas_suc)
    db.execute("create or replace table suc (id_comercio varchar, id_bandera varchar, id_sucursal varchar, prov varchar, lat double, lng double)")
    db.executemany("insert into suc values (?, ?, ?, ?, ?, ?)",
                   [[k[0], k[1], k[2], v["prov"], v["lat"], v["lng"]] for k, v in filas_suc.items()])

    # ---- Precios crudos (solo productos con EAN)
    log("Leyendo precios…")
    db.execute(f"""
        create or replace table crudo as
        select trim(id_comercio) id_comercio, trim(id_bandera) id_bandera, trim(id_sucursal) id_sucursal,
               trim(id_producto) id_producto, productos_descripcion descripcion, productos_marca marca,
               num(trim(productos_cantidad_presentacion)) cantidad, trim(productos_unidad_medida_presentacion) unidad,
               centavos(productos_precio_lista) lista,
               centavos(productos_precio_unitario_promo1) p1, nullif(trim(productos_leyenda_promo1), '') l1,
               centavos(productos_precio_unitario_promo2) p2, nullif(trim(productos_leyenda_promo2), '') l2
          from read_csv('{g('productos.csv')}', {LECTOR})
         where trim(productos_ean) = '1' and regexp_matches(trim(id_comercio), '^[0-9]+$')
           and regexp_matches(trim(id_sucursal), '^[0-9]+$') and centavos(productos_precio_lista) is not null
    """)
    est["filas_leidas"] = db.execute("select count(*) from crudo").fetchone()[0]
    log(f"  {est['filas_leidas']:,} precios con EAN")

    # EAN normalizados (en Python, una vez por código distinto)
    codigos = [r[0] for r in db.execute("select distinct id_producto from crudo").fetchall()]
    mapa = [(c, ean_normalizado(c)) for c in codigos]
    db.execute("create or replace table eanmap (id_producto varchar, ean varchar)")
    db.executemany("insert into eanmap values (?, ?)", [m for m in mapa if m[1]])
    est["codigos_invalidos"] = sum(1 for _, e in mapa if not e)

    # Promociones: leyendas distintas → clasificación
    leyendas = db.execute("""
        select distinct l from (
          select coalesce(regexp_replace(l1, '\\s+', ' ', 'g'), 'Precio promocional') l from crudo where p1 is not null
          union select coalesce(regexp_replace(l2, '\\s+', ' ', 'g'), 'Precio promocional') from crudo where p2 is not null)
    """).fetchall()
    promos = []
    for (ley,) in leyendas:
        ley = normalizar_espacios(ley)[:300]
        if ley:
            tipo, minimo, cond = clasificar_promo(ley)
            promos.append([ley, tipo, minimo, cond])
    db.execute("create or replace table promo (leyenda varchar, tipo varchar, minimo integer, condicion varchar)")
    db.executemany("insert into promo values (?, ?, ?, ?)", promos)
    est["leyendas_promo"] = len(promos)

    # Precios limpios: EAN normalizado, promos válidas, sin duplicados ni valores absurdos.
    log("Limpiando precios…")
    db.execute("""
        create or replace table base as
        with x as (
          select c.id_comercio, c.id_bandera, c.id_sucursal, e.ean, c.descripcion, c.marca, c.cantidad, c.unidad, c.lista,
                 case when c.p1 >= c.lista * 0.35 and c.p1 < c.lista * 0.999 then c.p1 end p1,
                 case when c.p1 >= c.lista * 0.35 and c.p1 < c.lista * 0.999
                      then coalesce(regexp_replace(c.l1, '\\s+', ' ', 'g'), 'Precio promocional') end l1,
                 case when c.p2 >= c.lista * 0.35 and c.p2 < c.lista * 0.999 then c.p2 end p2,
                 case when c.p2 >= c.lista * 0.35 and c.p2 < c.lista * 0.999
                      then coalesce(regexp_replace(c.l2, '\\s+', ' ', 'g'), 'Precio promocional') end l2
            from crudo c join eanmap e using (id_producto)
        )
        select * from x
        qualify row_number() over (partition by id_comercio, id_bandera, id_sucursal, ean order by lista) = 1
    """)
    db.execute("drop table crudo")
    db.execute("""
        update base set l1 = left(trim(l1), 300), l2 = left(trim(l2), 300);
        create or replace table med as select ean, median(lista) m, count(*) n from base group by ean;
        delete from base b using med where med.ean = b.ean and (
             (med.n >= 5 and (b.lista < med.m * 0.4 or b.lista > med.m * 2.5))
          or (med.n between 3 and 4 and (b.lista < med.m * 0.25 or b.lista > med.m * 4)));
    """)
    db.execute("""
        create or replace table pr as
        select b.*, s.prov, s.lat, s.lng, t1.tipo t1, t1.minimo m1, t2.tipo t2, t2.minimo m2,
               least(b.lista,
                     case when t1.tipo = 'directo' or (t1.tipo in ('grupo', 'umbral') and t1.minimo <= 1) then b.p1 end,
                     case when t2.tipo = 'directo' or (t2.tipo in ('grupo', 'umbral') and t2.minimo <= 1) then b.p2 end) efectivo
          from base b
          left join suc s using (id_comercio, id_bandera, id_sucursal)
          left join promo t1 on t1.leyenda = b.l1
          left join promo t2 on t2.leyenda = b.l2
    """)
    db.execute("drop table base")
    est["precios_validos"] = db.execute("select count(*) from pr").fetchone()[0]
    est["productos"] = db.execute("select count(distinct ean) from pr").fetchone()[0]
    log(f"  {est['precios_validos']:,} precios válidos de {est['productos']:,} productos")
    provs = db.execute("select coalesce(prov, '?') p, count(distinct (id_comercio, id_bandera, id_sucursal)) s, count(*) n "
                       "from pr group by 1 order by 3 desc").fetchall()
    est["por_provincia"] = {p: {"sucursales": s, "precios": n} for p, s, n in provs}
    log("  Por provincia: " + ", ".join(f"{p}={n:,}" for p, _, n in provs))

    # ---- Nacional
    log("Calculando precios nacionales…")
    db.execute("""
        create or replace table nac as
        select ean,
               min(efectivo) precio_min, min(lista) precio_lista_min,
               cast(round(median(lista)) as integer) precio_mediana, max(lista) precio_max,
               arg_min(struct_pack(c := id_comercio, b := id_bandera, s := id_sucursal, p := prov), efectivo) dmin,
               count(distinct (id_comercio, id_bandera)) n_comercios,
               count(distinct (id_comercio, id_bandera, id_sucursal)) n_sucursales,
               count(*) filter (where p1 is not null or p2 is not null) n_promos
          from pr group by ean
    """)
    db.execute(f"""
        copy (select ean, precio_min, precio_lista_min, precio_mediana, precio_max, dmin.c, dmin.b, dmin.s, dmin.p,
                     n_comercios, n_sucursales, n_promos from nac)
          to '{salida / 'stg_precios_nacional.csv'}' (format csv, header false)
    """)
    est["stg_precios_nacional"] = db.execute("select count(*) from nac").fetchone()[0]

    # ---- Cadena (bandera)
    log("Calculando precios por cadena…")
    db.execute("""
        create or replace table cad as
        with promos as (
          select id_comercio, id_bandera, ean, p1 p, l1 l from pr where p1 is not null
          union all select id_comercio, id_bandera, ean, p2, l2 from pr where p2 is not null
        ), pm as (
          select id_comercio, id_bandera, ean, min(p) promo_min, arg_min(l, p) leyenda from promos group by all
        )
        select a.ean, a.id_comercio, a.id_bandera, a.precio_min, a.precio_mediana, a.precio_max,
               pm.promo_min, pm.leyenda, a.n_sucursales
          from (select ean, id_comercio, id_bandera, min(lista) precio_min,
                       cast(round(median(lista)) as integer) precio_mediana, max(lista) precio_max,
                       count(*) n_sucursales
                  from pr group by all) a
          left join pm using (id_comercio, id_bandera, ean)
    """)
    n_cad = db.execute("select count(*) from cad").fetchone()[0]
    est["cadena_total"] = n_cad
    if n_cad > MAX_FILAS_CADENA:
        log(f"  Recorte de cadena: {n_cad:,} > {MAX_FILAS_CADENA:,}")
        db.execute(f"""
            create or replace table cad as
            select c.* from cad c join nac n using (ean)
            qualify row_number() over (order by n.n_sucursales desc, c.n_sucursales desc, c.ean) <= {MAX_FILAS_CADENA}
        """)
    db.execute(f"copy cad to '{salida / 'stg_precios_cadena.csv'}' (format csv, header false)")
    est["stg_precios_cadena"] = db.execute("select count(*) from cad").fetchone()[0]

    # ---- Detalle por sucursal (provincias elegidas, con tope de filas)
    log("Armando precios por sucursal…")
    detalle_sucs: set[tuple[str, str, str]] = set()
    if provincias_detalle:
        lista_prov = ", ".join(f"'{p}'" for p in provincias_detalle if re.fullmatch(r"AR-[A-Z]", p))
        filas = db.execute(f"""
            select id_comercio, id_bandera, id_sucursal, prov, any_value(lat), any_value(lng), count(*) n
              from pr where prov in ({lista_prov or "''"}) group by all
        """).fetchall()
        total = sum(f[6] for f in filas)
        est["detalle_candidatas"] = {"sucursales": len(filas), "precios": total}

        def distancia(f) -> float:
            centro = CENTROS_PROVINCIA.get(f[3])
            if not centro or f[4] is None or f[5] is None:
                return 9999.0
            return math.hypot(f[4] - centro[0], (f[5] - centro[1]) * math.cos(math.radians(centro[0])))

        acumulado = 0
        for f in sorted(filas, key=distancia):
            if acumulado + f[6] > MAX_FILAS_DETALLE:
                continue
            acumulado += f[6]
            detalle_sucs.add((f[0], f[1], f[2]))
        if total > MAX_FILAS_DETALLE:
            log(f"  Detalle recortado: {len(detalle_sucs)} de {len(filas)} sucursales ({acumulado:,} de {total:,} precios)")
    db.execute("create or replace table det (id_comercio varchar, id_bandera varchar, id_sucursal varchar)")
    if detalle_sucs:
        db.executemany("insert into det values (?, ?, ?)", [list(x) for x in detalle_sucs])
    db.execute(f"""
        copy (select p.ean, p.id_comercio, p.id_bandera, p.id_sucursal, p.lista, p.efectivo, p.p1, p.l1, p.p2, p.l2
                from pr p join det using (id_comercio, id_bandera, id_sucursal))
          to '{salida / 'stg_precios.csv'}' (format csv, header false)
    """)
    est["stg_precios"] = db.execute("select count(*) from pr join det using (id_comercio, id_bandera, id_sucursal)").fetchone()[0]
    est["sucursales_detalle"] = len(detalle_sucs)

    # ---- Historial (país y provincias con detalle)
    log("Armando historial…")
    lista_prov = ", ".join(f"'{p}'" for p in provincias_detalle if re.fullmatch(r"AR-[A-Z]", p)) or "''"
    db.execute(f"""
        copy (
          select ean, 'AR', precio_min, precio_mediana, precio_max from nac where n_sucursales >= {MIN_SUCURSALES_HISTORIAL}
          union all
          select ean, prov, min(efectivo), cast(round(median(lista)) as integer), max(lista)
            from pr where prov in ({lista_prov}) group by ean, prov having count(*) >= 2
        ) to '{salida / 'stg_historial.csv'}' (format csv, header false)
    """)
    est["stg_historial"] = sum(1 for _ in open(salida / "stg_historial.csv", encoding="utf-8"))

    # ---- Productos (nombre más usado entre comercios)
    log("Armando catálogo de productos…")
    prods = db.execute("""
        select ean, mode(trim(descripcion)) descripcion, mode(nullif(trim(marca), '')) marca,
               mode(cantidad) cantidad, mode(nullif(trim(unidad), '')) unidad
          from pr group by ean
    """).fetchall()
    with open(salida / "stg_productos.csv", "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        for ean, desc, marca, cant, unidad in prods:
            nombre = titulo(desc)
            if not nombre:
                continue
            marca_t = titulo(marca) if marca and sin_acentos(marca).lower() not in ("sin marca", "s/m", "generico", "-") else None
            pres, cantidad, u = presentacion(cant, unidad)
            w.writerow([ean, nombre[:300], (marca_t or "")[:120] or None, pres, cantidad, u])
    est["stg_productos"] = len(prods)

    # ---- Promociones usadas
    usadas = {r[0] for r in db.execute("select l1 from pr where l1 is not null union select l2 from pr where l2 is not null").fetchall()}
    with open(salida / "stg_promociones.csv", "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        for ley, tipo, minimo, cond in promos:
            if ley in usadas:
                w.writerow([ley, tipo, minimo, cond])
    est["stg_promociones"] = len(usadas)
    tipos = db.execute("select t1, count(*) from pr where p1 is not null group by 1 order by 2 desc").fetchall()
    est["promos_por_tipo"] = {t or "?": n for t, n in tipos}

    # ---- Comercios y sucursales presentes
    presentes = {tuple(r) for r in db.execute("select distinct id_comercio, id_bandera, id_sucursal from pr").fetchall()}
    with open(salida / "stg_comercios.csv", "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        for fila in filas_com.values():
            w.writerow(fila)
    with open(salida / "stg_sucursales.csv", "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        for clave, v in filas_suc.items():
            if clave in presentes:
                w.writerow(v["fila"] + [clave in detalle_sucs])
    est["stg_sucursales"] = len(presentes)
    db.close()
    return est


# ---------------------------------------------------------------------------
# Carga
# ---------------------------------------------------------------------------
TABLAS = [
    ("stg_comercios", "id_comercio, id_bandera, cuit, razon_social, nombre, url, tipo, actualizado"),
    ("stg_sucursales", "id_comercio, id_bandera, id_sucursal, nombre, tipo, direccion, barrio, codigo_postal, "
                       "localidad, provincia, lat, lng, horarios, observaciones, detalle"),
    ("stg_productos", "ean, nombre, marca, presentacion, cantidad, unidad"),
    ("stg_promociones", "leyenda, tipo, cantidad_minima, condicion"),
    ("stg_precios", "ean, id_comercio, id_bandera, id_sucursal, precio_lista, precio_efectivo, "
                    "precio_promo, leyenda1, precio_promo2, leyenda2"),
    ("stg_precios_cadena", "ean, id_comercio, id_bandera, precio_min, precio_mediana, precio_max, promo_min, leyenda, n_sucursales"),
    ("stg_precios_nacional", "ean, precio_min, precio_lista_min, precio_mediana, precio_max, id_comercio_min, "
                             "id_bandera_min, id_sucursal_min, provincia_min, n_comercios, n_sucursales, n_promos"),
    ("stg_historial", "ean, ambito, precio_min, precio_mediana, precio_max"),
]


def cargar(salida: Path, fecha: dt.date, provincias_detalle: list[str]) -> dict:
    con = conectar()
    con.autocommit = True
    with con.cursor() as cur:
        cur.execute("select ingesta.tamano_base_mb()")
        antes = float(cur.fetchone()[0])
        log(f"Tamaño de la base antes de cargar: {antes} MB")
        if antes > TAMANO_MAXIMO_MB:
            log("La base está cerca del límite del plan gratuito: se guarda igual, pero conviene revisar.")
        cur.execute("truncate " + ", ".join(f"ingesta.{t}" for t, _ in TABLAS))
        for tabla, columnas in TABLAS:
            ruta = salida / f"{tabla}.csv"
            t0 = time.time()
            with cur.copy(f"copy ingesta.{tabla} ({columnas}) from stdin with (format csv)") as cp:
                with open(ruta, "rb") as f:
                    while bloque := f.read(1 << 20):
                        cp.write(bloque)
            log(f"  {tabla}: {ruta.stat().st_size / 1e6:.1f} MB en {time.time() - t0:.0f} s")
        log("Aplicando snapshot (reemplazo atómico)…")
        t0 = time.time()
        cur.execute("select ingesta.aplicar_snapshot(%s::date, %s::text[])", (fecha, provincias_detalle))
        stats = cur.fetchone()[0]
        log(f"  Listo en {time.time() - t0:.0f} s: {json.dumps(stats, ensure_ascii=False)}")
        try:  # Gangas del día con los precios nuevos (y las ofertas online ya guardadas).
            cur.execute("select ingesta.calcular_gangas(current_date)")
            log(f"Gangas del día: {cur.fetchone()[0]}")
        except Exception as e:  # noqa: BLE001 — no frena la carga de precios
            log(f"No se pudieron calcular las gangas: {str(e).splitlines()[0][:160]}")
        cur.execute("select ingesta.tamano_base_mb()")
        despues = float(cur.fetchone()[0])
        log(f"Tamaño de la base después: {despues} MB")
    con.close()
    return {"aplicado": stats, "tamano_mb": despues}


def registrar_error(fecha: dt.date | None, mensaje: str) -> None:
    if not os.environ.get("PGPASSWORD"):
        return
    try:
        con = conectar()
        con.autocommit = True
        with con.cursor() as cur:
            cur.execute("select ingesta.registrar_error('sepa', %s, %s)", (fecha, mensaje[:2000]))
        con.close()
    except Exception as e:  # noqa: BLE001
        log(f"No se pudo registrar el error: {e}")


# ---------------------------------------------------------------------------
def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--forzar", action="store_true", help="Cargar aunque la fecha ya esté en la base")
    ap.add_argument("--fecha", help="Fecha a cargar (AAAA-MM-DD). Por defecto la más reciente")
    ap.add_argument("--archivo", help="Usar un ZIP local en vez de descargar")
    ap.add_argument("--sin-carga", action="store_true", help="Procesar sin cargar en la base")
    ap.add_argument("--trabajo", default="ingest/.work", help="Carpeta de trabajo")
    ap.add_argument("--provincias", help="Provincias con detalle por sucursal, ej. AR-X,AR-C")
    args = ap.parse_args()

    trabajo = Path(args.trabajo)
    if trabajo.exists():
        shutil.rmtree(trabajo)
    (trabajo / "tmp").mkdir(parents=True)
    fecha_pedida = dt.date.fromisoformat(args.fecha) if args.fecha else None
    fecha = fecha_pedida

    try:
        estado = {}
        try:
            estado = estado_backend()
        except Exception as e:  # noqa: BLE001
            log(f"No se pudo leer el estado del backend: {e}")
        provincias = [p.strip().upper() for p in (args.provincias or "").split(",") if p.strip()] \
            or [p for p in (estado.get("provincias_detalle") or []) if isinstance(p, str)] or ["AR-X"]
        log(f"Provincias con detalle por sucursal: {', '.join(provincias)}")

        if args.archivo:
            zip_path = Path(args.archivo)
            if not fecha:
                raise SystemExit("Con --archivo hay que indicar --fecha.")
        else:
            fecha, url, nombre = recurso_mas_reciente(fecha_pedida)
            log(f"Archivo elegido: {nombre} ({fecha})")
            cargada = estado.get("fecha_datos")
            if cargada and not args.forzar and not args.sin_carga and dt.date.fromisoformat(cargada[:10]) >= fecha:
                log(f"La base ya tiene datos del {cargada}: no hay nada nuevo.")
                resumen(f"Sin cambios: la base ya tiene datos del {cargada}.")
                return 0
            zip_path = trabajo / "sepa.zip"
            descargar(url, zip_path)

        carpeta = trabajo / "csv"
        n = descomprimir(zip_path, carpeta)
        log(f"Comercios en el archivo: {n}")
        if n == 0:
            raise SystemExit("El ZIP no trae archivos de comercios.")
        if not args.archivo:
            zip_path.unlink(missing_ok=True)

        t0 = time.time()
        est = procesar(carpeta, trabajo, provincias)
        shutil.rmtree(carpeta, ignore_errors=True)
        log(f"Procesado en {time.time() - t0:.0f} s")
        print(json.dumps(est, ensure_ascii=False, indent=2), flush=True)

        if est.get("stg_precios_nacional", 0) < 1000:
            raise SystemExit("Muy pocos productos en el archivo: no se carga para no pisar datos buenos.")

        md = [f"## Ingesta SEPA {fecha}", "", "| Dato | Cantidad |", "|---|---:|"]
        for k in ("comercios", "stg_sucursales", "sucursales_detalle", "stg_productos", "stg_precios",
                  "stg_precios_cadena", "stg_precios_nacional", "stg_historial", "stg_promociones"):
            md.append(f"| {k} | {est.get(k, 0):,} |")
        resumen("\n".join(md))

        if args.sin_carga:
            log("Modo --sin-carga: no se toca la base.")
            return 0
        res = cargar(trabajo / "salida", fecha, provincias)
        resumen(f"\nCarga aplicada. Base: {res['tamano_mb']} MB.\n\n```json\n{json.dumps(res['aplicado'], ensure_ascii=False, indent=1)}\n```")
        return 0
    except SystemExit as e:
        if e.code not in (0, None):
            log(f"ERROR: {e}")
            registrar_error(fecha, str(e))
            resumen(f"**Error:** {e}")
            return 1
        return 0
    except Exception as e:  # noqa: BLE001
        import traceback

        traceback.print_exc()
        registrar_error(fecha, f"{type(e).__name__}: {e}")
        resumen(f"**Error:** {type(e).__name__}: {e}")
        return 1


if __name__ == "__main__":
    sys.exit(main())
