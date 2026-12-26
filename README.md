# Radar de Precios AR

**Encontrá. Compará. Ahorrá.**

App gratuita para comparar precios de supermercados en Argentina con datos oficiales y verificables.
Muestra el precio en las sucursales cercanas (5 a 100 km) o el más bajo del país, arma la lista del súper y
calcula en qué comercio conviene comprar todo junto.

## Cómo instalarla

- **Android:** en la pestaña *Releases* del repo está la última versión. Bajá `RadarDePrecios-X.Y.Z.apk`
  desde el teléfono y abrilo (Android pide permitir "instalar apps desconocidas" la primera vez).
  Cada versión nueva se instala encima de la anterior, sin perder favoritos ni listas.
- **Google Play:** el archivo `.aab` de cada release es el que se sube a Play Console.
- **iPhone:** el workflow `ios` (manual) genera un `.ipa` sin firmar para instalar con AltStore o Sideloadly.

## De dónde salen los datos

| Fuente | Uso | Estado |
|---|---|---|
| [Precios Claros – Base SEPA](https://datos.produccion.gob.ar/dataset/sepa-precios) (CC BY 4.0) | Precios diarios por sucursal de ~30 cadenas | Activa, se carga todos los días |
| [API Georef](https://apis.datos.gob.ar/georef) | Buscar localidades a mano | Activa |
| [OpenStreetMap](https://www.openstreetmap.org/copyright) | Mapa de sucursales | Activa |
| [Open Food Facts](https://world.openfoodfacts.org) | Fotos de productos por código EAN | Activa (desde la app y en `imagenes.yml`) |
| Catálogos públicos VTEX de Carrefour, Día, Jumbo y ChangoMás | Fotos de productos por código EAN (con la tienda como fuente) | Activa: `imagenes.yml`, todas las noches |
| 41 tiendas online (VTEX, Magento, Shopify) | Fotos, precios, cuotas sin interés, medios de pago, promos y link directo | Activas: búsqueda desde el celular, lectura 3 veces por día (`feeds.yml`) y precio en vivo en la ficha |
| Mercado Libre (API oficial) | Precios online | Falta registrar la aplicación (OAuth) |
| Frávega, Novogar, Super Mami, Dafiti | Electro, súper y ropa | Rechazan consultas desde servidores: quedan como experimentales |
| Megatone, Musimundo, Coto Digital, La Anónima online, Parfumerie | — | Sin búsqueda pública estable para otras apps |

Las tiendas están en la tabla `tiendas` (rubro, plataforma, dominio): sumar una tienda VTEX, Magento o
Shopify es agregar una fila, sin actualizar la app. `tools/probar_tiendas.py` (workflow `tiendas-prueba`)
detecta la plataforma de una tienda y prueba su búsqueda pública antes de agregarla.

**Precios que siguen a la página de la tienda** (`ingest/tiendas.py`, migración
`20261226000100_seguir_precios_tiendas.sql`): en cada lectura, además de la muestra del día (más descuento,
más vendidos y búsquedas por rubro), se vuelve a pedir por SKU cada producto que ya estaba guardado
(hasta 600 por tienda, primero los que están en el catálogo de Precios Claros). Si la tienda cambió el precio
en su página, se actualiza; si dejó de venderlo, se saca. La ficha de un producto muestra el precio de cada
tienda online con ese código de barras y, al abrirla, lo vuelve a leer en vivo de la página de la tienda
("recién leído de la página"); si la tienda no responde, queda el guardado con su fecha y hora.
Prueba sin tocar la base: `python ingest/tiendas.py --prueba www.carrefour.com.ar` (o el workflow
`tiendas-prueba` con *seguimiento*).

**Gangas del día** (`ingesta.calcular_gangas`): el descuento real se mide contra el mejor precio de las
otras tiendas con el mismo código de barras o contra el precio anterior, y se usa la comparación más baja;
nunca contra el "antes" que anuncia la tienda. Se recalculan después de cada carga de precios.

**Categorías** (`categoria_reglas`): cada producto nuevo se clasifica con expresiones regulares sobre su
nombre normalizado; gana la regla de menor `prioridad`. Las reglas de prioridad 90 o más (migración
`20261211000100_categorias_mas_productos.sql`) cubren las abreviaturas de las cadenas ("Cel", "Lav", "Hg Rem")
y solo deciden cuando ninguna regla anterior coincide. Con ellas, el 68 % de los productos tiene categoría.

Nunca se inventan precios: lo que no tiene fuente queda marcado como pendiente. Cada precio muestra su
fuente y fecha, y los de referencia de cadena (sucursales sin precio propio) se identifican como tales.

## Arquitectura

```
GitHub Actions (cron)            Supabase (plan gratuito)                App Flutter
┌──────────────────────┐  OIDC   ┌───────────────────────────────┐ RPC   ┌───────────────┐
│ sepa-ingesta.yml     │───────▶ │ Edge Function `boveda`        │       │ Android / iOS │
│  ingest/sepa.py      │         │ PostgreSQL + RLS              │◀──────│ Riverpod      │
│  (DuckDB)            │──COPY──▶│  staging → aplicar_snapshot() │       │ OSM, escáner  │
└──────────────────────┘         └───────────────────────────────┘       └───────────────┘
```

- **Sin secretos en GitHub.** Cada workflow presenta su token OIDC a la Edge Function `boveda`, que verifica
  repo, rama y archivo del workflow. La ingesta recibe una contraseña nueva para el rol `sepa_ingestor` en cada
  corrida; la compilación de Android recibe la clave de firma (creada en la primera compilación).
- **Ingesta** (`ingest/sepa.py`): baja el archivo diario más reciente, se queda con productos con EAN válido,
  clasifica las promos (directa, 2x1/2da unidad, por cantidad, con medio de pago), descarta precios inverosímiles,
  corrige provincias que no coinciden con las coordenadas y calcula precio por sucursal (Córdoba), por cadena,
  nacional e historial. La carga es atómica: si algo falla, quedan los datos del día anterior.
- **Tamaño de la base:** ~190 MB de 500 MB. Los topes `MAX_FILAS_DETALLE` y `MAX_FILAS_CADENA` evitan pasarse.
  El historial se guarda 400 días (tabla `config`).

## Estructura

```
app/                      App Flutter (Android e iOS)
  lib/features/…          Pantallas
  test/                   Pruebas (incluye flujo completo con datos reales)
ingest/sepa.py            Ingesta diaria SEPA
supabase/migrations/      Esquema, seguridad (RLS), funciones, ingesta, semillas, bóveda, categorías
supabase/functions/boveda Edge Function de credenciales
.github/workflows/        sepa-ingesta (2 veces por día), android (en cada cambio de app/ en main), ios (manual),
                          pruebas (análisis y pruebas en cada rama y pull request), imagenes (fotos, todas las noches)
```

## Pendientes que necesitan una decisión o una cuenta

1. **Inicio de sesión por email (opcional):** en Supabase › Authentication › URL Configuration agregar
   `ar.com.radardeprecios.app://login-callback`, y en la plantilla *Magic Link* incluir `{{ .Token }}` para que
   llegue el código. Sin esto la app funciona igual: todo se guarda en el teléfono.
2. **Alertas en el servidor y notificaciones push:** habilitar *Anonymous sign-ins* en Supabase y crear un
   proyecto de Firebase (Cloud Messaging); sus datos van en `app/env/prod.json` (ver `app/env/example.json`).
   Mientras tanto, las alertas se revisan cada vez que se abre la app.
3. **Mercado Libre y tiendas de electro:** registrar la app en Mercado Libre Developers y conseguir feeds autorizados.
4. **Google Play:** cuenta de desarrollador, ficha de la tienda, política de privacidad y subir el `.aab`.
5. **Más provincias con precio por sucursal:** agregar códigos en `config.provincias_detalle` (ej. `["AR-X","AR-C"]`),
   cuidando el tamaño de la base.

## Desarrollo

```bash
cd app
flutter pub get
flutter analyze && flutter test
flutter run --dart-define-from-file=env/prod.json
```

Ingesta local sin tocar la base: `python ingest/sepa.py --archivo sepa.zip --fecha AAAA-MM-DD --sin-carga`.
