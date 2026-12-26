// Recorrido grabado de la app (video vertical 1080x1920, 30 cuadros por segundo).
// Corre la app real contra los datos reales de Supabase y las fotos de las tiendas, y manda cada
// cuadro a ffmpeg. Lo usa el workflow `video-recorrido` (rama temporal, no es parte de la app).
//
//   SALIDA=/carpeta flutter test video_recorrido/recorrido_test.dart --dart-define=SUPABASE_ANON_KEY=...
//
// Con DATOS=prueba usa los datos de ejemplo de test/fixtures (sirve para probar sin internet).
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:radar_precios_ar/data/almacen_local.dart';
import 'package:radar_precios_ar/data/api.dart';
import 'package:radar_precios_ar/features/shell/app_shell.dart';
import 'package:radar_precios_ar/main.dart';
import 'package:radar_precios_ar/state/providers.dart';
import 'package:radar_precios_ar/widgets/comunes.dart';
import 'package:radar_precios_ar/widgets/tarjeta_producto.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../test/pantallas_con_datos_test.dart' as prueba;

const _url = 'https://estcvpmrqingzmuztbfq.supabase.co';
const _clave = String.fromEnvironment('SUPABASE_ANON_KEY');

const _ancho = 1080;
const _alto = 1920;
const _dpr = 2.75; // 1080 / 2.75 = 392,7 puntos de ancho, como un teléfono común
const _ms = 33;

final _salida = Platform.environment['SALIDA'] ?? '/tmp/recorrido';
final _datosPrueba = Platform.environment['DATOS'] == 'prueba';

/// Punto donde "toca el dedo" (círculo semitransparente).
final _dedo = ValueNotifier<(Offset, double)?>(null);

class _Dedo extends StatelessWidget {
  const _Dedo({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.ltr,
    child: Stack(
      children: [
        child,
        IgnorePointer(
          child: ValueListenableBuilder(
            valueListenable: _dedo,
            builder: (_, d, _) => d == null
                ? const SizedBox.expand()
                : CustomPaint(size: Size.infinite, painter: _PintorDedo(d.$1, d.$2)),
          ),
        ),
      ],
    ),
  );
}

class _PintorDedo extends CustomPainter {
  _PintorDedo(this.centro, this.opacidad);
  final Offset centro;
  final double opacidad;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawCircle(centro, 22, Paint()..color = Colors.black.withValues(alpha: 0.28 * opacidad));
    canvas.drawCircle(
      centro,
      22,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.9 * opacidad)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(_PintorDedo old) => old.centro != centro || old.opacidad != opacidad;
}

class _Grabador {
  _Grabador(this.tester);
  final WidgetTester tester;
  Process? _ffmpeg;
  int cuadros = 0;
  Uint8List? _ultimo;
  final escenas = <Map<String, Object>>[];
  final _log = StringBuffer();

  Future<void> iniciar() async {
    Directory(_salida).createSync(recursive: true);
    await tester.runAsync(() async {
      _ffmpeg = await Process.start('ffmpeg', [
        '-y', '-loglevel', 'error',
        '-f', 'rawvideo', '-pix_fmt', 'rgba', '-s', '${_ancho}x$_alto', '-r', '30', '-i', '-',
        '-c:v', 'libx264', '-preset', 'medium', '-crf', '18', '-pix_fmt', 'yuv420p',
        '$_salida/recorrido.mp4',
      ]);
      unawaited(_ffmpeg!.stderr.transform(utf8.decoder).forEach(stderr.write));
    });
  }

  void anotar(String texto) {
    final linea = '[${(cuadros / 30).toStringAsFixed(2)}s] $texto';
    _log.writeln(linea);
    debugPrint('RECORRIDO $linea');
  }

  void escena(String id) {
    escenas.add({'id': id, 'cuadro': cuadros, 'segundo': cuadros / 30});
    anotar('ESCENA $id');
  }

