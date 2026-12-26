import '../core/promo_calc.dart';

// ---------------------------------------------------------------------------
// Lectura tolerante de JSON (PostgREST devuelve números como int o double,
// y las fechas como texto ISO).
// ---------------------------------------------------------------------------
int? leerInt(Object? v) {
  if (v == null) return null;
  if (v is int) return v;
  if (v is num) return v.round();
  if (v is String) return int.tryParse(v) ?? double.tryParse(v)?.round();
  return null;
}

double? leerDouble(Object? v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v);
  return null;
}

String? leerTexto(Object? v) {
  if (v == null) return null;
  final s = v.toString().trim();
  return s.isEmpty ? null : s;
}

bool leerBool(Object? v, {bool porDefecto = false}) {
  if (v is bool) return v;
  if (v is num) return v != 0;
  if (v is String) return v == 'true' || v == 't' || v == '1';
  return porDefecto;
}

DateTime? leerFecha(Object? v) {
  if (v == null) return null;
  if (v is DateTime) return v;
  return DateTime.tryParse(v.toString());
}

Map<String, dynamic> leerMapa(Object? v) {
  if (v is Map) return Map<String, dynamic>.from(v);
  return const {};
}

List<Map<String, dynamic>> leerListaMapas(Object? v) {
  if (v is List) {
    return v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }
  return const [];
}

Promo? leerPromo(Map<String, dynamic> j, {String prefijoPrecio = 'precio_promo', String prefijo = 'promo'}) {
  final precio = leerInt(j[prefijoPrecio]);
  if (precio == null || precio <= 0) return null;
  return Promo(
    precio: precio,
    leyenda: leerTexto(j['${prefijo}_leyenda']),
    tipo: tipoPromoDesde(leerTexto(j['${prefijo}_tipo'])),
    minimo: leerInt(j['${prefijo}_minimo']) ?? 1,
    condicion: leerTexto(j['${prefijo}_condicion']),
  );
}

// ---------------------------------------------------------------------------
// Catálogo
// ---------------------------------------------------------------------------
class Categoria {
  const Categoria({
    required this.id,
    required this.slug,
    required this.nombre,
    required this.icono,
    required this.grupo,
  });

  factory Categoria.fromJson(Map<String, dynamic> j) => Categoria(
    id: leerInt(j['id']) ?? 0,
    slug: leerTexto(j['slug']) ?? '',
    nombre: leerTexto(j['nombre']) ?? '',
    icono: leerTexto(j['icono']) ?? 'category',
    grupo: leerTexto(j['grupo']) ?? 'otros',
  );

  final int id;
  final String slug;
  final String nombre;
  final String icono;
  final String grupo;
}

/// Producto con su mejor precio (resultado de búsqueda, favoritos, listas).
class ProductoResumen {
  const ProductoResumen({
    required this.id,
    required this.nombre,
    this.ean,
    this.marca,
    this.presentacion,
    this.imagenUrl,
    this.categoriaId,
    this.precioMin,
    this.precioMediana,
    this.precioMax,
    this.nComercios,
    this.nSucursales,
    this.nPromos,
    this.comercioMin,
    this.fecha,
    this.cercaPrecio,
    this.cercaComercio,
    this.cercaSucursalId,
    this.cercaDistanciaKm,
    this.cercaOfertas,
    this.cercaEstimado = false,
  });

  factory ProductoResumen.fromJson(Map<String, dynamic> j) => ProductoResumen(
    id: leerInt(j['producto_id'] ?? j['id']) ?? 0,
    nombre: leerTexto(j['nombre']) ?? 'Producto',
    ean: leerTexto(j['ean']),
    marca: leerTexto(j['marca']),
    presentacion: leerTexto(j['presentacion']),
    imagenUrl: leerTexto(j['imagen_url']),
    categoriaId: leerInt(j['categoria_id']),
    precioMin: leerInt(j['precio_min']),
    precioMediana: leerInt(j['precio_mediana']),
    precioMax: leerInt(j['precio_max']),
    nComercios: leerInt(j['n_comercios']),
    nSucursales: leerInt(j['n_sucursales']),
    nPromos: leerInt(j['n_promos']),
    comercioMin: leerTexto(j['comercio_min']),
    fecha: leerFecha(j['fecha']),
    cercaPrecio: leerInt(j['cerca_precio']),
    cercaComercio: leerTexto(j['cerca_comercio']),
    cercaSucursalId: leerInt(j['cerca_sucursal_id']),
    cercaDistanciaKm: leerDouble(j['cerca_distancia_km']),
    cercaOfertas: leerInt(j['cerca_ofertas']),
    cercaEstimado: leerBool(j['cerca_estimado']),
  );

