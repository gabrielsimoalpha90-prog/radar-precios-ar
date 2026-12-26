import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

/// Rubros en los que se agrupan tiendas y gangas.
enum Rubro {
  supermercado('supermercado', 'Supermercado'),
  ropa('ropa', 'Ropa'),
  cosmetica('cosmetica', 'Cosmética'),
  perfumes('perfumes', 'Perfumes'),
  tecnologia('tecnologia', 'Tecnología'),
  hogar('hogar', 'Hogar');

  const Rubro(this.id, this.nombre);
  final String id;
  final String nombre;

  static Rubro? desde(String? id) {
    for (final r in values) {
      if (r.id == id) return r;
    }
    return null;
  }
}

/// Tienda online registrada en el servidor (tabla `tiendas`). Sumar una tienda VTEX,
/// Magento o Shopify es agregar una fila: la app no necesita actualizarse.
class Tienda {
  const Tienda({
    required this.id,
    required this.nombre,
    required this.rubros,
    required this.plataforma,
    required this.dominio,
    this.activa = true,
    this.experimental = false,
    this.orden = 100,
    this.nota,
  });

  factory Tienda.fromJson(Map<String, dynamic> j) => Tienda(
    id: leerTexto(j['id']) ?? '',
    nombre: leerTexto(j['nombre']) ?? '',
    rubros: (j['rubros'] is List ? (j['rubros'] as List) : const [])
        .map((e) => Rubro.desde(e?.toString()))
        .whereType<Rubro>()
        .toList(),
    plataforma: leerTexto(j['plataforma']) ?? 'sin_api',
    dominio: leerTexto(j['dominio']) ?? '',
    activa: leerBool(j['activa'], porDefecto: true),
    experimental: leerBool(j['experimental']),
    orden: leerInt(j['orden']) ?? 100,
    nota: leerTexto(j['nota']),
  );

  final String id;
  final String nombre;
  final List<Rubro> rubros;
  final String plataforma;
  final String dominio;
  final bool activa;
  final bool experimental;
  final int orden;
  final String? nota;

  /// Plataformas con una búsqueda pública que la app sabe leer.
  bool get consultable => const {'vtex', 'vtex_is', 'magento', 'shopify'}.contains(plataforma);

  /// Página de búsqueda de la tienda (para abrir en el navegador).
  Uri urlBusqueda(String texto) {
    final q = Uri.encodeQueryComponent(texto);
    switch (plataforma) {
      case 'magento':
        return Uri.parse('https://$dominio/catalogsearch/result/?q=$q');
      case 'shopify':
        return Uri.parse('https://$dominio/search?q=$q&type=product');
      default:
        return Uri.parse('https://$dominio/${Uri.encodeComponent(texto)}?_q=$q&map=ft');
    }
  }
}

