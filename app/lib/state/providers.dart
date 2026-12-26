import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/env.dart';
import '../data/almacen_local.dart';
import '../data/api.dart';
import '../data/gangas.dart';
import '../data/models.dart';
import '../data/tiendas.dart';
import '../services/push.dart';
import '../services/ubicacion.dart';

// ---------------------------------------------------------------------------
// Dependencias base (se sobrescriben en main.dart)
// ---------------------------------------------------------------------------
final almacenProvider = Provider<AlmacenLocal>((ref) => throw UnimplementedError('almacenProvider'));

final apiProvider = Provider<ApiRadar>((ref) {
  SupabaseClient? cliente;
  if (Env.backendConfigurado) {
    try {
      cliente = Supabase.instance.client;
    } catch (_) {
      cliente = null;
    }
  }
  return ApiRadar(cliente);
});

final externosProvider = Provider<ServiciosExternos>((ref) => ServiciosExternos());
final servicioUbicacionProvider = Provider<ServicioUbicacion>((ref) => const ServicioUbicacion());
final pushProvider = Provider<ServicioPush>((ref) {
  final s = ServicioPush(ref.watch(apiProvider));
  ref.onDispose(s.dispose);
  return s;
});

/// Pestaña seleccionada en la navegación inferior.
final pestanaProvider = StateProvider<int>((ref) => 0);

// ---------------------------------------------------------------------------
// Ajustes
// ---------------------------------------------------------------------------
const radiosDisponibles = [5, 10, 25, 50, 100];

class Ajustes {
  const Ajustes({required this.tema, required this.radioKm, required this.incluirCondicionales});

  final ThemeMode tema;
  final int radioKm;
  final bool incluirCondicionales;

  Ajustes copyWith({ThemeMode? tema, int? radioKm, bool? incluirCondicionales}) => Ajustes(
    tema: tema ?? this.tema,
    radioKm: radioKm ?? this.radioKm,
    incluirCondicionales: incluirCondicionales ?? this.incluirCondicionales,
  );
}

class AjustesController extends StateNotifier<Ajustes> {
  AjustesController(this._almacen)
    : super(
        Ajustes(
          tema: _temaDesde(_almacen.tema()),
          radioKm: radiosDisponibles.contains(_almacen.radioKm()) ? _almacen.radioKm() : 10,
          incluirCondicionales: _almacen.incluirCondicionales(),
        ),
      );

  final AlmacenLocal _almacen;

  static ThemeMode _temaDesde(String s) => switch (s) {
    'claro' => ThemeMode.light,
    'oscuro' => ThemeMode.dark,
    _ => ThemeMode.system,
  };

  void cambiarTema(ThemeMode t) {
    state = state.copyWith(tema: t);
    _almacen.guardarTema(switch (t) {
      ThemeMode.light => 'claro',
      ThemeMode.dark => 'oscuro',
      ThemeMode.system => 'sistema',
    });
  }

  void cambiarRadio(int km) {
    if (!radiosDisponibles.contains(km)) return;
    state = state.copyWith(radioKm: km);
    _almacen.guardarRadioKm(km);
  }

  void cambiarCondicionales(bool v) {
    state = state.copyWith(incluirCondicionales: v);
    _almacen.guardarIncluirCondicionales(v);
  }
}

final ajustesProvider = StateNotifierProvider<AjustesController, Ajustes>(
  (ref) => AjustesController(ref.watch(almacenProvider)),
);

// ---------------------------------------------------------------------------
// Ubicación (GPS o localidad elegida a mano)
// ---------------------------------------------------------------------------
enum OrigenUbicacion { ninguna, gps, manual }

class EstadoUbicacion {
  const EstadoUbicacion({
    this.lat,
    this.lng,
    this.etiqueta,
    this.origen = OrigenUbicacion.ninguna,
    this.cargando = false,
    this.error,
    this.irAAjustes = false,
    this.activarServicio = false,
  });

  final double? lat;
  final double? lng;
  final String? etiqueta;
  final OrigenUbicacion origen;
  final bool cargando;
  final String? error;
  final bool irAAjustes;
  final bool activarServicio;

  bool get disponible => lat != null && lng != null;