  final int id;
  final String nombre;
  final String? ean;
  final String? marca;
  final String? presentacion;
  final String? imagenUrl;
  final int? categoriaId;
  final int? precioMin;
  final int? precioMediana;
  final int? precioMax;
  final int? nComercios;
  final int? nSucursales;
  final int? nPromos;
  final String? comercioMin;
  final DateTime? fecha;
  final int? cercaPrecio;
  final String? cercaComercio;
  final int? cercaSucursalId;
  final double? cercaDistanciaKm;
  final int? cercaOfertas;
  final bool cercaEstimado;

  /// Para guardar en el teléfono (favoritos y listas sin conexión).
  Map<String, dynamic> toJson() => {
    'producto_id': id,
    'nombre': nombre,
    'ean': ean,
    'marca': marca,
    'presentacion': presentacion,
    'imagen_url': imagenUrl,
    'categoria_id': categoriaId,
    'precio_min': precioMin,
    'comercio_min': comercioMin,
    'fecha': fecha?.toIso8601String(),
  };

  String get subtitulo => [marca, presentacion].whereType<String>().where((s) => s.isNotEmpty).join(' · ');
}

class ProductoFicha {
  const ProductoFicha({
    required this.producto,
    this.categoria,
    this.precioMin,
    this.precioMediana,
    this.precioMax,
    this.precioReferencia,
    this.comercioMin,
    this.provinciaMin,
    this.nComercios,
    this.nSucursales,
    this.fecha,
    this.cantidad,
    this.unidad,
    this.imagenFuente,
    this.online = const [],
  });

  factory ProductoFicha.fromJson(Map<String, dynamic> j) {
    final p = leerMapa(j['producto']);
    final n = leerMapa(j['nacional']);
    final c = leerMapa(j['categoria']);
    return ProductoFicha(
      producto: ProductoResumen(
        id: leerInt(p['id']) ?? 0,
        nombre: leerTexto(p['nombre']) ?? 'Producto',
        ean: leerTexto(p['ean']),
        marca: leerTexto(p['marca']),
        presentacion: leerTexto(p['presentacion']),
        imagenUrl: leerTexto(p['imagen_url']),
        categoriaId: leerInt(p['categoria_id']),
        precioMin: leerInt(n['precio_min']),
        precioMediana: leerInt(n['precio_mediana']),
        precioMax: leerInt(n['precio_max']),
        nComercios: leerInt(n['n_comercios']),
        nSucursales: leerInt(n['n_sucursales']),
        nPromos: leerInt(n['n_promos']),
        comercioMin: leerTexto(n['comercio_min']),
        fecha: leerFecha(n['fecha']),
      ),
      categoria: c.isEmpty ? null : Categoria.fromJson(c),
      precioMin: leerInt(n['precio_min']),
      precioMediana: leerInt(n['precio_mediana']),
      precioMax: leerInt(n['precio_max']),
      precioReferencia: leerInt(n['precio_referencia']),
      comercioMin: leerTexto(n['comercio_min']),
      provinciaMin: leerTexto(n['provincia_min']),
      nComercios: leerInt(n['n_comercios']),
      nSucursales: leerInt(n['n_sucursales']),
      fecha: leerFecha(n['fecha']),
      cantidad: leerDouble(p['cantidad']),
      unidad: leerTexto(p['unidad']),
      imagenFuente: leerTexto(p['imagen_fuente']),
      online: leerListaMapas(j['online']).map(PrecioOnline.fromJson).toList(),
    );
  }

  final ProductoResumen producto;
  final Categoria? categoria;
  final int? precioMin;
  final int? precioMediana;
  final int? precioMax;
  final int? precioReferencia;
  final String? comercioMin;
  final String? provinciaMin;
  final int? nComercios;
  final int? nSucursales;
  final DateTime? fecha;
  final double? cantidad;
  final String? unidad;
  final String? imagenFuente;
  final List<PrecioOnline> online;

  bool get tienePrecios => precioMin != null;
}

/// Precio de una tienda online o feed autorizado.
class PrecioOnline {
  const PrecioOnline({
    required this.titulo,
    required this.precio,
    required this.fuente,
    this.precioOriginal,
    this.url,
    this.imagenUrl,
    this.cuotas,
    this.envio,
    this.disponibilidad,
    this.actualizado,
    this.tiendaId,
    this.sku,
    this.ean,
    this.enVivo = false,
  });

  factory PrecioOnline.fromJson(Map<String, dynamic> j) => PrecioOnline(
    titulo: leerTexto(j['titulo']) ?? '',
    precio: leerInt(j['precio']) ?? 0,
    fuente: leerTexto(j['fuente']) ?? leerTexto(j['fuente_id']) ?? '',
    precioOriginal: leerInt(j['precio_original']),
    url: leerTexto(j['url']),
    imagenUrl: leerTexto(j['imagen_url']),
    cuotas: leerTexto(j['cuotas']),
    envio: leerTexto(j['envio']),
    disponibilidad: leerTexto(j['disponibilidad']),
    actualizado: leerFecha(j['actualizado']),
    tiendaId: leerTexto(j['tienda_id']),
    sku: leerTexto(j['sku']),
    ean: leerTexto(j['ean']),
  );