/// Lista inicial: se usa si todavía no se pudo leer la tabla del servidor.
const tiendasIniciales = <Tienda>[
  Tienda(
    id: 'carrefour',
    nombre: 'Carrefour',
    rubros: [Rubro.supermercado, Rubro.tecnologia, Rubro.hogar, Rubro.ropa],
    plataforma: 'vtex',
    dominio: 'www.carrefour.com.ar',
    orden: 10,
  ),
  Tienda(
    id: 'disco',
    nombre: 'Disco',
    rubros: [Rubro.supermercado],
    plataforma: 'vtex',
    dominio: 'www.disco.com.ar',
    orden: 11,
  ),
  Tienda(
    id: 'jumbo',
    nombre: 'Jumbo',
    rubros: [Rubro.supermercado, Rubro.hogar],
    plataforma: 'vtex',
    dominio: 'www.jumbo.com.ar',
    orden: 12,
  ),
  Tienda(
    id: 'vea',
    nombre: 'Vea',
    rubros: [Rubro.supermercado],
    plataforma: 'vtex',
    dominio: 'www.vea.com.ar',
    orden: 13,
  ),
  Tienda(
    id: 'dia',
    nombre: 'Día',
    rubros: [Rubro.supermercado],
    plataforma: 'vtex',
    dominio: 'diaonline.supermercadosdia.com.ar',
    orden: 14,
  ),
  Tienda(
    id: 'changomas',
    nombre: 'ChangoMás',
    rubros: [Rubro.supermercado, Rubro.tecnologia, Rubro.hogar, Rubro.ropa],
    plataforma: 'vtex',
    dominio: 'www.masonline.com.ar',
    orden: 15,
  ),
  Tienda(
    id: 'cordiez',
    nombre: 'Cordiez',
    rubros: [Rubro.supermercado],
    plataforma: 'vtex',
    dominio: 'www.cordiez.com.ar',
    orden: 16,
  ),
  Tienda(
    id: 'toledo',
    nombre: 'Toledo',
    rubros: [Rubro.supermercado],
    plataforma: 'vtex',
    dominio: 'www.toledodigital.com.ar',
    orden: 17,
  ),
  Tienda(
    id: 'josimar',
    nombre: 'Josimar',
    rubros: [Rubro.supermercado],
    plataforma: 'vtex',
    dominio: 'www.josimar.com.ar',
    orden: 18,
  ),
  Tienda(
    id: 'maxiconsumo',
    nombre: 'Maxiconsumo',
    rubros: [Rubro.supermercado],
    plataforma: 'magento',
    dominio: 'www.maxiconsumo.com',
    orden: 19,
    nota: 'Mayorista: algunos precios son por bulto.',
  ),
  Tienda(
    id: 'cetrogar',
    nombre: 'Cetrogar',
    rubros: [Rubro.tecnologia, Rubro.hogar],
    plataforma: 'vtex',
    dominio: 'www.cetrogar.com.ar',
    orden: 30,
  ),
  Tienda(
    id: 'naldo',
    nombre: 'Naldo',
    rubros: [Rubro.tecnologia, Rubro.hogar],
    plataforma: 'vtex_is',
    dominio: 'www.naldo.com.ar',
    orden: 31,
  ),
  Tienda(
    id: 'oncity',
    nombre: 'On City',
    rubros: [Rubro.tecnologia, Rubro.hogar],
    plataforma: 'vtex',
    dominio: 'www.oncity.com',
    orden: 32,
  ),
  Tienda(
    id: 'pardo',
    nombre: 'Pardo',
    rubros: [Rubro.tecnologia, Rubro.hogar],
    plataforma: 'vtex',
    dominio: 'www.pardo.com.ar',
    orden: 33,
  ),
  Tienda(
    id: 'castillo',
    nombre: 'Castillo',
    rubros: [Rubro.tecnologia, Rubro.hogar],
    plataforma: 'vtex',
    dominio: 'www.castillo.com.ar',
    orden: 34,
  ),
  Tienda(
    id: 'saturno',
    nombre: 'Saturno Hogar',
    rubros: [Rubro.tecnologia, Rubro.hogar],
    plataforma: 'vtex',
    dominio: 'www.saturnohogar.com.ar',
    orden: 35,
  ),
  Tienda(
    id: 'bringeri',
    nombre: 'Bringeri',
    rubros: [Rubro.tecnologia, Rubro.hogar],
    plataforma: 'vtex',
    dominio: 'www.bringeri.com.ar',
    orden: 36,
  ),
  Tienda(
    id: 'authogar',
    nombre: 'Authogar',
    rubros: [Rubro.tecnologia, Rubro.hogar],
    plataforma: 'vtex',
    dominio: 'www.authogar.com',
    orden: 37,
  ),
  Tienda(
    id: 'rodo',
    nombre: 'Rodó',
    rubros: [Rubro.tecnologia, Rubro.hogar],
    plataforma: 'magento',
    dominio: 'www.rodo.com.ar',
    orden: 38,
  ),
  Tienda(
    id: 'barbieri',
    nombre: 'Oscar Barbieri',
    rubros: [Rubro.tecnologia, Rubro.hogar],
    plataforma: 'magento',
    dominio: 'www.oscarbarbieri.com',
    orden: 39,
  ),
  Tienda(
    id: 'tiomusa',
    nombre: 'Tío Musa',
    rubros: [Rubro.tecnologia, Rubro.hogar],
    plataforma: 'shopify',
    dominio: 'www.tiomusa.com.ar',
    orden: 40,
  ),
  Tienda(
    id: 'electrolux',
    nombre: 'Electrolux',
    rubros: [Rubro.hogar],
    plataforma: 'vtex',
    dominio: 'www.tienda.electrolux.com.ar',
    orden: 41,
  ),
  Tienda(id: 'easy', nombre: 'Easy', rubros: [Rubro.hogar], plataforma: 'vtex', dominio: 'www.easy.com.ar', orden: 42),
  Tienda(
    id: 'blaisten',
    nombre: 'Blaisten',
    rubros: [Rubro.hogar],
    plataforma: 'vtex',
    dominio: 'www.blaisten.com.ar',
    orden: 43,
  ),
  Tienda(
    id: 'fava',
    nombre: 'Fava',
    rubros: [Rubro.tecnologia, Rubro.hogar],
    plataforma: 'magento',
    dominio: 'www.fava.com.ar',
    orden: 44,
  ),
  Tienda(id: 'dash', nombre: 'Dash', rubros: [Rubro.ropa], plataforma: 'vtex', dominio: 'www.dash.com.ar', orden: 50),
  Tienda(
    id: 'sportline',
    nombre: 'Sportline',
    rubros: [Rubro.ropa],
    plataforma: 'vtex',
    dominio: 'www.sportline.com.ar',
    orden: 51,
  ),
  Tienda(
    id: 'street47',
    nombre: '47 Street',
    rubros: [Rubro.ropa],
    plataforma: 'vtex_is',
    dominio: 'www.47street.com.ar',
    orden: 52,
  ),
  Tienda(id: 'mimo', nombre: 'Mimo', rubros: [Rubro.ropa], plataforma: 'vtex', dominio: 'www.mimo.com.ar', orden: 53),
  Tienda(
    id: 'topper',
    nombre: 'Topper',
    rubros: [Rubro.ropa],
    plataforma: 'vtex',
    dominio: 'www.topper.com.ar',
    orden: 54,
  ),
  Tienda(
    id: 'farmacity',
    nombre: 'Farmacity',
    rubros: [Rubro.cosmetica, Rubro.perfumes],
    plataforma: 'vtex',
    dominio: 'www.farmacity.com',
    orden: 60,
  ),
  Tienda(
    id: 'simplicity',
    nombre: 'Simplicity',
    rubros: [Rubro.cosmetica, Rubro.perfumes],
    plataforma: 'vtex_is',
    dominio: 'www.simplicity.com.ar',
    orden: 61,
  ),
  Tienda(
    id: 'farmaonline',
    nombre: 'Farmaonline',
    rubros: [Rubro.cosmetica, Rubro.perfumes],
    plataforma: 'vtex_is',
    dominio: 'www.farmaonline.com',
    orden: 62,
  ),
  Tienda(
    id: 'delpueblo',
    nombre: 'Farmacias del Pueblo',
    rubros: [Rubro.cosmetica, Rubro.perfumes],
    plataforma: 'vtex',
    dominio: 'www.farmaciasdelpueblo.com.ar',
    orden: 63,
  ),
  Tienda(
    id: 'farmaplus',
    nombre: 'Farmaplus',
    rubros: [Rubro.cosmetica, Rubro.perfumes],
    plataforma: 'vtex',
    dominio: 'www.farmaplus.com.ar',
    orden: 64,
  ),
  Tienda(
    id: 'juleriaque',
    nombre: 'Juleriaque',
    rubros: [Rubro.perfumes, Rubro.cosmetica],
    plataforma: 'vtex',
    dominio: 'www.juleriaque.com.ar',
    orden: 70,
  ),
  Tienda(
    id: 'rouge',
    nombre: 'Perfumerías Rouge',
    rubros: [Rubro.perfumes, Rubro.cosmetica],
    plataforma: 'vtex',
    dominio: 'www.perfumeriasrouge.com',
    orden: 71,
  ),
  Tienda(
    id: 'beauty24',
    nombre: 'Beauty24',
    rubros: [Rubro.perfumes, Rubro.cosmetica],
    plataforma: 'vtex',
    dominio: 'www.beauty24.com.ar',
    orden: 72,
  ),
  Tienda(
    id: 'pigmento',
    nombre: 'Pigmento',
    rubros: [Rubro.perfumes, Rubro.cosmetica],
    plataforma: 'vtex',
    dominio: 'www.perfumeriaspigmento.com.ar',
    orden: 73,
  ),
  Tienda(
    id: 'lafranco',
    nombre: 'La Franco',
    rubros: [Rubro.perfumes, Rubro.cosmetica],
    plataforma: 'vtex',
    dominio: 'www.lafranco.com.ar',
    orden: 74,
  ),
  Tienda(
    id: 'getthelook',
    nombre: 'Get The Look',
    rubros: [Rubro.perfumes, Rubro.cosmetica],
    plataforma: 'vtex',
    dominio: 'www.getthelook.com.ar',
    orden: 75,
  ),
];