  String get descripcion {
    if (!disponible) return 'Sin ubicación';
    if (etiqueta != null && etiqueta!.isNotEmpty) return etiqueta!;
    return origen == OrigenUbicacion.gps ? 'Tu ubicación actual' : 'Ubicación elegida';
  }
}

class UbicacionController extends StateNotifier<EstadoUbicacion> {
  UbicacionController(this._almacen, this._servicio) : super(const EstadoUbicacion()) {
    final guardada = _almacen.ubicacion();
    if (guardada != null) {
      state = EstadoUbicacion(
        lat: leerDouble(guardada['lat']),
        lng: leerDouble(guardada['lng']),
        etiqueta: leerTexto(guardada['etiqueta']),
        origen: leerTexto(guardada['origen']) == 'manual' ? OrigenUbicacion.manual : OrigenUbicacion.gps,
      );
    }
  }

  final AlmacenLocal _almacen;
  final ServicioUbicacion _servicio;

  Future<bool> usarGps() async {
    state = EstadoUbicacion(
      lat: state.lat,
      lng: state.lng,
      etiqueta: state.etiqueta,
      origen: state.origen,
      cargando: true,
    );
    final r = await _servicio.obtener();
    switch (r) {
      case GpsOk(:final lat, :final lng):
        state = EstadoUbicacion(lat: lat, lng: lng, etiqueta: 'Tu ubicación actual', origen: OrigenUbicacion.gps);
        await _almacen.guardarUbicacion({'lat': lat, 'lng': lng, 'etiqueta': null, 'origen': 'gps'});
        return true;
      case GpsError(:final mensaje, :final irAAjustes, :final activarServicio):
        state = EstadoUbicacion(
          lat: state.lat,
          lng: state.lng,
          etiqueta: state.etiqueta,
          origen: state.origen,
          error: mensaje,
          irAAjustes: irAAjustes,
          activarServicio: activarServicio,
        );
        return false;
    }
  }

  Future<void> elegir(Localidad l) async {
    state = EstadoUbicacion(lat: l.lat, lng: l.lng, etiqueta: l.etiqueta, origen: OrigenUbicacion.manual);
    await _almacen.guardarUbicacion({'lat': l.lat, 'lng': l.lng, 'etiqueta': l.etiqueta, 'origen': 'manual'});
  }

  Future<void> olvidar() async {
    state = const EstadoUbicacion();
    await _almacen.guardarUbicacion(null);
  }

  Future<void> abrirAjustes() =>
      state.activarServicio ? _servicio.abrirAjustesUbicacion() : _servicio.abrirAjustesApp();
}

final ubicacionProvider = StateNotifierProvider<UbicacionController, EstadoUbicacion>(
  (ref) => UbicacionController(ref.watch(almacenProvider), ref.watch(servicioUbicacionProvider)),
);

// ---------------------------------------------------------------------------
// Datos remotos (mantenidos en memoria para navegación instantánea)
// ---------------------------------------------------------------------------
final estadoDatosProvider = FutureProvider<EstadoDatos>((ref) => ref.watch(apiProvider).estadoDatos());

final categoriasProvider = FutureProvider<List<Categoria>>((ref) => ref.watch(apiProvider).categorias());

final radarProvider = FutureProvider<DatosRadar>((ref) {
  final u = ref.watch(ubicacionProvider.select((u) => (u.lat, u.lng)));
  final radio = ref.watch(ajustesProvider.select((a) => a.radioKm));
  return ref.watch(apiProvider).radar(lat: u.$1, lng: u.$2, radioKm: radio);
});

// ---------------------------------------------------------------------------
// Favoritos (en el teléfono + espejo en el servidor si hay sesión)
// ---------------------------------------------------------------------------
class FavoritosController extends StateNotifier<Map<int, ProductoResumen>> {
  FavoritosController(this._almacen, this._api) : super(_almacen.favoritos());

  final AlmacenLocal _almacen;
  final ApiRadar _api;

  bool es(int id) => state.containsKey(id);

  Future<void> alternar(ProductoResumen p) async {
    final nuevo = Map<int, ProductoResumen>.of(state);
    final agregar = !nuevo.containsKey(p.id);
    if (agregar) {
      nuevo[p.id] = p;
    } else {
      nuevo.remove(p.id);
    }
    state = nuevo;
    await _almacen.guardarFavoritos(nuevo);
    try {
      await _api.sincronizarFavorito(p.id, agregar);
    } catch (_) {
      // Sin conexión: queda guardado en el teléfono.
    }
  }