  final String titulo;
  final int precio;
  final String fuente;
  final int? precioOriginal;
  final String? url;
  final String? imagenUrl;
  final String? cuotas;
  final String? envio;
  final String? disponibilidad;
  final DateTime? actualizado;

  /// Tienda online conectada (tabla `tiendas`) y su código del producto: permiten volver a leer
  /// el precio en la página de la tienda.
  final String? tiendaId;
  final String? sku;
  final String? ean;

  /// true si el precio se acaba de leer de la página de la tienda (no es el guardado en el servidor).
  final bool enVivo;

  bool get releible => tiendaId != null && sku != null;

  /// El mismo producto con el precio que la tienda publica ahora.
  PrecioOnline conPrecioDeLaPagina({required int precio, int? precioOriginal, String? cuotas, String? url}) =>
      PrecioOnline(
        titulo: titulo,
        precio: precio,
        fuente: fuente,
        precioOriginal: precioOriginal,
        url: url ?? this.url,
        imagenUrl: imagenUrl,
        cuotas: cuotas,
        envio: envio,
        disponibilidad: disponibilidad,
        actualizado: DateTime.now(),
        tiendaId: tiendaId,
        sku: sku,
        ean: ean,
        enVivo: true,
      );
}

/// Precio de un producto en una sucursal cercana (o referencia de su cadena).
class PrecioSucursal {
  const PrecioSucursal({
    required this.sucursalId,
    required this.comercioId,
    required this.comercio,
    required this.precioLista,
    required this.precioEfectivo,
    required this.total,
    this.sucursal,
    this.direccion,
    this.localidad,
    this.provincia,
    this.lat,
    this.lng,
    this.distanciaKm,
    this.horarios = const {},
    this.promo1,
    this.promo2,
    this.estimado = false,
    this.precioMinCadena,
    this.precioMaxCadena,
    this.nSucursalesCadena,
    this.fecha,
  });

  factory PrecioSucursal.fromJson(Map<String, dynamic> j) => PrecioSucursal(
    sucursalId: leerInt(j['sucursal_id']) ?? 0,
    comercioId: leerInt(j['comercio_id']) ?? 0,
    comercio: leerTexto(j['comercio']) ?? '',
    sucursal: leerTexto(j['sucursal']),
    direccion: leerTexto(j['direccion']),
    localidad: leerTexto(j['localidad']),
    provincia: leerTexto(j['provincia']),
    lat: leerDouble(j['lat']),
    lng: leerDouble(j['lng']),
    distanciaKm: leerDouble(j['distancia_km']),
    horarios: leerHorarios(j['horarios']),
    precioLista: leerInt(j['precio_lista']) ?? 0,
    precioEfectivo: leerInt(j['precio_efectivo']) ?? leerInt(j['precio_lista']) ?? 0,
    promo1: leerPromo(j),
    promo2: leerPromo(j, prefijoPrecio: 'precio_promo2', prefijo: 'promo2'),
    total: leerInt(j['total']) ?? 0,
    estimado: leerBool(j['estimado']),
    precioMinCadena: leerInt(j['precio_min_cadena']),
    precioMaxCadena: leerInt(j['precio_max_cadena']),
    nSucursalesCadena: leerInt(j['n_sucursales_cadena']),
    fecha: leerFecha(j['fecha']),
  );

  final int sucursalId;
  final int comercioId;
  final String comercio;
  final String? sucursal;
  final String? direccion;
  final String? localidad;
  final String? provincia;
  final double? lat;
  final double? lng;
  final double? distanciaKm;
  final Map<String, String> horarios;
  final int precioLista;
  final int precioEfectivo;
  final Promo? promo1;
  final Promo? promo2;
  final int total;
  final bool estimado;
  final int? precioMinCadena;
  final int? precioMaxCadena;
  final int? nSucursalesCadena;
  final DateTime? fecha;

  int totalPara(int cantidad, {bool condicionales = false}) =>
      mejorTotal(lista: precioLista, cantidad: cantidad, promo1: promo1, promo2: promo2, condicionales: condicionales);

  Promo? get mejorPromo {
    if (promo1 == null) return promo2;
    if (promo2 == null) return promo1;
    return promo1!.precio <= promo2!.precio ? promo1 : promo2;
  }
}

Map<String, String> leerHorarios(Object? v) {
  final m = leerMapa(v);
  final r = <String, String>{};
  for (final e in m.entries) {
    final t = leerTexto(e.value);
    if (t != null) r[e.key] = t;
  }
  return r;
}

