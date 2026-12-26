// Capturas de pantalla con las letras reales, para revisar el diseño a ojo.
// Se ejecuta solo a pedido: CAPTURAS=/carpeta flutter test test/capturas_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'pantallas_con_datos_test.dart' as flujo;

Future<void> _fuentes() async {
  final inter = FontLoader('Inter');
  for (final p in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold', 'Black']) {
    inter.addFont(rootBundle.load('assets/fonts/Inter-$p.ttf'));
  }
  await inter.load();
  final iconos = FontLoader('MaterialIcons')
    ..addFont(Future.value(ByteData.sublistView(
        File('${Platform.environment['FLUTTER_ROOT'] ?? '/opt/flutter'}/bin/cache/artifacts/material_fonts/'
                'MaterialIcons-Regular.otf')
            .readAsBytesSync())));
  await iconos.load();
}

Future<void> _guardar(WidgetTester tester, String nombre) async {
  final carpeta = Platform.environment['CAPTURAS']!;
  final borde = tester.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('captura')));
  await tester.runAsync(() async {
    final img = await borde.toImage(pixelRatio: 2);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    File('$carpeta/$nombre.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}

/// Deja que las fotos lleguen por internet (las capturas se ven con las fotos reales).
Future<void> _fotos(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 2)));
    await flujo.esperar(tester, 400);
  }
}

void main() {
  final carpeta = Platform.environment['CAPTURAS'];
  testWidgets('capturas', (tester) async {
    await _fuentes();
    tester.view.physicalSize = const Size(390 * 2, 844 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    HttpOverrides.global = null; // fotos reales desde internet
    // Los datos de prueba son de antes de que se cargaran las fotos: se completan con fotos reales
    // de Carrefour para ver cómo quedan las pantallas.
    const fotos = [
      'https://carrefourar.vteximg.com.br/arquivos/ids/914046-500-500/7790070509062_01.jpg',
      'https://carrefourar.vteximg.com.br/arquivos/ids/943408-500-500/7793750009838_02.jpg',
      'https://carrefourar.vteximg.com.br/arquivos/ids/878858-500-500/7791720049761_02.jpg',
    ];
    var n = 0;
    void conFoto(Object? o) {
      if (o is Map) {
        if (o.containsKey('imagen_url') && o['imagen_url'] == null) o['imagen_url'] = fotos[n++ % fotos.length];
        o.values.forEach(conFoto);
      } else if (o is List) {
        o.forEach(conFoto);
      }
    }
    conFoto(flujo.datos);
    final app = await flujo.appDePrueba();
    await tester.pumpWidget(RepaintBoundary(key: const ValueKey('captura'), child: app));
    await flujo.esperar(tester, 900);
    await _fotos(tester);
    await _guardar(tester, '1-inicio');

    await tester.tap(find.text('Ver todas').first);
    await flujo.esperar(tester, 900);
    await _fotos(tester);
    await _guardar(tester, '2-gangas');
    await tester.tap(find.byType(BackButton));
    await flujo.esperar(tester);

    await tester.tap(find.text('Buscar').last);
    await flujo.esperar(tester);
    await tester.enterText(find.byType(TextField).first, 'yerba');
    await flujo.esperar(tester, 900);
    await tester.tap(find.text('Tiendas online'));
    await flujo.esperar(tester, 1200);
    FocusManager.instance.primaryFocus?.unfocus();
    await flujo.esperar(tester, 600);
    await _fotos(tester);
    await _guardar(tester, '3-tiendas-online');

    await tester.tap(find.text('Cerca (góndola)'));
    await flujo.esperar(tester, 900);
    await _fotos(tester);
    await _guardar(tester, '4-buscar-con-fotos');

    await tester.tap(find.text('Yerba').first);
    await flujo.esperar(tester, 900);
    await _fotos(tester);
    await _guardar(tester, '5-ficha-producto');

    // Cierra la app y deja vencer los temporizadores pendientes (fotos y animaciones).
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  }, skip: carpeta == null);
}
