import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/env.dart';
import 'gangas.dart';
import 'models.dart';
import 'tiendas.dart';

/// Error cuando la app se compiló sin datos de conexión al backend.
class BackendNoConfigurado implements Exception {
  const BackendNoConfigurado();

  @override
  String toString() => 'El backend no está configurado en esta compilación.';
}

/// Convierte cualquier error en un mensaje claro para mostrar.
String mensajeError(Object error) {
  if (error is BackendNoConfigurado) {
    return 'Esta versión de la app no tiene configurado el servidor de precios.';
  }
  if (error is SocketException || error is http.ClientException) {
    return 'Sin conexión a internet. Revisá tu conexión y probá de nuevo.';
  }
  if (error is TimeoutException) {
    return 'El servidor tardó demasiado en responder. Probá de nuevo en unos segundos.';
  }
  if (error is PostgrestException) {
    if (error.code == '57014') return 'La búsqueda tardó demasiado. Probá con un radio más chico o más palabras.';
    return 'El servidor respondió con un error (${error.code ?? 'sin código'}).';
  }
  if (error is AuthException) return 'No se pudo iniciar sesión: ${error.message}';
  return 'Ocurrió un error inesperado. Probá de nuevo.';
}

class _EntradaCache {
  const _EntradaCache(this.valor, this.expira);
  final Object? valor;
  final DateTime expira;
  bool get vigente => DateTime.now().isBefore(expira);
}

/// Acceso a las funciones del backend (Supabase / PostgreSQL) con caché en memoria con TTL
/// para respuestas instantáneas al volver entre pantallas y filtros.
class ApiRadar {
  ApiRadar(this._client);

  final SupabaseClient? _client;
  static const _timeout = Duration(seconds: 20);
  static const _ttlCorto = Duration(minutes: 4);
  static const _ttlLargo = Duration(minutes: 15);

  final Map<String, _EntradaCache> _cache = {};
  final Map<String, Future<Object?>> _enCurso = {};

  bool get configurado => _client != null;

  SupabaseClient get cliente {
    final c = _client;
    if (c == null) throw const BackendNoConfigurado();
    return c;
  }

  /// Borra la caché en memoria (se usa al deslizar para actualizar).
  void limpiarCache() {
    _cache.clear();
  }

  Future<T> _conCache<T>(String clave, Duration ttl, Future<T> Function() cargar) {
    final hit = _cache[clave];
    if (hit != null && hit.vigente && hit.valor is T) {
      return Future<T>.value(hit.valor as T);
    }
    final activo = _enCurso[clave];
    if (activo != null) {
      return activo.then((v) => v as T);
    }
    final futuro = cargar().then((valor) {
      if (_cache.length > 80) _cache.clear();
      _cache[clave] = _EntradaCache(valor, DateTime.now().add(ttl));
      return valor;
    });
    _enCurso[clave] = futuro;
    return futuro.whenComplete(() => _enCurso.remove(clave));
  }

  Future<List<Map<String, dynamic>>> _lista(String fn, Map<String, dynamic> params) async {
    final res = await cliente.rpc(fn, params: _limpiar(params)).timeout(_timeout);
    return leerListaMapas(res);
  }

  Future<Map<String, dynamic>> _objeto(String fn, Map<String, dynamic> params) async {
    final res = await cliente.rpc(fn, params: _limpiar(params)).timeout(_timeout);
    return leerMapa(res);
  }

  static Map<String, dynamic> _limpiar(Map<String, dynamic> p) {
    final r = Map<String, dynamic>.of(p)..removeWhere((_, v) => v == null);
    return r;
  }

  // ----- Catálogo -----------------------------------------------------------
  Future<EstadoDatos> estadoDatos() => _conCache(
    'estado_datos',
    _ttlCorto,
    () async => EstadoDatos.fromJson(await _objeto('estado_datos', {})),
  );

  Future<List<Categoria>> categorias() => _conCache('categorias', _ttlLargo, () async {
    final res = await cliente.from('categorias').select().order('orden').timeout(_timeout);
    return leerListaMapas(res).map(Categoria.fromJson).toList();
  });

  Future<List<ProductoResumen>> buscarProductos({
    String? texto,
    int? categoriaId,
    double? lat,
    double? lng,
    int radioKm = 10,
    String orden = 'relevancia',
    int limite = 30,
    int offset = 0,
  }) async {
    final filas = await _lista('buscar_productos', {
      'p_q': texto,
      'p_categoria': categoriaId,
      'p_lat': lat,
      'p_lng': lng,
      'p_radio_km': radioKm,
      'p_orden': orden,
      'p_limite': limite,
      'p_offset': offset,
    });
    return filas.map(ProductoResumen.fromJson).toList();
  }