/// Resumen por cadena a nivel nacional.
class PrecioCadena {
  const PrecioCadena({
    required this.comercioId,
    required this.comercio,
    required this.precioMin,
    required this.precioMediana,
    required this.precioMax,
    required this.nSucursales,
    required this.total,
    this.promo,
    this.fecha,
  });

  factory PrecioCadena.fromJson(Map<String, dynamic> j) {
    final promo = leerInt(j['promo_min']);
    return PrecioCadena(
      comercioId: leerInt(j['comercio_id']) ?? 0,
      comercio: leerTexto(j['comercio']) ?? '',
      precioMin: leerInt(j['precio_min']) ?? 0,
      precioMediana: leerInt(j['precio_mediana']) ?? 0,
      precioMax: leerInt(j['precio_max']) ?? 0,
      nSucursales: leerInt(j['n_sucursales']) ?? 0,
      total: leerInt(j['total']) ?? 0,
      promo: promo == null
          ? null
          : Promo(
              precio: promo,
              leyenda: leerTexto(j['promo_leyenda']),
              tipo: tipoPromoDesde(leerTexto(j['promo_tipo'])),
              minimo: leerInt(j['promo_minimo']) ?? 1,
              condicion: leerTexto(j['promo_condicion']),
            ),
      fecha: leerFecha(j['fecha']),
    );
  }

  final int comercioId;
  final String comercio;
  final int precioMin;
  final int precioMediana;
  final int precioMax;
  final int nSucursales;
  final int total;
  final Promo? promo;
  final DateTime? fecha;

  int totalPara(int cantidad, {bool condicionales = false}) =>
      promo?.total(precioMediana, cantidad, condicionales: condicionales) ?? precioMediana * cantidad;
}

class PuntoHistorial {
  const PuntoHistorial({
    required this.fecha,
    required this.precioMin,
    required this.precioMediana,
    required this.precioMax,
  });

  factory PuntoHistorial.fromJson(Map<String, dynamic> j) => PuntoHistorial(
    fecha: leerFecha(j['fecha']) ?? DateTime.now(),
    precioMin: leerInt(j['precio_min']) ?? 0,
    precioMediana: leerInt(j['precio_mediana']) ?? 0,
    precioMax: leerInt(j['precio_max']) ?? 0,
  );

  final DateTime fecha;
  final int precioMin;
  final int precioMediana;
  final int precioMax;
}

class Sucursal {
  const Sucursal({
    required this.id,
    required this.comercioId,
    required this.comercio,
    required this.lat,
    required this.lng,
    this.nombre,
    this.tipo,
    this.direccion,
    this.barrio,
    this.localidad,
    this.provincia,
    this.distanciaKm,
    this.horarios = const {},
    this.detalle = false,
    this.actualizado,
  });

  factory Sucursal.fromJson(Map<String, dynamic> j) => Sucursal(
    id: leerInt(j['sucursal_id'] ?? j['id']) ?? 0,
    comercioId: leerInt(j['comercio_id']) ?? 0,
    comercio: leerTexto(j['comercio']) ?? '',
    nombre: leerTexto(j['nombre']),
    tipo: leerTexto(j['tipo']),
    direccion: leerTexto(j['direccion']),
    barrio: leerTexto(j['barrio']),
    localidad: leerTexto(j['localidad']),
    provincia: leerTexto(j['provincia']),
    lat: leerDouble(j['lat']) ?? 0,
    lng: leerDouble(j['lng']) ?? 0,
    distanciaKm: leerDouble(j['distancia_km']),
    horarios: leerHorarios(j['horarios']),
    detalle: leerBool(j['detalle']),
    actualizado: leerFecha(j['actualizado']),
  );

  final int id;
  final int comercioId;
  final String comercio;
  final String? nombre;
  final String? tipo;
  final String? direccion;
  final String? barrio;
  final String? localidad;
  final String? provincia;
  final double lat;
  final double lng;
  final double? distanciaKm;
  final Map<String, String> horarios;
  final bool detalle;
  final DateTime? actualizado;

  String get direccionCompleta =>
      [direccion, barrio, localidad].whereType<String>().where((s) => s.isNotEmpty).join(', ');
}

/// Resultado del buscador de ofertas.
class Oferta {
  const Oferta({
    required this.productoId,
    required this.nombre,
    required this.comercioId,
    required this.comercio,
    required this.precioLista,
    required this.precioPromo,
    required this.descuentoPct,
    this.ean,
    this.marca,
    this.presentacion,
    this.imagenUrl,
    this.categoriaId,
    this.sucursalId,
    this.sucursal,
    this.localidad,
    this.distanciaKm,
    this.nSucursales,
    this.promo,
    this.precioReferencia,
    this.esReal = false,
    this.estimado = false,
    this.fecha,
  });