  /// Refresca nombre e imagen de los favoritos con datos del servidor.
  Future<void> refrescar() async {
    if (state.isEmpty || !_api.configurado) return;
    try {
      final actuales = await _api.resumenProductos(state.keys.toList());
      final nuevo = Map<int, ProductoResumen>.of(state);
      for (final p in actuales) {
        nuevo[p.id] = p;
      }
      state = nuevo;
      await _almacen.guardarFavoritos(nuevo);
    } catch (_) {}
  }
}

final favoritosProvider = StateNotifierProvider<FavoritosController, Map<int, ProductoResumen>>(
  (ref) => FavoritosController(ref.watch(almacenProvider), ref.watch(apiProvider)),
);

// ---------------------------------------------------------------------------
// Listas de compras
// ---------------------------------------------------------------------------
class EstadoListas {
  const EstadoListas({required this.listas, required this.activaId});

  final List<ListaCompras> listas;
  final String activaId;

  ListaCompras get activa => listas.firstWhere((l) => l.id == activaId, orElse: () => listas.first);
}

class ListasController extends StateNotifier<EstadoListas> {
  ListasController(this._almacen, this._api) : super(_inicial(_almacen));

  final AlmacenLocal _almacen;
  final ApiRadar _api;

  static EstadoListas _inicial(AlmacenLocal a) {
    var listas = a.listas();
    if (listas.isEmpty) {
      listas = [ListaCompras(id: DateTime.now().microsecondsSinceEpoch.toString(), nombre: 'Mi lista')];
    }
    final activa = a.listaActiva();
    return EstadoListas(listas: listas, activaId: listas.any((l) => l.id == activa) ? activa! : listas.first.id);
  }

  Future<void> _guardar(EstadoListas nuevo, {ListaCompras? sincronizar}) async {
    state = nuevo;
    await _almacen.guardarListas(nuevo.listas);
    await _almacen.guardarListaActiva(nuevo.activaId);
    if (sincronizar != null) {
      try {
        final remota = await _api.guardarListaRemota(sincronizar);
        if (remota != null && remota != sincronizar.remotaId) {
          final listas = state.listas.map((l) => l.id == sincronizar.id ? l.copyWith(remotaId: remota) : l).toList();
          state = EstadoListas(listas: listas, activaId: state.activaId);
          await _almacen.guardarListas(listas);
        }
      } catch (_) {}
    }
  }

  Future<void> _reemplazar(ListaCompras l) => _guardar(
    EstadoListas(listas: state.listas.map((x) => x.id == l.id ? l : x).toList(), activaId: state.activaId),
    sincronizar: l,
  );

  bool contiene(int productoId) => state.activa.items.any((i) => i.producto.id == productoId);

  Future<void> agregar(ProductoResumen p, {int cantidad = 1}) {
    final l = state.activa;
    final existe = l.items.indexWhere((i) => i.producto.id == p.id);
    final items = List<ItemLista>.of(l.items);
    if (existe >= 0) {
      items[existe] = items[existe].conCantidad(items[existe].cantidad + cantidad);
    } else {
      items.add(ItemLista(producto: p, cantidad: cantidad.clamp(1, 999)));
    }
    return _reemplazar(l.copyWith(items: items));
  }

  Future<void> cambiarCantidad(int productoId, int cantidad) {
    final l = state.activa;
    if (cantidad < 1) return quitar(productoId);
    return _reemplazar(
      l.copyWith(items: l.items.map((i) => i.producto.id == productoId ? i.conCantidad(cantidad) : i).toList()),
    );
  }

  Future<void> quitar(int productoId) {
    final l = state.activa;
    return _reemplazar(l.copyWith(items: l.items.where((i) => i.producto.id != productoId).toList()));
  }

  Future<void> vaciar() => _reemplazar(state.activa.copyWith(items: const []));

  Future<void> crear(String nombre) {
    final l = ListaCompras(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      nombre: nombre.trim().isEmpty ? 'Nueva lista' : nombre.trim(),
    );
    return _guardar(
      EstadoListas(listas: [...state.listas, l], activaId: l.id),
      sincronizar: l,
    );
  }