/// Un producto encontrado en una tienda online. Los precios van en centavos.
class OfertaTienda {
  const OfertaTienda({
    required this.tienda,
    required this.sku,
    required this.nombre,
    required this.url,
    required this.precio,
    this.ean,
    this.marca,
    this.imagenUrl,
    this.precioLista,
    this.cuotasSinInteres,
    this.tarjetasCuotas = const [],
    this.medios = const [],
    this.descuentos = const [],
  });

  final Tienda tienda;
  final String sku;
  final String nombre;
  final String url;
  final int precio;
  final String? ean;
  final String? marca;
  final String? imagenUrl;
  final int? precioLista;
  final int? cuotasSinInteres;
  final List<String> tarjetasCuotas;
  final List<String> medios;
  final List<String> descuentos;

  String get clave => '${tienda.id}:$sku';

  /// Descuento que anuncia la tienda (contra su propio "antes").
  int? get descuentoTienda {
    final l = precioLista;
    if (l == null || l <= precio) return null;
    final d = ((l - precio) * 100 / l).round();
    return d >= 3 ? d : null;
  }

  bool get conCuotasSinInteres => (cuotasSinInteres ?? 0) >= 2;
  bool get conDescuento => descuentoTienda != null || descuentos.isNotEmpty;

  Map<String, dynamic> toJson() => {
    'tienda': tienda.id,
    'sku': sku,
    'nombre': nombre,
    'url': url,
    'precio': precio,
    'ean': ean,
    'marca': marca,
    'imagen_url': imagenUrl,
    'precio_lista': precioLista,
    'cuotas_sin_interes': cuotasSinInteres,
    'tarjetas_csi': tarjetasCuotas,
    'medios': medios,
    'descuentos': descuentos,
  };
}