  factory Oferta.fromJson(Map<String, dynamic> j) {
    final lista = leerInt(j['precio_lista']) ?? 0;
    final promoPrecio = leerInt(j['precio_promo']) ?? lista;
    return Oferta(
      productoId: leerInt(j['producto_id']) ?? 0,
      nombre: leerTexto(j['nombre']) ?? '',
      ean: leerTexto(j['ean']),
      marca: leerTexto(j['marca']),
      presentacion: leerTexto(j['presentacion']),
      imagenUrl: leerTexto(j['imagen_url']),
      categoriaId: leerInt(j['categoria_id']),
      comercioId: leerInt(j['comercio_id']) ?? 0,
      comercio: leerTexto(j['comercio']) ?? '',
      sucursalId: leerInt(j['sucursal_id']),
      sucursal: leerTexto(j['sucursal']),
      localidad: leerTexto(j['localidad']),
      distanciaKm: leerDouble(j['distancia_km']),
      nSucursales: leerInt(j['n_sucursales']),
      precioLista: lista,
      precioPromo: promoPrecio,
      descuentoPct: leerDouble(j['descuento_pct']) ?? 0,
      promo: Promo(
        precio: promoPrecio,
        leyenda: leerTexto(j['leyenda']),
        tipo: tipoPromoDesde(leerTexto(j['tipo'])),
        minimo: leerInt(j['cantidad_minima']) ?? 1,
        condicion: leerTexto(j['condicion']),
      ),
      precioReferencia: leerInt(j['precio_referencia']),
      esReal: leerBool(j['es_real']),
      estimado: leerBool(j['estimado']),
      fecha: leerFecha(j['fecha']),
    );
  }

  final int productoId;
  final String nombre;
  final String? ean;
  final String? marca;
  final String? presentacion;
  final String? imagenUrl;
  final int? categoriaId;
  final int comercioId;
  final String comercio;
  final int? sucursalId;
  final String? sucursal;
  final String? localidad;
  final double? distanciaKm;
  final int? nSucursales;
  final int precioLista;
  final int precioPromo;
  final double descuentoPct;
  final Promo? promo;
  final int? precioReferencia;
  final bool esReal;
  final bool estimado;
  final DateTime? fecha;

  ProductoResumen get comoProducto => ProductoResumen(
    id: productoId,
    nombre: nombre,
    ean: ean,
    marca: marca,
    presentacion: presentacion,
    imagenUrl: imagenUrl,
    categoriaId: categoriaId,
  );
}

/// Ítem destacado del radar (bajas, mínimos, diferencias, promos).
class Destacado {
  const Destacado({
    required this.productoId,
    required this.nombre,
    this.ean,
    this.marca,
    this.presentacion,
    this.imagenUrl,
    this.valorActual,
    this.valorAnterior,
    this.variacionPct,
    this.comercio,
    this.fecha,
  });

  factory Destacado.fromJson(Map<String, dynamic> j) => Destacado(
    productoId: leerInt(j['producto_id']) ?? 0,
    nombre: leerTexto(j['nombre']) ?? '',
    ean: leerTexto(j['ean']),
    marca: leerTexto(j['marca']),
    presentacion: leerTexto(j['presentacion']),
    imagenUrl: leerTexto(j['imagen_url']),
    valorActual: leerInt(j['valor_actual']),
    valorAnterior: leerInt(j['valor_anterior']),
    variacionPct: leerDouble(j['variacion_pct']),
    comercio: leerTexto(j['comercio']),
    fecha: leerFecha(j['fecha']),
  );

  final int productoId;
  final String nombre;
  final String? ean;
  final String? marca;
  final String? presentacion;
  final String? imagenUrl;
  final int? valorActual;
  final int? valorAnterior;
  final double? variacionPct;
  final String? comercio;
  final DateTime? fecha;

  ProductoResumen get comoProducto => ProductoResumen(
    id: productoId,
    nombre: nombre,
    ean: ean,
    marca: marca,
    presentacion: presentacion,
    imagenUrl: imagenUrl,
  );
}

class DatosRadar {
  const DatosRadar({this.fecha, this.secciones = const {}, this.cerca = const []});

  factory DatosRadar.fromJson(Map<String, dynamic> j) {
    final secciones = <String, List<Destacado>>{};
    leerMapa(j['secciones']).forEach((k, v) {
      secciones[k] = leerListaMapas(v).map(Destacado.fromJson).toList();
    });
    return DatosRadar(
      fecha: leerFecha(j['fecha']),
      secciones: secciones,
      cerca: leerListaMapas(j['cerca']).map(Oferta.fromJson).toList(),
    );
  }

  final DateTime? fecha;
  final Map<String, List<Destacado>> secciones;
  final List<Oferta> cerca;

