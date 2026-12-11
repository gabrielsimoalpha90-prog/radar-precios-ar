import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

/// Cabeceras HTTP tipo navegador móvil para que los CDN de tiendas (VTEX, Magento, Shopify)
/// no bloqueen ni limiten las descargas de imágenes desde Flutter.
const Map<String, String> headersImagen = {
  'User-Agent':
      'Mozilla/5.0 (Linux; Android 14; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) '
      'Chrome/131.0 Mobile Safari/537.36 RadarDePreciosAR/1.2',
  'Accept': 'image/webp,image/avif,image/jpeg,image/png,image/*;q=0.8',
};

/// Ajusta dinámicamente el tamaño pedido al CDN según el tamaño visual del widget
/// para descargar hasta 4x menos datos en miniaturas.
String optimizarUrlImagen(String url, {required int anchoPx}) {
  if (!url.startsWith('http')) return url;
  final objetivo = anchoPx <= 160 ? 240 : (anchoPx <= 280 ? 360 : 500);

  // VTEX: /arquivos/ids/123456-500-500/foto.jpg → /arquivos/ids/123456-240-240/foto.jpg
  if (url.contains('/arquivos/ids/')) {
    return url.replaceFirstMapped(
      RegExp(r'/arquivos/ids/(\d+)(?:-\d+-\d+)?/'),
      (m) => '/arquivos/ids/${m[1]}-$objetivo-$objetivo/',
    );
  }

  // Shopify CDN: agrega width= para servir miniatura optimizada.
  if (url.contains('cdn.shopify.com') && !url.contains('width=')) {
    final sep = url.contains('?') ? '&' : '?';
    return '$url${sep}width=$objetivo';
  }

  return url;
}

/// Caché en disco liviana (sin dependencias externas) para imágenes de productos.
/// Guarda archivos en el directorio temporal del sistema con vencimiento de 7 días.
class CacheDiscoImagenes {
  CacheDiscoImagenes._();
  static final CacheDiscoImagenes instancia = CacheDiscoImagenes._();

  final http.Client _http = http.Client();
  final Map<String, Future<File?>> _enCurso = {};
  final Set<String> _fallidas = {};
  Directory? _dir;

  static const _ttl = Duration(days: 7);
  static bool get _deshabilitado => kIsWeb || Platform.environment.containsKey('FLUTTER_TEST');
  static const _maxArchivos = 600;

  Future<Directory?> _directorio() async {
    if (_deshabilitado) return null;
    if (_dir != null) return _dir;
    try {
      final d = Directory('${Directory.systemTemp.path}${Platform.pathSeparator}radar_img_cache_v1');
      if (!await d.exists()) await d.create(recursive: true);
      _dir = d;
      return d;
    } catch (_) {
      return null;
    }
  }

  /// Hash FNV-1a de 64 bits (rápido y determinista, sin paquetes extra).
  static String _clave(String url) {
    var h = 0xcbf29ce484222325;
    for (var i = 0; i < url.length; i++) {
      h ^= url.codeUnitAt(i);
      h = (h * 0x100000001b3) & 0x7fffffffffffffff;
    }
    return h.toRadixString(16);
  }

  /// Devuelve el archivo en caché si ya existe y es válido (sin bloquear red).
  Future<File?> obtenerEnDisco(String url) async {
    if (_deshabilitado || _fallidas.contains(url)) return null;
    try {
      final d = await _directorio();
      if (d == null) return null;
      final f = File('${d.path}${Platform.pathSeparator}${_clave(url)}.img');
      if (!await f.exists()) return null;
      final stat = await f.stat();
      if (stat.size <= 0 || DateTime.now().difference(stat.modified) > _ttl) {
        unawaited(f.delete().catchError((_) => f));
        return null;
      }
      return f;
    } catch (_) {
      return null;
    }
  }

  /// Descarga y guarda en disco en segundo plano (deduplicando descargas simultáneas).
  Future<File?> descargarYGuardar(String url) {
    if (_deshabilitado || _fallidas.contains(url)) return Future.value(null);
    return _enCurso.putIfAbsent(url, () async {
      try {
        final existente = await obtenerEnDisco(url);
        if (existente != null) return existente;
        final d = await _directorio();
        if (d == null) return null;
        final res = await _http.get(Uri.parse(url), headers: headersImagen).timeout(const Duration(seconds: 7));
        if (res.statusCode != 200 || res.bodyBytes.length < 64) {
          _fallidas.add(url);
          return null;
        }
        final f = File('${d.path}${Platform.pathSeparator}${_clave(url)}.img');
        await f.writeAsBytes(res.bodyBytes, flush: false);
        return f;
      } catch (_) {
        _fallidas.add(url);
        return null;
      } finally {
        _enCurso.remove(url);
      }
    });
  }

  bool falloReciente(String url) => _fallidas.contains(url);

  /// Limpia archivos vencidos o excedentes al iniciar la app.
  Future<void> limpiarAntiguas() async {
    if (_deshabilitado) return;
    try {
      final d = await _directorio();
      if (d == null) return;
      final ahora = DateTime.now();
      final archivos = <(File, DateTime)>[];
      await for (final e in d.list()) {
        if (e is! File) continue;
        final st = await e.stat();
        if (ahora.difference(st.modified) > _ttl || st.size == 0) {
          unawaited(e.delete().catchError((_) => e));
        } else {
          archivos.add((e, st.modified));
        }
      }
      if (archivos.length > _maxArchivos) {
        archivos.sort((a, b) => a.$2.compareTo(b.$2));
        for (final viejo in archivos.take(archivos.length - _maxArchivos)) {
          unawaited(viejo.$1.delete().catchError((_) => viejo.$1));
        }
      }
    } catch (_) {}
  }
}