/// Normaliza el nombre de un medio de pago de la tienda ("Modo Payment" → "MODO").
String? normalizarMedio(String? nombre) {
  if (nombre == null || nombre.trim().isEmpty) return null;
  final n = nombre.toLowerCase();
  const reglas = <(String, String)>[
    (r'mercado ?pago|mercado ?cr[eé]dito', 'Mercado Pago'),
    (r'\bmodo\b', 'MODO'),
    (r'cuenta ?dni', 'Cuenta DNI'),
    (r'transferencia|dep[oó]sito', 'Transferencia'),
    (r'efectivo|pago ?f[aá]cil|rapipago|\bcash\b', 'Efectivo'),
    (r'maestro|debit|d[eé]bito|electron', 'Débito'),
    (r'gocuotas', 'GOcuotas'),
    (r'naranja', 'Naranja X'),
    (r'american|amex', 'American Express'),
    (r'master', 'Mastercard'),
    (r'visa', 'Visa'),
    (r'cabal', 'Cabal'),
    (r'diners', 'Diners'),
    (r'cencosud', 'Tarjeta Cencosud'),
    (r'carrefour', 'Tarjeta Carrefour'),
    (r'argencard', 'Argencard'),
    (r'nativa', 'Nativa'),
    (r'shopping', 'Tarjeta Shopping'),
    (r'ual[aá]', 'Ualá'),
  ];
  for (final (rx, canon) in reglas) {
    if (RegExp(rx).hasMatch(n)) return canon;
  }
  final limpio = nombre.replaceAll(RegExp(r'\s+'), ' ').trim();
  return limpio.length > 30 ? limpio.substring(0, 30) : limpio;
}

/// Orden de presentación: efectivo y débito primero, después tarjetas y billeteras.
int ordenMedio(String m) {
  const orden = [
    'Efectivo',
    'Débito',
    'Transferencia',
    'Mercado Pago',
    'MODO',
    'Cuenta DNI',
    'Visa',
    'Mastercard',
    'American Express',
    'Naranja X',
    'Cabal',
  ];
  final i = orden.indexOf(m);
  return i < 0 ? 50 : i;
}

String? _ean(Object? v) {
  final d = (v?.toString() ?? '').replaceAll(RegExp(r'\D'), '');
  if (d.length < 8 || d.length > 14 || RegExp(r'^0+$').hasMatch(d)) return null;
  return d;
}

int? _centavos(Object? v) {
  final d = v is num ? v.toDouble() : double.tryParse(v?.toString() ?? '');
  if (d == null || d <= 0 || d.isNaN || d.isInfinite) return null;
  return (d * 100).round();
}

/// Foto más chica (500 px) en las tiendas VTEX: carga más rápido con datos móviles.
String? imagenChica(String? url) {
  if (url == null || !url.startsWith('https://')) return null;
  return url.replaceFirstMapped(RegExp(r'/arquivos/ids/(\d+)(?:-\d+-\d+)?/'), (m) => '/arquivos/ids/${m[1]}-500-500/');
}

List<String> _teasers(Map<String, dynamic> of) {
  final out = <String>[];
  for (final k in const ['Teasers', 'PromotionTeasers', 'teasers']) {
    final lista = of[k];
    if (lista is! List) continue;
    for (final t in lista) {
      if (t is! Map) continue;
      final n = (t['Name'] ?? t['name'] ?? t['<Name>k__BackingField'])
          ?.toString()
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (n != null && n.length >= 3 && n.length <= 90 && !out.contains(n)) out.add(n);
    }
  }
  return out.take(4).toList();
}

/// Lee un producto de VTEX (catálogo o Intelligent Search). Toma el primer SKU con stock o,
/// con [sku], solo ese SKU (al volver a consultar un producto guardado: otro talle o color
/// del mismo producto puede tener otro precio).
OfertaTienda? ofertaVtex(Tienda t, Map<String, dynamic> p, {String? sku}) {
  var link = leerTexto(p['link']) ?? '';
  if (link.startsWith('/')) link = 'https://${t.dominio}$link';
  if (!link.startsWith('https://')) {
    final lt = leerTexto(p['linkText']);
    if (lt == null) return null;
    link = 'https://${t.dominio}/$lt/p';
  }
  final todos = leerListaMapas(p['items']);
  final items = sku == null ? todos.take(3) : todos.where((it) => leerTexto(it['itemId']) == sku);
  for (final it in items) {
    final sellers = leerListaMapas(it['sellers']);
    Map<String, dynamic>? of;
    for (final s in sellers) {
      final o = leerMapa(s['commertialOffer']);
      if ((leerDouble(o['AvailableQuantity']) ?? 0) > 0) {
        of = o;
        break;
      }
    }
    if (of == null) continue;
    final precio = _centavos(of['Price']);
    if (precio == null) continue;
    final l1 = _centavos(of['ListPrice']) ?? 0;
    final l2 = _centavos(of['PriceWithoutDiscount']) ?? 0;
    var lista = l1 > l2 ? l1 : l2;
    if (lista > precio * 3) lista = 0; // "antes" de relleno de algunas tiendas: no se muestra
    final cuotas = leerListaMapas(of['Installments']);
    final sinInteres = cuotas.where(
      (c) => leerDouble(c['InterestRate']) == 0 && (leerInt(c['NumberOfInstallments']) ?? 1) > 1,
    );
    int? maxCsi;
    for (final c in sinInteres) {
      final n = leerInt(c['NumberOfInstallments'])!;
      if (maxCsi == null || n > maxCsi) maxCsi = n;
    }
    final tarjetas = {
      for (final c in sinInteres)
        if (leerInt(c['NumberOfInstallments']) == maxCsi) normalizarMedio(leerTexto(c['PaymentSystemName'])),
    }.whereType<String>().toList()..sort((a, b) => ordenMedio(a).compareTo(ordenMedio(b)));
    final medios = {
      for (final c in cuotas) normalizarMedio(leerTexto(c['PaymentSystemName'])),
    }.whereType<String>().toList()..sort((a, b) => ordenMedio(a).compareTo(ordenMedio(b)));
    final imgs = leerListaMapas(it['images']);
    final nombre = (leerTexto(p['productName']) ?? leerTexto(it['nameComplete']) ?? leerTexto(it['name']) ?? '').trim();
    if (nombre.isEmpty) return null;
    return OfertaTienda(
      tienda: t,
      sku: leerTexto(it['itemId']) ?? leerTexto(p['productId']) ?? link,
      nombre: nombre,
      url: link,
      precio: precio,
      ean: _ean(it['ean']),
      marca: leerTexto(p['brand']),
      imagenUrl: imgs.isEmpty ? null : imagenChica(leerTexto(imgs.first['imageUrl'])),
      precioLista: lista > precio ? lista : null,
      cuotasSinInteres: maxCsi,
      tarjetasCuotas: tarjetas,
      medios: medios,
      descuentos: _teasers(of),
    );
  }
  return null;
}