  Future<ProductoResumen?> productoPorEan(String ean) async {
    final filas = await _lista('producto_por_ean', {'p_ean': ean});
    if (filas.isEmpty) return null;
    return ProductoResumen.fromJson(filas.first);
  }

  Future<ProductoFicha?> productoFicha(int productoId) async {
    final j = await _objeto('producto_detalle', {'p_producto_id': productoId});
    if (j.isEmpty) return null;
    return ProductoFicha.fromJson(j);
  }

  Future<List<PrecioSucursal>> preciosCercanos({
    required int productoId,
    required double lat,
    required double lng,
    required int radioKm,
    int cantidad = 1,
    bool condicionales = false,
  }) async {
    final filas = await _lista('precios_cercanos', {
      'p_producto_id': productoId,
      'p_lat': lat,
      'p_lng': lng,
      'p_radio_km': radioKm,
      'p_cantidad': cantidad,
      'p_condicionales': condicionales,
      'p_limite': 80,
    });
    return filas.map(PrecioSucursal.fromJson).toList();
  }

  Future<List<PrecioCadena>> preciosPorCadena(int productoId, {int cantidad = 1, bool condicionales = false}) async {
    final filas = await _lista('precios_por_cadena', {
      'p_producto_id': productoId,
      'p_cantidad': cantidad,
      'p_condicionales': condicionales,
    });
    return filas.map(PrecioCadena.fromJson).toList();
  }

  Future<List<PuntoHistorial>> historial(int productoId, {String ambito = 'AR', int dias = 180}) async {
    final filas = await _lista('historial_producto', {'p_producto_id': productoId, 'p_ambito': ambito, 'p_dias': dias});
    return filas.map(PuntoHistorial.fromJson).toList();
  }

  Future<MejorPrecio?> mejorPrecio(int productoId, {double? lat, double? lng, int? radioKm}) async {
    final filas = await _lista('mejor_precio_para', {
      'p_producto_id': productoId,
      'p_lat': lat,
      'p_lng': lng,
      'p_radio_km': radioKm ?? 10,
    });
    if (filas.isEmpty) return null;
    return MejorPrecio.fromJson(filas.first);
  }

  Future<List<ProductoResumen>> resumenProductos(List<int> ids) async {
    if (ids.isEmpty) return const [];
    final res = await cliente.from('productos_resumen').select().inFilter('producto_id', ids).timeout(_timeout);
    return leerListaMapas(res).map(ProductoResumen.fromJson).toList();
  }

  // ----- Comercios ----------------------------------------------------------
  Future<List<Sucursal>> sucursalesCercanas({
    required double lat,
    required double lng,
    required int radioKm,
    int? comercioId,
  }) async {
    final filas = await _lista('sucursales_cercanas', {
      'p_lat': lat,
      'p_lng': lng,
      'p_radio_km': radioKm,
      'p_comercio_id': comercioId,
      'p_limite': 400,
    });
    return filas.map(Sucursal.fromJson).toList();
  }

  Future<List<Oferta>> ofertasDeSucursal(int sucursalId) async {
    final filas = await _lista('sucursal_ofertas', {'p_sucursal_id': sucursalId, 'p_limite': 40});
    return filas
        .map(
          (j) => Oferta.fromJson({
            ...j,
            'producto_id': j['producto_id'],
            'comercio_id': 0,
            'comercio': '',
            'sucursal_id': sucursalId,
          }),
        )
        .toList();
  }

  // ----- Ofertas, radar y canasta --------------------------------------------
  Future<List<Oferta>> buscarOfertas({
    String? texto,
    int? categoriaId,
    int? comercioId,
    double? lat,
    double? lng,
    int radioKm = 10,
    double descuentoMin = 0,
    String? tipo,
    bool soloReales = false,
    bool condicionales = true,
    String orden = 'descuento',
    int limite = 40,
    int offset = 0,
  }) {
    final latKey = lat?.toStringAsFixed(2);
    final lngKey = lng?.toStringAsFixed(2);
    final clave =
        'ofertas:$texto:$categoriaId:$comercioId:$latKey:$lngKey:$radioKm:${descuentoMin.round()}:$tipo:$soloReales:$condicionales:$orden:$limite:$offset';
    return _conCache(clave, _ttlCorto, () async {
      final filas = await _lista('buscar_ofertas', {
        'p_q': texto,
        'p_categoria': categoriaId,
        'p_comercio_id': comercioId,
        'p_lat': lat,
        'p_lng': lng,
        'p_radio_km': radioKm,
        'p_descuento_min': descuentoMin,
        'p_tipo': tipo,
        'p_solo_reales': soloReales,
        'p_condicionales': condicionales,
        'p_orden': orden,
        'p_limite': limite,
        'p_offset': offset,
      });
      return filas.map(Oferta.fromJson).toList();
    });
  }