  Future<void> _capturar() async {
    final borde = tester.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('video')));
    await tester.runAsync(() async {
      final img = await borde.toImage(pixelRatio: _dpr);
      final datos = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
      img.dispose();
      _ultimo = datos!.buffer.asUint8List();
      _ffmpeg!.stdin.add(_ultimo!);
      await _ffmpeg!.stdin.flush();
    });
    cuadros++;
  }

  /// Avanza el tiempo de la app [n] cuadros, grabando cada uno.
  Future<void> cuadrosVivos(int n) async {
    for (var i = 0; i < n; i++) {
      await tester.pump(const Duration(milliseconds: _ms));
      await _capturar();
    }
  }

  /// Repite el último cuadro (pantalla quieta).
  Future<void> quieto(double segundos) async {
    final n = (segundos * 30).round();
    await tester.runAsync(() async {
      for (var i = 0; i < n; i++) {
        _ffmpeg!.stdin.add(_ultimo!);
      }
      await _ffmpeg!.stdin.flush();
    });
    cuadros += n;
  }

  /// Deja que lleguen datos y fotos por internet sin avanzar el reloj de la app (no se graba).
  Future<void> esperarRed({double segundos = 6, double minimo = 2}) async {
    final inicio = DateTime.now();
    while (true) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await tester.pump(Duration.zero);
      final pasados = DateTime.now().difference(inicio).inMilliseconds / 1000;
      final cargando = find.byType(CargandoLista).evaluate().isNotEmpty ||
          find.byType(CircularProgressIndicator).evaluate().isNotEmpty ||
          find.textContaining('Respondieron').evaluate().isNotEmpty;
      if (pasados >= segundos || (!cargando && pasados >= minimo)) break;
    }
    // Las fotos que se pidieron recién, un poco más.
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
      await tester.pump(Duration.zero);
    }
    final cache = PaintingBinding.instance.imageCache;
    anotar('red: fotos en memoria ${cache.currentSize}, vivas ${cache.liveImageCount}, '
        'pendientes ${cache.pendingImageCount}, ImagenProducto ${find.byType(ImagenProducto).evaluate().length}');
  }

  Future<void> tocar(Finder f, {int despues = 18}) async {
    final c = tester.getCenter(f.first);
    final g = await tester.startGesture(c);
    _dedo.value = (c, 1);
    await cuadrosVivos(4);
    await g.up();
    for (var i = 0; i < 8; i++) {
      _dedo.value = (c, 1 - (i + 1) / 8);
      await cuadrosVivos(1);
    }
    _dedo.value = null;
    await cuadrosVivos(despues);
  }

  /// Arrastra con el dedo desde [desde] (puntos) una distancia [delta], en [n] cuadros.
  Future<void> arrastrar(Offset desde, Offset delta, {int n = 40, int asentar = 20}) async {
    final g = await tester.startGesture(desde);
    _dedo.value = (desde, 1);
    var pos = desde;
    for (var i = 0; i < n; i++) {
      // Suave al empezar y al terminar.
      final t0 = 0.5 - 0.5 * math.cos(math.pi * i / n);
      final t1 = 0.5 - 0.5 * math.cos(math.pi * (i + 1) / n);
      final paso = delta * (t1 - t0);
      await g.moveBy(paso, timeStamp: Duration(milliseconds: cuadros * _ms));
      pos += paso;
      _dedo.value = (pos, 1);
      await cuadrosVivos(1);
    }
    // Quieto antes de soltar, para que no siga deslizando.
    await tester.pump(const Duration(milliseconds: 120));
    await g.up();
    _dedo.value = null;
    await cuadrosVivos(asentar);
  }

  Future<void> escribir(Finder campo, String texto) async {
    await tocar(campo, despues: 6);
    for (var i = 1; i <= texto.length; i++) {
      await tester.enterText(campo, texto.substring(0, i));
      await cuadrosVivos(4);
    }
  }

  Future<void> guardarFoto(String nombre) async {
    final borde = tester.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('video')));
    await tester.runAsync(() async {
      final img = await borde.toImage(pixelRatio: 1);
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      File('$_salida/$nombre.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  Future<void> terminar() async {
    await tester.runAsync(() async {
      await _ffmpeg!.stdin.close();
      await _ffmpeg!.exitCode;
      File('$_salida/escenas.json').writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert({'cuadros': cuadros, 'fps': 30, 'escenas': escenas}),
      );
      File('$_salida/registro.txt').writeAsStringSync(_log.toString());
    });
  }
}