OfertaTienda? ofertaMagento(Tienda t, Map<String, dynamic> it) {
  final pr = leerMapa(leerMapa(it['price_range'])['minimum_price']);
  final precio = _centavos(leerMapa(pr['final_price'])['value']);
  final lista = _centavos(leerMapa(pr['regular_price'])['value']);
  final key = leerTexto(it['url_key']);
  if (precio == null || key == null) return null;
  final img = leerTexto(leerMapa(it['small_image'])['url']);
  return OfertaTienda(
    tienda: t,
    sku: leerTexto(it['sku']) ?? key,
    nombre: (leerTexto(it['name']) ?? '').replaceAll('&quot;', '"').trim(),
    url: 'https://${t.dominio}/$key${leerTexto(it['url_suffix']) ?? '.html'}',
    precio: precio,
    imagenUrl: img != null && img.startsWith('https://') && !img.contains('placeholder') ? img : null,
    precioLista: lista != null && lista > precio ? lista : null,
  );
}

OfertaTienda? ofertaShopify(Tienda t, Map<String, dynamic> p) {
  final precio = _centavos(p['price']);
  final lista = _centavos(p['compare_at_price_max']);
  final url = leerTexto(p['url']) ?? '';
  if (precio == null || url.isEmpty || p['available'] == false) return null;
  final img = leerTexto(p['image']);
  return OfertaTienda(
    tienda: t,
    sku: leerTexto(p['id']) ?? url,
    nombre: (leerTexto(p['title']) ?? '').trim(),
    url: url.startsWith('/') ? 'https://${t.dominio}${url.split('?').first}' : url,
    precio: precio,
    marca: leerTexto(p['vendor']),
    imagenUrl: img != null && img.startsWith('https://') ? img : null,
    precioLista: lista != null && lista > precio ? lista : null,
  );
}

/// Página de un producto de Shopify en JSON (`/products/<handle>.js`): los precios ya vienen en centavos.
OfertaTienda? ofertaShopifyProducto(Tienda t, Map<String, dynamic> p, String handle) {
  final precio = leerInt(p['price']);
  final lista = leerInt(p['compare_at_price']);
  if (precio == null || precio <= 0 || p['available'] == false) return null;
  var img = leerTexto(p['featured_image']);
  if (img != null && img.startsWith('//')) img = 'https:$img';
  return OfertaTienda(
    tienda: t,
    sku: leerTexto(p['id']) ?? handle,
    nombre: (leerTexto(p['title']) ?? '').trim(),
    url: 'https://${t.dominio}/products/$handle',
    precio: precio,
    marca: leerTexto(p['vendor']),
    imagenUrl: img != null && img.startsWith('https://') ? img : null,
    precioLista: lista != null && lista > precio && lista <= precio * 3 ? lista : null,
  );
}

/// Estado de una búsqueda en varias tiendas a la vez: se actualiza a medida que responden.
class ProgresoTiendas {
  const ProgresoTiendas({
    required this.resultados,
    required this.pendientes,
    required this.fallidas,
    required this.total,
  });

  final List<OfertaTienda> resultados;
  final Set<String> pendientes;
  final Map<String, String> fallidas;
  final int total;

  bool get terminado => pendientes.isEmpty;
}

/// Consulta las búsquedas públicas de cada tienda desde el celular. Cada tienda tiene su propio
/// límite de tiempo: si una falla o tarda, las demás siguen apareciendo.
class _CacheTienda {
  const _CacheTienda(this.resultados, this.expira);
  final List<OfertaTienda> resultados;
  final DateTime expira;
  bool get vigente => DateTime.now().isBefore(expira);
}