  List<Destacado> seccion(String s) => secciones[s] ?? const [];
  bool get vacio => secciones.values.every((l) => l.isEmpty) && cerca.isEmpty;
}

// ---------------------------------------------------------------------------
// Canasta
// ---------------------------------------------------------------------------
class ItemCanastaResultado {
  const ItemCanastaResultado({
    required this.productoId,
    required this.cantidad,
    this.precioLista,
    this.precioPromo,
    this.leyenda,
    this.total,
  });

  factory ItemCanastaResultado.fromJson(Map<String, dynamic> j) => ItemCanastaResultado(
    productoId: leerInt(j['producto_id']) ?? 0,
    cantidad: leerInt(j['cantidad']) ?? 1,
    precioLista: leerInt(j['precio_lista']),
    precioPromo: leerInt(j['precio_promo']),
    leyenda: leerTexto(j['leyenda']),
    total: leerInt(j['total']),
  );

  final int productoId;
  final int cantidad;
  final int? precioLista;
  final int? precioPromo;
  final String? leyenda;
  final int? total;
}

class LugarCanasta {
  const LugarCanasta({
    required this.comercioId,
    required this.comercio,
    required this.total,
    required this.encontrados,
    required this.completa,
    this.sucursalId,
    this.sucursal,
    this.direccion,
    this.localidad,
    this.lat,
    this.lng,
    this.distanciaKm,
    this.estimado = false,
    this.faltantes = const [],
    this.detalle = const [],
  });

  factory LugarCanasta.fromJson(Map<String, dynamic> j) => LugarCanasta(
    sucursalId: leerInt(j['sucursal_id']),
    comercioId: leerInt(j['comercio_id']) ?? 0,
    comercio: leerTexto(j['comercio']) ?? '',
    sucursal: leerTexto(j['sucursal']),
    direccion: leerTexto(j['direccion']),
    localidad: leerTexto(j['localidad']),
    lat: leerDouble(j['lat']),
    lng: leerDouble(j['lng']),
    distanciaKm: leerDouble(j['distancia_km']),
    estimado: leerBool(j['estimado']),
    total: leerInt(j['total']) ?? 0,
    encontrados: leerInt(j['encontrados']) ?? 0,
    completa: leerBool(j['completa']),
    faltantes: (j['faltantes'] is List) ? (j['faltantes'] as List).map(leerInt).whereType<int>().toList() : const [],
    detalle: leerListaMapas(j['detalle']).map(ItemCanastaResultado.fromJson).toList(),
  );

  final int? sucursalId;
  final int comercioId;
  final String comercio;
  final String? sucursal;
  final String? direccion;
  final String? localidad;
  final double? lat;
  final double? lng;
  final double? distanciaKm;
  final bool estimado;
  final int total;
  final int encontrados;
  final bool completa;
  final List<int> faltantes;
  final List<ItemCanastaResultado> detalle;
}

class ResultadoCanasta {
  const ResultadoCanasta({
    required this.items,
    required this.resultados,
    this.mejorCombinacionTotal,
    this.itemsConPrecio = 0,
    this.totalMinCompleta,
    this.totalMaxCompleta,
  });

  factory ResultadoCanasta.fromJson(Map<String, dynamic> j) {
    final mc = leerMapa(j['mejor_combinacion']);
    return ResultadoCanasta(
      items: leerInt(j['items']) ?? 0,
      resultados: leerListaMapas(j['resultados']).map(LugarCanasta.fromJson).toList(),
      mejorCombinacionTotal: leerInt(mc['total']),
      itemsConPrecio: leerInt(mc['items_con_precio']) ?? 0,
      totalMinCompleta: leerInt(j['total_min_completa']),
      totalMaxCompleta: leerInt(j['total_max_completa']),
    );
  }

  final int items;
  final List<LugarCanasta> resultados;
  final int? mejorCombinacionTotal;
  final int itemsConPrecio;
  final int? totalMinCompleta;
  final int? totalMaxCompleta;

  /// Diferencia entre la canasta completa más cara y la más barata.
  int? get ahorroPotencial =>
      (totalMinCompleta != null && totalMaxCompleta != null) ? totalMaxCompleta! - totalMinCompleta! : null;
}

// ---------------------------------------------------------------------------
// Estado de datos y fuentes
// ---------------------------------------------------------------------------
class FuenteDatos {
  const FuenteDatos({
    required this.id,
    required this.nombre,
    required this.tipo,
    required this.estado,
    this.url,
    this.licencia,
    this.descripcion,
    this.ultimaActualizacion,
    this.fechaDatos,
    this.registros,
  });