  Future<DatosRadar> radar({double? lat, double? lng, int radioKm = 10}) {
    final clave = 'radar:${lat?.toStringAsFixed(2)}:${lng?.toStringAsFixed(2)}:$radioKm';
    return _conCache(clave, _ttlCorto, () async {
      final j = await _objeto('radar_oportunidades', {'p_lat': lat, 'p_lng': lng, 'p_radio_km': radioKm, 'p_limite': 12});
      return DatosRadar.fromJson(j);
    });
  }

  Future<ResultadoCanasta> compararCanasta({
    required List<ItemLista> items,
    double? lat,
    double? lng,
    int radioKm = 10,
    bool condicionales = false,
  }) async {
    final j = await _objeto('comparar_canasta', {
      'p_items': items.map((e) => {'producto_id': e.producto.id, 'cantidad': e.cantidad}).toList(),
      'p_lat': lat,
      'p_lng': lng,
      'p_radio_km': radioKm,
      'p_condicionales': condicionales,
      'p_limite': 40,
    });
    return ResultadoCanasta.fromJson(j);
  }

  // ----- Tiendas online, gangas y promos del día -------------------------------
  Future<List<Tienda>> tiendas() => _conCache('tiendas', _ttlLargo, () async {
    final res = await cliente.from('tiendas').select().order('orden').timeout(_timeout);
    return leerListaMapas(res).map(Tienda.fromJson).where((t) => t.id.isNotEmpty).toList();
  });

  Future<GangasDelDia> gangasDelDia({int porRubro = 12}) => _conCache(
    'gangas:$porRubro',
    _ttlCorto,
    () async => GangasDelDia.fromJson(await _objeto('gangas_del_dia', {'p_por_rubro': porRubro})),
  );

  Future<List<PromoDelDia>> promosDelDia({int limite = 30}) => _conCache(
    'promos:$limite',
    _ttlCorto,
    () async => (await _lista('promos_del_dia', {'p_limite': limite})).map(PromoDelDia.fromJson).toList(),
  );

  /// Foto de Precios Claros (u otra tienda) por código de barras, para completar resultados sin foto.
  Future<Map<String, String>> fotosPorEan(List<String> eans) async {
    if (eans.isEmpty) return const {};
    final res = await cliente
        .from('productos')
        .select('ean, imagen_url')
        .inFilter('ean', eans.take(60).toList())
        .not('imagen_url', 'is', null)
        .timeout(_timeout);
    return {
      for (final m in leerListaMapas(res))
        if (leerTexto(m['ean']) != null && leerTexto(m['imagen_url']) != null)
          leerTexto(m['ean'])!: leerTexto(m['imagen_url'])!,
    };
  }

  // ----- Tiendas online (Mercado Libre por Edge Function) --------------------
  Future<List<PrecioOnline>> buscarOnline(String texto) async {
    final res = await cliente.functions
        .invoke('mercadolibre-buscar', body: {'q': texto, 'limite': 10})
        .timeout(_timeout);
    final data = leerMapa(res.data);
    if (data['configurado'] == false) return const [];
    return leerListaMapas(data['resultados']).map(PrecioOnline.fromJson).toList();
  }

  // ----- Usuario --------------------------------------------------------------
  User? get usuario => _client?.auth.currentUser;
  bool get conSesion => _client?.auth.currentSession != null;

  /// Sesión anónima: permite guardar alertas en el servidor sin pedir email.
  Future<bool> asegurarSesion() async {
    final c = _client;
    if (c == null) return false;
    if (c.auth.currentSession != null) return true;
    try {
      await c.auth.signInAnonymously().timeout(_timeout);
      return c.auth.currentSession != null;
    } catch (_) {
      return false;
    }
  }

  Future<void> enviarCodigoEmail(String email) async {
    await cliente.auth.signInWithOtp(email: email.trim(), emailRedirectTo: Env.authRedirect);
  }

  Future<void> verificarCodigoEmail(String email, String codigo) async {
    await cliente.auth.verifyOTP(type: OtpType.email, email: email.trim(), token: codigo.trim());
  }

  Future<void> cerrarSesion() async => cliente.auth.signOut();

  Future<void> sincronizarFavorito(int productoId, bool favorito) async {
    if (!conSesion) return;
    if (favorito) {
      await cliente.from('favoritos').upsert({'producto_id': productoId}, onConflict: 'user_id,producto_id');
    } else {
      await cliente.from('favoritos').delete().eq('producto_id', productoId);
    }
  }