class ConectorTiendas {
  ConectorTiendas({http.Client? cliente, this.tiempoPorTienda = const Duration(seconds: 6)})
    : _http = cliente ?? http.Client();

  final http.Client _http;
  final Duration tiempoPorTienda;
  final Map<String, _CacheTienda> _cache = {};
  static const _ttlCache = Duration(minutes: 5);

  static const _ua =
      'Mozilla/5.0 (Linux; Android 14; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) '
      'Chrome/131.0 Mobile Safari/537.36 RadarDePreciosAR/1.2';
  static const _headers = {
    'User-Agent': _ua,
    'Accept': 'application/json',
    'Accept-Language': 'es-AR,es;q=0.9',
    'Accept-Encoding': 'gzip',
  };

  void limpiarCache() => _cache.clear();

  Future<Object?> _json(Uri uri, {String? body}) async {
    final res = body == null
        ? await _http.get(uri, headers: _headers)
        : await _http.post(uri, headers: {..._headers, 'Content-Type': 'application/json'}, body: body);
    if (res.statusCode == 403 || res.statusCode == 429) throw const TiendaNoDisponible('no acepta consultas ahora');
    if (res.statusCode != 200 && res.statusCode != 206) throw TiendaNoDisponible('respondió ${res.statusCode}');
    return jsonDecode(utf8.decode(res.bodyBytes));
  }

  /// Busca en una tienda (con caché en memoria de 5 minutos). Devuelve hasta [limite] productos.
  Future<List<OfertaTienda>> buscar(Tienda t, String texto, {int limite = 12}) async {
    final q = texto.trim();
    if (q.isEmpty || !t.consultable) return const [];
    final n = limite.clamp(1, 50);
    final clave = '${t.id}|${q.toLowerCase()}|$n';
    final hit = _cache[clave];
    if (hit != null && hit.vigente) return hit.resultados;
    final lista = await _buscarSinCache(t, q, n);
    if (_cache.length > 200) _cache.clear();
    _cache[clave] = _CacheTienda(lista, DateTime.now().add(_ttlCache));
    return lista;
  }

  Future<List<OfertaTienda>> _buscarSinCache(Tienda t, String q, int n) async {
    switch (t.plataforma) {
      case 'vtex':
        final j = await _json(
          Uri.parse(
            'https://${t.dominio}/api/catalog_system/pub/products/search'
            '?ft=${Uri.encodeQueryComponent(q)}&_from=0&_to=${n - 1}',
          ),
        );
        return (j is List ? j : const [])
            .whereType<Map>()
            .map((p) => ofertaVtex(t, Map<String, dynamic>.from(p)))
            .whereType<OfertaTienda>()
            .toList();
      case 'vtex_is':
        final j = await _json(
          Uri.parse(
            'https://${t.dominio}/api/io/_v/api/intelligent-search/product_search/'
            'trade-policy/1?query=${Uri.encodeQueryComponent(q)}&count=$n&page=1&locale=es-AR',
          ),
        );
        return leerListaMapas(leerMapa(j)['products']).map((p) => ofertaVtex(t, p)).whereType<OfertaTienda>().toList();
      case 'magento':
        const gql =
            r'query($q:String!,$n:Int!){products(search:$q,pageSize:$n){items{name sku url_key url_suffix '
            r'small_image{url} price_range{minimum_price{regular_price{value} final_price{value}}}}}}';
        final j = await _json(
          Uri.parse('https://${t.dominio}/graphql'),
          body: jsonEncode({
            'query': gql,
            'variables': {'q': q, 'n': n},
          }),
        );
        final items = leerListaMapas(leerMapa(leerMapa(leerMapa(j)['data'])['products'])['items']);
        return items.map((it) => ofertaMagento(t, it)).whereType<OfertaTienda>().toList();
      case 'shopify':
        final j = await _json(
          Uri.parse(
            'https://${t.dominio}/search/suggest.json'
            '?q=${Uri.encodeQueryComponent(q)}&resources[type]=product&resources[limit]=${n.clamp(1, 10)}',
          ),
        );
        final prods = leerListaMapas(leerMapa(leerMapa(leerMapa(j)['resources'])['results'])['products']);
        return prods.map((p) => ofertaShopify(t, p)).whereType<OfertaTienda>().toList();
    }
    return const [];
  }

  /// Precio de hoy de un producto ya visto, leído de la página de la tienda por su código (SKU).
  /// Si la tienda no permite consultarlo directo, lo busca por código de barras o nombre.
  Future<OfertaTienda?> consultarProducto(
    Tienda t, {
    required String sku,
    String? ean,
    required String nombre,
    String? url,
  }) async {
    final directo = await _consultarDirecto(t, sku: sku, url: url);
    if (directo != null) return directo;
    final candidatos = await buscar(t, ean ?? nombre, limite: 20);
    for (final o in candidatos) {
      if (o.sku == sku) return o;
    }
    if (ean != null) {
      for (final o in candidatos) {
        if (o.ean == ean) return o;
      }
    }
    return null;
  }

