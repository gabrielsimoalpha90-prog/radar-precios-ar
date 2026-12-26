import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

/// Datos guardados en el teléfono: funcionan aunque no haya sesión ni conexión.
class AlmacenLocal {
  AlmacenLocal(this._prefs);

  final SharedPreferences _prefs;

  static const _kFavoritos = 'favoritos_v1';
  static const _kListas = 'listas_v1';
  static const _kListaActiva = 'lista_activa_v1';
  static const _kAlertas = 'alertas_v1';
  static const _kUbicacion = 'ubicacion_v1';
  static const _kTema = 'tema_v1';
  static const _kRadio = 'radio_km_v1';
  static const _kCondicionales = 'condicionales_v1';
  static const _kBusquedas = 'busquedas_v1';
  static const _kOnboarding = 'onboarding_v1';
  static const _kVistaGrilla = 'vista_grilla_v1';

  // ---- Favoritos ------------------------------------------------------------
  Map<int, ProductoResumen> favoritos() {
    final raw = _prefs.getString(_kFavoritos);
    if (raw == null) return {};
    try {
      final lista = leerListaMapas(jsonDecode(raw));
      return {for (final j in lista) leerInt(j['producto_id']) ?? 0: ProductoResumen.fromJson(j)}..remove(0);
    } catch (_) {
      return {};
    }
  }

  Future<void> guardarFavoritos(Map<int, ProductoResumen> favs) =>
      _prefs.setString(_kFavoritos, jsonEncode(favs.values.map((e) => e.toJson()).toList()));

  // ---- Listas -----------------------------------------------------------------
  List<ListaCompras> listas() {
    final raw = _prefs.getString(_kListas);
    if (raw == null) return [];
    try {
      return leerListaMapas(jsonDecode(raw)).map(ListaCompras.fromJson).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> guardarListas(List<ListaCompras> listas) =>
      _prefs.setString(_kListas, jsonEncode(listas.map((e) => e.toJson()).toList()));

  String? listaActiva() => _prefs.getString(_kListaActiva);
  Future<void> guardarListaActiva(String id) => _prefs.setString(_kListaActiva, id);

  // ---- Alertas ------------------------------------------------------------------
  List<Alerta> alertas() {
    final raw = _prefs.getString(_kAlertas);
    if (raw == null) return [];
    try {
      return leerListaMapas(jsonDecode(raw)).map(Alerta.fromJson).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> guardarAlertas(List<Alerta> alertas) =>
      _prefs.setString(_kAlertas, jsonEncode(alertas.map((e) => e.toJson()).toList()));

  // ---- Ubicación y ajustes ------------------------------------------------------
  Map<String, dynamic>? ubicacion() {
    final raw = _prefs.getString(_kUbicacion);
    if (raw == null) return null;
    try {
      return leerMapa(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  Future<void> guardarUbicacion(Map<String, dynamic>? u) =>
      u == null ? _prefs.remove(_kUbicacion) : _prefs.setString(_kUbicacion, jsonEncode(u));

  String tema() => _prefs.getString(_kTema) ?? 'sistema';
  Future<void> guardarTema(String t) => _prefs.setString(_kTema, t);

  int radioKm() => _prefs.getInt(_kRadio) ?? 10;
  Future<void> guardarRadioKm(int r) => _prefs.setInt(_kRadio, r);

  bool incluirCondicionales() => _prefs.getBool(_kCondicionales) ?? false;
  Future<void> guardarIncluirCondicionales(bool v) => _prefs.setBool(_kCondicionales, v);

  bool onboardingVisto() => _prefs.getBool(_kOnboarding) ?? false;
  Future<void> marcarOnboardingVisto() => _prefs.setBool(_kOnboarding, true);

  List<String> busquedasRecientes() => _prefs.getStringList(_kBusquedas) ?? const [];

  Future<void> agregarBusqueda(String q) {
    final t = q.trim();
    if (t.isEmpty) return Future.value();
    final l = [t, ...busquedasRecientes().where((e) => e.toLowerCase() != t.toLowerCase())].take(8).toList();
    return _prefs.setStringList(_kBusquedas, l);
  }

  Future<void> borrarBusquedas() => _prefs.remove(_kBusquedas);

  // Favoritos de tiendas online (productos que no están en Precios Claros).
  static const _kFavoritosOnline = 'favoritos_online_v1';
  static const _kExperimentales = 'tiendas_experimentales_v1';
  static const _kModoBusqueda = 'modo_busqueda_v1';

  List<Map<String, dynamic>> favoritosOnline() {
    final raw = _prefs.getString(_kFavoritosOnline);
    if (raw == null) return const [];
    try {
      return leerListaMapas(jsonDecode(raw));
    } catch (_) {
      return const [];
    }
  }

  Future<void> guardarFavoritosOnline(List<Map<String, dynamic>> favs) =>
      _prefs.setString(_kFavoritosOnline, jsonEncode(favs));

  bool tiendasExperimentales() => _prefs.getBool(_kExperimentales) ?? false;
  Future<void> guardarTiendasExperimentales(bool v) => _prefs.setBool(_kExperimentales, v);

  /// 'cerca' (precios oficiales de góndola) o 'online' (tiendas online).
  String modoBusqueda() => _prefs.getString(_kModoBusqueda) ?? 'cerca';
  Future<void> guardarModoBusqueda(String m) => _prefs.setString(_kModoBusqueda, m);

  /// Resultados en cuadrícula con fotos grandes (true) o en lista (false).
  bool vistaGrilla() => _prefs.getBool(_kVistaGrilla) ?? true;
  Future<void> guardarVistaGrilla(bool v) => _prefs.setBool(_kVistaGrilla, v);
}