  Future<List<int>> favoritosRemotos() async {
    if (!conSesion) return const [];
    final res = await cliente.from('favoritos').select('producto_id');
    return leerListaMapas(res).map((e) => leerInt(e['producto_id'])).whereType<int>().toList();
  }

  /// Guarda o actualiza una alerta en el servidor (para recibir push). Devuelve su id remoto.
  Future<String?> guardarAlertaRemota(Alerta a) async {
    if (!conSesion) return null;
    final datos = {
      'producto_id': a.producto.id,
      'tipo': tipoAlertaSql(a.tipo),
      'precio_objetivo': a.precioObjetivo,
      'porcentaje': a.porcentaje,
      'lat': a.lat,
      'lng': a.lng,
      'radio_km': a.radioKm,
      'activa': a.activa,
      'ultimo_precio': a.ultimoPrecio,
    };
    if (a.remotaId != null) {
      await cliente.from('alertas').update(datos).eq('id', a.remotaId!);
      return a.remotaId;
    }
    final res = await cliente.from('alertas').insert(datos).select('id').single();
    return leerTexto(res['id']);
  }

  Future<void> borrarAlertaRemota(String remotaId) async {
    if (!conSesion) return;
    await cliente.from('alertas').delete().eq('id', remotaId);
  }

  Future<String?> guardarListaRemota(ListaCompras l) async {
    if (!conSesion) return null;
    String? id = l.remotaId;
    if (id == null) {
      final res = await cliente.from('listas_compras').insert({'nombre': l.nombre}).select('id').single();
      id = leerTexto(res['id']);
    } else {
      await cliente.from('listas_compras').update({'nombre': l.nombre}).eq('id', id);
    }
    if (id == null) return null;
    await cliente.from('lista_items').delete().eq('lista_id', id);
    if (l.items.isNotEmpty) {
      await cliente
          .from('lista_items')
          .insert(l.items.map((e) => {'lista_id': id, 'producto_id': e.producto.id, 'cantidad': e.cantidad}).toList());
    }
    return id;
  }

  Future<void> borrarListaRemota(String remotaId) async {
    if (!conSesion) return;
    await cliente.from('listas_compras').delete().eq('id', remotaId);
  }

  Future<void> registrarDispositivo(String token, String plataforma) async {
    if (!conSesion) return;
    await cliente.rpc('registrar_dispositivo', params: {'p_token': token, 'p_plataforma': plataforma});
  }
}

/// Servicios públicos externos que no requieren credenciales.
class ServiciosExternos {
  ServiciosExternos({http.Client? cliente}) : _http = cliente ?? http.Client();

  final http.Client _http;
  final Map<String, String?> _cacheFotosOff = {};

  /// Localidades oficiales (API Georef del Estado argentino).
  Future<List<Localidad>> buscarLocalidades(String texto) async {
    final q = texto.trim();
    if (q.length < 3) return const [];
    final uri = Uri.https('apis.datos.gob.ar', '/georef/api/localidades', {
      'nombre': q,
      'max': '15',
      'aplanar': 'true',
      'campos': 'id,nombre,centroide,provincia.nombre,departamento.nombre',
    });
    final res = await _http.get(uri, headers: {'User-Agent': Env.userAgent}).timeout(const Duration(seconds: 12));
    if (res.statusCode != 200) throw http.ClientException('Georef respondió ${res.statusCode}', uri);
    final j = jsonDecode(utf8.decode(res.bodyBytes));
    return leerListaMapas(leerMapa(j)['localidades']).map(Localidad.fromGeoref).where((l) => l.lat != 0).toList();
  }

  /// Foto del producto por código de barras (Open Food Facts, contenido abierto).
  /// Cachea aciertos y fallos en memoria y prioriza la versión liviana para cargar más rápido.
  Future<String?> imagenOpenFoodFacts(String ean) async {
    if (_cacheFotosOff.containsKey(ean)) return _cacheFotosOff[ean];
    final uri = Uri.https('world.openfoodfacts.org', '/api/v2/product/$ean.json', {
      'fields': 'image_front_small_url,image_front_url,image_url',
    });
    try {
      final res = await _http.get(uri, headers: {'User-Agent': Env.userAgent}).timeout(const Duration(seconds: 5));
      if (res.statusCode != 200) {
        _cacheFotosOff[ean] = null;
        return null;
      }
      final p = leerMapa(leerMapa(jsonDecode(utf8.decode(res.bodyBytes)))['product']);
      final url = leerTexto(p['image_front_small_url']) ?? leerTexto(p['image_front_url']) ?? leerTexto(p['image_url']);
      final valida = url != null && url.startsWith('https://') ? url : null;
      _cacheFotosOff[ean] = valida;
      return valida;
    } catch (_) {
      return null;
    }
  }
}