  Future<OfertaTienda?> _consultarDirecto(Tienda t, {required String sku, String? url}) async {
    try {
      switch (t.plataforma) {
        case 'vtex':
        case 'vtex_is':
          // El catálogo público de VTEX es el mismo con o sin Intelligent Search.
          final j = await _json(
            Uri.parse(
              'https://${t.dominio}/api/catalog_system/pub/products/search'
              '?fq=skuId:${Uri.encodeQueryComponent(sku)}',
            ),
          );
          for (final p in (j is List ? j : const []).whereType<Map>()) {
            final o = ofertaVtex(t, Map<String, dynamic>.from(p), sku: sku);
            if (o != null) return o;
          }
        case 'magento':
          const gql =
              r'query($s:String){products(filter:{sku:{eq:$s}},pageSize:1){items{name sku url_key url_suffix '
              r'small_image{url} price_range{minimum_price{regular_price{value} final_price{value}}}}}}';
          final j = await _json(
            Uri.parse('https://${t.dominio}/graphql'),
            body: jsonEncode({
              'query': gql,
              'variables': {'s': sku},
            }),
          );
          final items = leerListaMapas(leerMapa(leerMapa(leerMapa(j)['data'])['products'])['items']);
          for (final it in items) {
            final o = ofertaMagento(t, it);
            if (o != null && o.sku == sku) return o;
          }
        case 'shopify':
          final handle = RegExp(r'/products/([^/?#]+)').firstMatch(url ?? '')?.group(1);
          if (handle == null) return null;
          final j = leerMapa(await _json(Uri.parse('https://${t.dominio}/products/$handle.js')));
          if (leerTexto(j['id']) != sku) return null;
          return ofertaShopifyProducto(t, j, handle);
      }
    } catch (_) {
      // La consulta directa falló o la tienda no la permite: se intenta por búsqueda.
    }
    return null;
  }

  /// Busca en todas las tiendas con concurrencia controlada (hasta 8 en paralelo) y
  /// emisiones agrupadas para evitar saltos bruscos de pantalla.
  Stream<ProgresoTiendas> buscarEnTodas(List<Tienda> tiendas, String texto, {int porTienda = 8, int concurrencia = 8}) {
    final control = StreamController<ProgresoTiendas>();
    final consultables = tiendas.where((t) => t.consultable).toList();
    final resultados = <OfertaTienda>[];
    final pendientes = {for (final t in consultables) t.id};
    final fallidas = <String, String>{};
    Timer? lote;
    var cancelado = false;

    void emitirAhora() {
      lote?.cancel();
      lote = null;
      if (control.isClosed || cancelado) return;
      control.add(
        ProgresoTiendas(
          resultados: List.unmodifiable(resultados),
          pendientes: Set.unmodifiable(pendientes),
          fallidas: Map.unmodifiable(fallidas),
          total: consultables.length,
        ),
      );
      if (pendientes.isEmpty) control.close();
    }

    void programarEmision() {
      if (pendientes.isEmpty) {
        emitirAhora();
        return;
      }
      lote ??= Timer(const Duration(milliseconds: 120), emitirAhora);
    }

    control.onCancel = () {
      cancelado = true;
      lote?.cancel();
    };

    control.onListen = () {
      emitirAhora();
      if (consultables.isEmpty) return;
      var cursor = 0;
      final workers = concurrencia.clamp(1, consultables.length);
      Future<void> worker() async {
        while (!cancelado && cursor < consultables.length) {
          final t = consultables[cursor++];
          try {
            final r = await buscar(t, texto, limite: porTienda).timeout(tiempoPorTienda);
            if (!cancelado) resultados.addAll(r);
          } catch (e) {
            if (!cancelado) {
              fallidas[t.id] = e is TimeoutException
                  ? 'tardó demasiado'
                  : e is TiendaNoDisponible
                  ? e.motivo
                  : 'sin conexión con la tienda';
            }
          } finally {
            pendientes.remove(t.id);
            programarEmision();
          }
        }
      }

      for (var i = 0; i < workers; i++) {
        unawaited(worker());
      }
    };
    return control.stream;
  }
}

class TiendaNoDisponible implements Exception {
  const TiendaNoDisponible(this.motivo);
  final String motivo;

  @override
  String toString() => motivo;
}

/// Mismo producto en varias tiendas (agrupado por código de barras).
class GrupoOfertas {
  GrupoOfertas(this.ofertas) : assert(ofertas.isNotEmpty);

  /// Ordenadas de menor a mayor precio.
  final List<OfertaTienda> ofertas;

  OfertaTienda get mejor => ofertas.first;
  int get tiendas => ofertas.map((o) => o.tienda.id).toSet().length;

  /// Ahorro de la más barata contra la más cara del grupo, en centavos.
  int get ahorro => ofertas.length < 2 ? 0 : ofertas.last.precio - ofertas.first.precio;

  int get maxCuotas => ofertas.map((o) => o.cuotasSinInteres ?? 0).fold(0, (a, b) => a > b ? a : b);