  factory FuenteDatos.fromJson(Map<String, dynamic> j) => FuenteDatos(
    id: leerTexto(j['id']) ?? '',
    nombre: leerTexto(j['nombre']) ?? '',
    tipo: leerTexto(j['tipo']) ?? '',
    estado: leerTexto(j['estado']) ?? 'inactiva',
    url: leerTexto(j['url']),
    licencia: leerTexto(j['licencia']),
    descripcion: leerTexto(j['descripcion']),
    ultimaActualizacion: leerFecha(j['ultima_actualizacion']),
    fechaDatos: leerFecha(j['fecha_datos']),
    registros: leerInt(j['registros']),
  );

  final String id;
  final String nombre;
  final String tipo;
  final String estado;
  final String? url;
  final String? licencia;
  final String? descripcion;
  final DateTime? ultimaActualizacion;
  final DateTime? fechaDatos;
  final int? registros;

  bool get activa => estado == 'activa';

  String get estadoTexto {
    switch (estado) {
      case 'activa':
        return 'Activa';
      case 'pendiente_credenciales':
        return 'Lista para conectar (faltan credenciales)';
      case 'pendiente_autorizacion':
        return 'Requiere autorización del comercio';
      case 'error':
        return 'Con error';
      default:
        return 'Sin datos todavía';
    }
  }
}

class EstadoDatos {
  const EstadoDatos({
    this.fechaDatos,
    this.ultimaActualizacion,
    this.provinciasDetalle = const [],
    this.productos = 0,
    this.sucursales = 0,
    this.sucursalesDetalle = 0,
    this.comercios = 0,
    this.fuentes = const [],
  });

  factory EstadoDatos.fromJson(Map<String, dynamic> j) => EstadoDatos(
    fechaDatos: leerFecha(j['fecha_datos']),
    ultimaActualizacion: leerFecha(j['ultima_actualizacion']),
    provinciasDetalle: (j['provincias_detalle'] is List)
        ? (j['provincias_detalle'] as List).map((e) => '$e').toList()
        : const [],
    productos: leerInt(j['productos']) ?? 0,
    sucursales: leerInt(j['sucursales']) ?? 0,
    sucursalesDetalle: leerInt(j['sucursales_detalle']) ?? 0,
    comercios: leerInt(j['comercios']) ?? 0,
    fuentes: leerListaMapas(j['fuentes']).map(FuenteDatos.fromJson).toList(),
  );

  final DateTime? fechaDatos;
  final DateTime? ultimaActualizacion;
  final List<String> provinciasDetalle;
  final int productos;
  final int sucursales;
  final int sucursalesDetalle;
  final int comercios;
  final List<FuenteDatos> fuentes;

  bool get hayDatos => productos > 0;
}

// ---------------------------------------------------------------------------
// Usuario (guardado en el teléfono y sincronizado si hay sesión)
// ---------------------------------------------------------------------------
class ItemLista {
  const ItemLista({required this.producto, this.cantidad = 1});

  factory ItemLista.fromJson(Map<String, dynamic> j) =>
      ItemLista(producto: ProductoResumen.fromJson(leerMapa(j['producto'])), cantidad: leerInt(j['cantidad']) ?? 1);

  final ProductoResumen producto;
  final int cantidad;

  ItemLista conCantidad(int c) => ItemLista(producto: producto, cantidad: c.clamp(1, 999));

  Map<String, dynamic> toJson() => {'producto': producto.toJson(), 'cantidad': cantidad};
}

class ListaCompras {
  const ListaCompras({required this.id, required this.nombre, this.items = const [], this.remotaId});

  factory ListaCompras.fromJson(Map<String, dynamic> j) => ListaCompras(
    id: leerTexto(j['id']) ?? DateTime.now().microsecondsSinceEpoch.toString(),
    nombre: leerTexto(j['nombre']) ?? 'Mi lista',
    remotaId: leerTexto(j['remota_id']),
    items: leerListaMapas(j['items']).map(ItemLista.fromJson).toList(),
  );

  final String id;
  final String nombre;
  final List<ItemLista> items;
  final String? remotaId;

  int get unidades => items.fold(0, (a, b) => a + b.cantidad);

  ListaCompras copyWith({String? nombre, List<ItemLista>? items, String? remotaId}) => ListaCompras(
    id: id,
    nombre: nombre ?? this.nombre,
    items: items ?? this.items,
    remotaId: remotaId ?? this.remotaId,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'nombre': nombre,
    'remota_id': remotaId,
    'items': items.map((e) => e.toJson()).toList(),
  };
}

enum TipoAlerta { precioObjetivo, baja, minimoHistorico }

String tipoAlertaSql(TipoAlerta t) => switch (t) {
  TipoAlerta.precioObjetivo => 'precio_objetivo',
  TipoAlerta.baja => 'baja',
  TipoAlerta.minimoHistorico => 'minimo_historico',
};