  Future<void> renombrar(String nombre) => _reemplazar(state.activa.copyWith(nombre: nombre.trim()));

  Future<void> activar(String id) => _guardar(EstadoListas(listas: state.listas, activaId: id));

  Future<void> borrarActiva() async {
    final borrada = state.activa;
    var listas = state.listas.where((l) => l.id != borrada.id).toList();
    if (listas.isEmpty) {
      listas = [ListaCompras(id: DateTime.now().microsecondsSinceEpoch.toString(), nombre: 'Mi lista')];
    }
    await _guardar(EstadoListas(listas: listas, activaId: listas.first.id));
    if (borrada.remotaId != null) {
      try {
        await _api.borrarListaRemota(borrada.remotaId!);
      } catch (_) {}
    }
  }
}

final listasProvider = StateNotifierProvider<ListasController, EstadoListas>(
  (ref) => ListasController(ref.watch(almacenProvider), ref.watch(apiProvider)),
);

// ---------------------------------------------------------------------------
// Alertas de precio
// ---------------------------------------------------------------------------
class AlertasController extends StateNotifier<List<Alerta>> {
  AlertasController(this._almacen, this._api) : super(_almacen.alertas());

  final AlmacenLocal _almacen;
  final ApiRadar _api;

  Future<void> _guardar(List<Alerta> l) async {
    state = l;
    await _almacen.guardarAlertas(l);
  }

  Future<void> crear(Alerta a) async {
    var alerta = a;
    await _guardar([alerta, ...state]);
    try {
      if (await _api.asegurarSesion()) {
        final remota = await _api.guardarAlertaRemota(alerta);
        if (remota != null) {
          alerta = alerta.copyWith(remotaId: remota);
          await _guardar(state.map((x) => x.id == alerta.id ? alerta : x).toList());
        }
      }
    } catch (_) {}
  }

  Future<void> alternar(String id) async {
    final l = state.map((x) => x.id == id ? x.copyWith(activa: !x.activa) : x).toList();
    await _guardar(l);
    final a = l.firstWhere((x) => x.id == id);
    try {
      await _api.guardarAlertaRemota(a);
    } catch (_) {}
  }

  Future<void> borrar(String id) async {
    final a = state.where((x) => x.id == id).firstOrNull;
    await _guardar(state.where((x) => x.id != id).toList());
    if (a?.remotaId != null) {
      try {
        await _api.borrarAlertaRemota(a!.remotaId!);
      } catch (_) {}
    }
  }
}

final alertasProvider = StateNotifierProvider<AlertasController, List<Alerta>>(
  (ref) => AlertasController(ref.watch(almacenProvider), ref.watch(apiProvider)),
);

/// Estado actual de cada alerta (consulta en paralelo para responder mucho más rápido).
class EstadoAlerta {
  const EstadoAlerta({required this.alerta, this.mejor, this.cumplida = false});
  final Alerta alerta;
  final MejorPrecio? mejor;
  final bool cumplida;
}

final estadoAlertasProvider = FutureProvider.autoDispose<List<EstadoAlerta>>((ref) async {
  final alertas = ref.watch(alertasProvider);
  final api = ref.watch(apiProvider);
  if (alertas.isEmpty) return const [];
  return Future.wait(
    alertas.map((a) async {
      MejorPrecio? mejor;
      try {
        mejor = await api.mejorPrecio(a.producto.id, lat: a.lat, lng: a.lng, radioKm: a.radioKm);
      } catch (_) {}
      var cumplida = false;
      if (mejor != null && a.activa) {
        switch (a.tipo) {
          case TipoAlerta.precioObjetivo:
            cumplida = a.precioObjetivo != null && mejor.precio <= a.precioObjetivo!;
          case TipoAlerta.baja:
            final base = a.ultimoPrecio;
            cumplida = base != null && mejor.precio <= base * (1 - (a.porcentaje ?? 10) / 100);
          case TipoAlerta.minimoHistorico:
            try {
              final h = await api.historial(a.producto.id, dias: 90);
              final previos = h.where((p) => p.fecha.isBefore(DateTime.now().subtract(const Duration(days: 1))));
              if (previos.isNotEmpty) {
                final min = previos.map((p) => p.precioMin).reduce((x, y) => x < y ? x : y);
                cumplida = mejor.precio < min;
              }
            } catch (_) {}
        }
      }
      return EstadoAlerta(alerta: a, mejor: mejor, cumplida: cumplida);
    }),
  );
});