  /// Primera foto disponible del grupo (respaldo entre tiendas para el mismo producto).
  List<String> get fotos => ofertas.map((o) => o.imagenUrl).whereType<String>().toSet().toList();
}

enum OrdenTiendas { precio, financiacion, tienda }

/// Agrupa por código de barras, filtra y ordena los resultados de las tiendas.
List<GrupoOfertas> agruparOfertas(
  List<OfertaTienda> ofertas, {
  OrdenTiendas orden = OrdenTiendas.precio,
  Rubro? rubro,
  bool soloCuotasODescuento = false,
}) {
  final filtradas = ofertas.where((o) {
    if (rubro != null && !o.tienda.rubros.contains(rubro)) return false;
    if (soloCuotasODescuento && !o.conCuotasSinInteres && !o.conDescuento) return false;
    return true;
  });
  final grupos = <String, List<OfertaTienda>>{};
  for (final o in filtradas) {
    grupos.putIfAbsent(o.ean ?? o.clave, () => []).add(o);
  }
  final lista = grupos.values.map((g) {
    // Una oferta por tienda (la más barata) y de menor a mayor precio.
    final porTienda = <String, OfertaTienda>{};
    for (final o in g) {
      final previa = porTienda[o.tienda.id];
      if (previa == null || o.precio < previa.precio) porTienda[o.tienda.id] = o;
    }
    return GrupoOfertas(porTienda.values.toList()..sort((a, b) => a.precio.compareTo(b.precio)));
  }).toList();
  switch (orden) {
    case OrdenTiendas.precio:
      lista.sort((a, b) => a.mejor.precio.compareTo(b.mejor.precio));
    case OrdenTiendas.financiacion:
      lista.sort((a, b) {
        final c = b.maxCuotas.compareTo(a.maxCuotas);
        return c != 0 ? c : a.mejor.precio.compareTo(b.mejor.precio);
      });
    case OrdenTiendas.tienda:
      lista.sort((a, b) {
        final c = a.mejor.tienda.nombre.toLowerCase().compareTo(b.mejor.tienda.nombre.toLowerCase());
        return c != 0 ? c : a.mejor.precio.compareTo(b.mejor.precio);
      });
  }
  return lista;
}

/// Producto de una tienda online guardado en favoritos, con el precio del momento en que se guardó.
class FavoritoOnline {
  const FavoritoOnline({
    required this.tiendaId,
    required this.tiendaNombre,
    required this.sku,
    required this.nombre,
    required this.url,
    required this.precioGuardado,
    this.precioActual,
    this.imagenUrl,
    this.ean,
    this.actualizado,
  });

  factory FavoritoOnline.desde(OfertaTienda o) => FavoritoOnline(
    tiendaId: o.tienda.id,
    tiendaNombre: o.tienda.nombre,
    sku: o.sku,
    nombre: o.nombre,
    url: o.url,
    precioGuardado: o.precio,
    precioActual: o.precio,
    imagenUrl: o.imagenUrl,
    ean: o.ean,
    actualizado: DateTime.now(),
  );

  factory FavoritoOnline.fromJson(Map<String, dynamic> j) => FavoritoOnline(
    tiendaId: leerTexto(j['tienda_id']) ?? '',
    tiendaNombre: leerTexto(j['tienda_nombre']) ?? '',
    sku: leerTexto(j['sku']) ?? '',
    nombre: leerTexto(j['nombre']) ?? '',
    url: leerTexto(j['url']) ?? '',
    precioGuardado: leerInt(j['precio_guardado']) ?? 0,
    precioActual: leerInt(j['precio_actual']),
    imagenUrl: leerTexto(j['imagen_url']),
    ean: leerTexto(j['ean']),
    actualizado: leerFecha(j['actualizado']),
  );

  final String tiendaId;
  final String tiendaNombre;
  final String sku;
  final String nombre;
  final String url;
  final int precioGuardado;
  final int? precioActual;
  final String? imagenUrl;
  final String? ean;
  final DateTime? actualizado;

  String get clave => '$tiendaId:$sku';

  /// Porcentaje que bajó desde que se guardó (null si no bajó).
  int? get baja {
    final a = precioActual;
    if (a == null || a >= precioGuardado || precioGuardado <= 0) return null;
    final d = ((precioGuardado - a) * 100 / precioGuardado).round();
    return d >= 1 ? d : null;
  }

  FavoritoOnline conPrecio(int precio) => FavoritoOnline(
    tiendaId: tiendaId,
    tiendaNombre: tiendaNombre,
    sku: sku,
    nombre: nombre,
    url: url,
    precioGuardado: precioGuardado,
    precioActual: precio,
    imagenUrl: imagenUrl,
    ean: ean,
    actualizado: DateTime.now(),
  );

  Map<String, dynamic> toJson() => {
    'tienda_id': tiendaId,
    'tienda_nombre': tiendaNombre,
    'sku': sku,
    'nombre': nombre,
    'url': url,
    'precio_guardado': precioGuardado,
    'precio_actual': precioActual,
    'imagen_url': imagenUrl,
    'ean': ean,
    'actualizado': actualizado?.toIso8601String(),
  };
}