Future<void> _fuentes() async {
  final inter = FontLoader('Inter');
  for (final p in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold', 'Black']) {
    inter.addFont(rootBundle.load('assets/fonts/Inter-$p.ttf'));
  }
  await inter.load();
  for (final familia in ['Roboto', 'FlutterTest', 'Ahem', '.SF Pro Text', '.SF UI Text']) {
    final f = FontLoader(familia);
    for (final p in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold', 'Black']) {
      f.addFont(rootBundle.load('assets/fonts/Inter-$p.ttf'));
    }
    await f.load();
  }
  final iconos = FontLoader('MaterialIcons')
    ..addFont(Future.value(ByteData.sublistView(File(
      '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    ).readAsBytesSync())));
  await iconos.load();
}

Future<Widget> _app() async {
  if (_datosPrueba) return prueba.appDePrueba();
  SharedPreferences.setMockInitialValues({
    'onboarding_v1': true,
    'ubicacion_v1': jsonEncode({'lat': -31.1667, 'lng': -64.3167, 'etiqueta': 'Río Ceballos, Córdoba', 'origen': 'manual'}),
    'vista_grilla_v1': true,
    'modo_busqueda_v1': 'cerca',
  });
  final prefs = await SharedPreferences.getInstance();
  final cliente = SupabaseClient(_url, _clave, authOptions: const AuthClientOptions(autoRefreshToken: false));
  return ProviderScope(
    overrides: [
      almacenProvider.overrideWithValue(AlmacenLocal(prefs)),
      apiProvider.overrideWithValue(ApiRadar(cliente)),
    ],
    child: const RadarApp(),
  );
}

Finder _pestana(String nombre) =>
    find.descendant(of: find.byType(BarraPestanas), matching: find.text(nombre));

/// Primera tarjeta de producto (lista o grilla) que tenga foto.
Finder _tarjetaConFoto() {
  final elegida = find.byWidgetPredicate(
    (w) =>
        (w is TarjetaProductoGrilla && w.producto.id == 42244) || (w is TarjetaProducto && w.producto.id == 42244),
  );
  if (elegida.evaluate().isNotEmpty) return elegida;
  final conFoto = find.byWidgetPredicate(
    (w) =>
        (w is TarjetaProductoGrilla && w.producto.imagenUrl != null) ||
        (w is TarjetaProducto && w.producto.imagenUrl != null),
  );
  if (conFoto.evaluate().isNotEmpty) return conFoto;
  return find.byWidgetPredicate((w) => w is TarjetaProductoGrilla || w is TarjetaProducto);
}

void main() {
  setUpAll(() => initializeDateFormatting('es_AR'));

  testWidgets('recorrido en video', (tester) async {
    await _fuentes();
    HttpOverrides.global = null; // datos y fotos reales desde internet
    tester.view.physicalSize = const Size(_ancho / 1, _alto / 1);
    tester.view.devicePixelRatio = _dpr;
    addTearDown(tester.view.reset);
    final original = FlutterError.onError;
    FlutterError.onError = (d) => debugPrint('ERROR>>> ${d.exceptionAsString()}');
    addTearDown(() => FlutterError.onError = original);

    final rec = _Grabador(tester);
    await rec.iniciar();
    try {
      await _recorrido(tester, rec);
    } catch (e, st) {
      rec.anotar('FALLO: $e\n$st');
      await rec.guardarFoto('fallo');
    } finally {
      await rec.terminar();
    }
    // Que los temporizadores de la app (reintentos, vencimientos) no hagan fallar la prueba.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 5));
  }, timeout: const Timeout(Duration(minutes: 25)));
}

Future<void> _recorrido(WidgetTester tester, _Grabador rec) async {

    await tester.pumpWidget(RepaintBoundary(key: const ValueKey('video'), child: _Dedo(child: await _app())));
    await tester.pump(Duration.zero);
    await rec.esperarRed(segundos: 14, minimo: 6);
    await rec.cuadrosVivos(8);
    await rec.esperarRed(segundos: 4, minimo: 2);

    // 1. Inicio
    rec.escena('inicio');
    await rec.cuadrosVivos(15);
    await rec.guardarFoto('1-inicio');
    await rec.quieto(2.5);
    final medio = tester.getCenter(find.byType(AppShell));
    await rec.arrastrar(medio + const Offset(0, 160), const Offset(0, -420), n: 45);
    await rec.esperarRed(segundos: 3, minimo: 1);
    await rec.cuadrosVivos(10);
    await rec.quieto(1.5);
    await rec.arrastrar(medio + const Offset(0, 160), const Offset(0, -420), n: 45);
    await rec.esperarRed(segundos: 3, minimo: 1);
    await rec.cuadrosVivos(10);
    await rec.guardarFoto('2-inicio-abajo');
    await rec.quieto(2);

    // 2. Categorías
    rec.escena('categorias');
    await rec.tocar(_pestana('Categorías'), despues: 10);
    await rec.esperarRed(segundos: 4, minimo: 1);
    await rec.cuadrosVivos(12);
    await rec.quieto(1.5);
    final categoria = find.text('Bebidas').evaluate().isNotEmpty
        ? find.text('Bebidas')
        : find.descendant(of: find.byType(Card), matching: find.byType(InkWell));
    await tester.ensureVisible(categoria.first);
    await rec.cuadrosVivos(4);
    await rec.tocar(categoria, despues: 2);
    await rec.esperarRed(segundos: 12, minimo: 3);
    await rec.cuadrosVivos(24);
    await rec.guardarFoto('3-bebidas');
    await rec.quieto(2);
    await rec.arrastrar(medio + const Offset(0, 200), const Offset(0, -380), n: 45);
    await rec.esperarRed(segundos: 4, minimo: 2);
    await rec.cuadrosVivos(12);
    await rec.quieto(1.5);
    await rec.tocar(find.byType(BackButton), despues: 16);

    // 3. Buscar en el súper cerca
    rec.escena('buscar');
    await rec.tocar(_pestana('Buscar'), despues: 12);
    await rec.escribir(find.byType(TextField).first, 'yerba');
    await rec.cuadrosVivos(12);
    await rec.esperarRed(segundos: 12, minimo: 3);
    await rec.cuadrosVivos(24);
    await rec.guardarFoto('4-yerba-cerca');
    await rec.quieto(2.5);
    await rec.arrastrar(medio + const Offset(0, 220), const Offset(0, -360), n: 45);
    await rec.esperarRed(segundos: 4, minimo: 2);
    await rec.cuadrosVivos(12);
    await rec.quieto(1);
    await rec.arrastrar(medio + const Offset(0, -100), const Offset(0, 360), n: 35);

    // 4. Tiendas online
    rec.escena('online');
    await rec.tocar(find.text('Tiendas online'), despues: 10);
    await rec.esperarRed(segundos: 30, minimo: 8);
    await rec.cuadrosVivos(24);
    await rec.guardarFoto('5-yerba-online');
    await rec.quieto(2.5);
    await rec.arrastrar(medio + const Offset(0, 220), const Offset(0, -400), n: 50);
    await rec.esperarRed(segundos: 4, minimo: 2);
    await rec.cuadrosVivos(12);
    await rec.quieto(2);

    // 5. Ficha de un producto con foto
    rec.escena('ficha');
    await rec.tocar(find.text('Cerca (góndola)'), despues: 10);
    await rec.esperarRed(segundos: 8, minimo: 2);
    await rec.cuadrosVivos(10);
    // Bajar con el dedo hasta que se vea la yerba elegida (las tarjetas se construyen al aparecer).
    Finder elegida() => find.byWidgetPredicate(
      (w) =>
          (w is TarjetaProductoGrilla && w.producto.id == 42244) || (w is TarjetaProducto && w.producto.id == 42244),
    );
    for (var i = 0; i < 8; i++) {
      final f = elegida();
      if (f.evaluate().isNotEmpty) {
        final r = tester.getRect(f.first);
        if (r.top > 150 && r.bottom < 640) break;
        if (r.top <= 150) {
          await rec.arrastrar(medio + const Offset(0, -60), Offset(0, (250 - r.top).clamp(80.0, 380.0)), n: 26);
        } else {
          await rec.arrastrar(medio + const Offset(0, 180), Offset(0, -(r.bottom - 560).clamp(80.0, 380.0)), n: 26);
        }
      } else {
        await rec.arrastrar(medio + const Offset(0, 180), const Offset(0, -340), n: 26);
      }
      await rec.esperarRed(segundos: 3, minimo: 1);
      await rec.cuadrosVivos(6);
    }
    rec.anotar('yerba elegida a la vista: ${elegida().evaluate().isNotEmpty}');
    await rec.quieto(0.8);
    await rec.tocar(_tarjetaConFoto(), despues: 2);
    await rec.esperarRed(segundos: 20, minimo: 8);
    await rec.cuadrosVivos(24);
    await rec.guardarFoto('6-ficha');
    await rec.quieto(3);
    // Mejor precio y comercios cerca
    await rec.arrastrar(medio + const Offset(0, 220), const Offset(0, -430), n: 45);
    await rec.esperarRed(segundos: 3, minimo: 1);
    await rec.cuadrosVivos(10);
    await rec.guardarFoto('7-ficha-cerca');
    await rec.quieto(2.5);
    // Hasta las tiendas online
    for (var i = 0; i < 12 && find.text('Tiendas online').evaluate().isEmpty; i++) {
      await rec.arrastrar(medio + const Offset(0, 240), const Offset(0, -480), n: 14, asentar: 2);
    }
    for (var i = 0; i < 6; i++) {
      final t = find.text('Tiendas online');
      if (t.evaluate().isEmpty) break;
      final y = tester.getCenter(t.first).dy;
      if (y < 200) break;
      await rec.arrastrar(medio + const Offset(0, 240), Offset(0, -(y - 120).clamp(60.0, 480.0)), n: 24, asentar: 4);
    }
    await rec.esperarRed(segundos: 4, minimo: 1);
    await rec.cuadrosVivos(12);
    await rec.guardarFoto('8-ficha-online');
    await rec.quieto(3);
    await rec.arrastrar(medio + const Offset(0, 220), const Offset(0, -380), n: 40);
    await rec.esperarRed(segundos: 3, minimo: 1);
    await rec.cuadrosVivos(10);
    await rec.guardarFoto('9-ficha-online-2');
    await rec.quieto(2.5);
    rec.escena('fin');
    await rec.quieto(1.5);
}