// ---------------------------------------------------------------------------
// Tiendas online, gangas y promociones del día
// ---------------------------------------------------------------------------
final conectorTiendasProvider = Provider<ConectorTiendas>((ref) => ConectorTiendas());

/// Registro de tiendas del servidor (o la lista inicial si todavía no se pudo leer).
final tiendasProvider = FutureProvider<List<Tienda>>((ref) async {
  final api = ref.watch(apiProvider);
  if (!api.configurado) return tiendasIniciales;
  try {
    final l = await api.tiendas();
    return l.isEmpty ? tiendasIniciales : l;
  } catch (_) {
    return tiendasIniciales;
  }
});

/// Cómo se muestran los productos en búsquedas y categorías: cuadrícula con fotos grandes o lista.
final vistaGrillaProvider = StateProvider<bool>((ref) => ref.watch(almacenProvider).vistaGrilla());

final tiendasExperimentalesProvider = StateProvider<bool>((ref) => ref.watch(almacenProvider).tiendasExperimentales());

/// Tiendas que se consultan desde el celular.
final tiendasActivasProvider = FutureProvider<List<Tienda>>((ref) async {
  final todas = await ref.watch(tiendasProvider.future);
  final experimentales = ref.watch(tiendasExperimentalesProvider);
  return todas.where((t) => t.consultable && (t.activa || (experimentales && t.experimental))).toList();
});

final gangasProvider = FutureProvider<GangasDelDia>((ref) => ref.watch(apiProvider).gangasDelDia());

final promosDelDiaProvider = FutureProvider<List<PromoDelDia>>(
  (ref) => ref.watch(apiProvider).promosDelDia(),
);

class FavoritosOnlineController extends StateNotifier<List<FavoritoOnline>> {
  FavoritosOnlineController(this._almacen, this._ref)
    : super(_almacen.favoritosOnline().map(FavoritoOnline.fromJson).where((f) => f.sku.isNotEmpty).toList());

  final AlmacenLocal _almacen;
  final Ref _ref;

  bool contiene(String clave) => state.any((f) => f.clave == clave);

  Future<void> alternar(FavoritoOnline f) async {
    state = contiene(f.clave) ? state.where((x) => x.clave != f.clave).toList() : [f, ...state];
    await _guardar();
  }

  Future<void> quitar(String clave) async {
    state = state.where((x) => x.clave != clave).toList();
    await _guardar();
  }

  /// Consulta el precio de hoy en cada tienda y devuelve los que bajaron desde que se guardaron.
  Future<List<FavoritoOnline>> actualizarPrecios() async {
    if (state.isEmpty) return const [];
    final tiendas = {for (final t in await _ref.read(tiendasProvider.future)) t.id: t};
    final conector = _ref.read(conectorTiendasProvider);
    final nuevos = await Future.wait(
      state.map((f) async {
        final t = tiendas[f.tiendaId];
        if (t == null || !t.consultable) return f;
        try {
          final o = await conector
              .consultarProducto(t, sku: f.sku, ean: f.ean, nombre: f.nombre, url: f.url)
              .timeout(const Duration(seconds: 7));
          return o == null ? f : f.conPrecio(o.precio);
        } catch (_) {
          return f;
        }
      }),
    );
    if (!mounted) return const [];
    state = nuevos;
    await _guardar();
    return nuevos.where((f) => f.baja != null).toList();
  }

  Future<void> _guardar() => _almacen.guardarFavoritosOnline(state.map((f) => f.toJson()).toList());
}

final favoritosOnlineProvider = StateNotifierProvider<FavoritosOnlineController, List<FavoritoOnline>>(
  (ref) => FavoritosOnlineController(ref.watch(almacenProvider), ref),
);

/// Foto de Open Food Facts por código de barras (respaldo cuando ninguna tienda tiene foto).
final fotoPorEanProvider = FutureProvider.family<String?, String>(
  (ref, ean) => ref.watch(externosProvider).imagenOpenFoodFacts(ean),
);