TipoAlerta tipoAlertaDesde(String? s) => switch (s) {
  'baja' => TipoAlerta.baja,
  'minimo_historico' => TipoAlerta.minimoHistorico,
  _ => TipoAlerta.precioObjetivo,
};

class Alerta {
  const Alerta({
    required this.id,
    required this.producto,
    required this.tipo,
    this.precioObjetivo,
    this.porcentaje,
    this.lat,
    this.lng,
    this.radioKm,
    this.activa = true,
    this.ultimoPrecio,
    this.remotaId,
    required this.creada,
  });

  factory Alerta.fromJson(Map<String, dynamic> j) => Alerta(
    id: leerTexto(j['id']) ?? DateTime.now().microsecondsSinceEpoch.toString(),
    producto: ProductoResumen.fromJson(leerMapa(j['producto'])),
    tipo: tipoAlertaDesde(leerTexto(j['tipo'])),
    precioObjetivo: leerInt(j['precio_objetivo']),
    porcentaje: leerDouble(j['porcentaje']),
    lat: leerDouble(j['lat']),
    lng: leerDouble(j['lng']),
    radioKm: leerInt(j['radio_km']),
    activa: leerBool(j['activa'], porDefecto: true),
    ultimoPrecio: leerInt(j['ultimo_precio']),
    remotaId: leerTexto(j['remota_id']),
    creada: leerFecha(j['creada']) ?? DateTime.now(),
  );

  final String id;
  final ProductoResumen producto;
  final TipoAlerta tipo;
  final int? precioObjetivo;
  final double? porcentaje;
  final double? lat;
  final double? lng;
  final int? radioKm;
  final bool activa;
  final int? ultimoPrecio;
  final String? remotaId;
  final DateTime creada;

  Alerta copyWith({bool? activa, int? ultimoPrecio, String? remotaId}) => Alerta(
    id: id,
    producto: producto,
    tipo: tipo,
    precioObjetivo: precioObjetivo,
    porcentaje: porcentaje,
    lat: lat,
    lng: lng,
    radioKm: radioKm,
    activa: activa ?? this.activa,
    ultimoPrecio: ultimoPrecio ?? this.ultimoPrecio,
    remotaId: remotaId ?? this.remotaId,
    creada: creada,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'producto': producto.toJson(),
    'tipo': tipoAlertaSql(tipo),
    'precio_objetivo': precioObjetivo,
    'porcentaje': porcentaje,
    'lat': lat,
    'lng': lng,
    'radio_km': radioKm,
    'activa': activa,
    'ultimo_precio': ultimoPrecio,
    'remota_id': remotaId,
    'creada': creada.toIso8601String(),
  };

  String get descripcion {
    switch (tipo) {
      case TipoAlerta.precioObjetivo:
        return 'Avisar cuando cueste hasta el precio objetivo';
      case TipoAlerta.baja:
        return 'Avisar si baja ${porcentaje?.toStringAsFixed(0) ?? 10} % o más';
      case TipoAlerta.minimoHistorico:
        return 'Avisar cuando llegue a su mínimo de 90 días';
    }
  }
}

/// Mejor precio disponible para evaluar una alerta.
class MejorPrecio {
  const MejorPrecio({required this.precio, this.comercio, this.sucursalId, this.distanciaKm, this.estimado = false});

  factory MejorPrecio.fromJson(Map<String, dynamic> j) => MejorPrecio(
    precio: leerInt(j['precio']) ?? 0,
    comercio: leerTexto(j['comercio']),
    sucursalId: leerInt(j['sucursal_id']),
    distanciaKm: leerDouble(j['distancia_km']),
    estimado: leerBool(j['estimado']),
  );

  final int precio;
  final String? comercio;
  final int? sucursalId;
  final double? distanciaKm;
  final bool estimado;
}

class Localidad {
  const Localidad({required this.nombre, required this.lat, required this.lng, this.provincia, this.departamento});

  factory Localidad.fromGeoref(Map<String, dynamic> j) {
    final centroide = leerMapa(j['centroide']);
    final provincia = leerMapa(j['provincia']);
    final departamento = leerMapa(j['departamento']);
    return Localidad(
      nombre: leerTexto(j['nombre']) ?? '',
      lat: leerDouble(j['centroide_lat']) ?? leerDouble(centroide['lat']) ?? 0,
      lng: leerDouble(j['centroide_lon']) ?? leerDouble(centroide['lon']) ?? 0,
      provincia: leerTexto(j['provincia_nombre']) ?? leerTexto(provincia['nombre']),
      departamento: leerTexto(j['departamento_nombre']) ?? leerTexto(departamento['nombre']),
    );
  }

  final String nombre;
  final double lat;
  final double lng;
  final String? provincia;
  final String? departamento;

  String get etiqueta => [nombre, provincia].whereType<String>().where((s) => s.isNotEmpty).join(', ');
}
