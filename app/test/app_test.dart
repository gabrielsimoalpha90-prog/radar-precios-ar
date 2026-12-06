import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:radar_precios_ar/core/promo_calc.dart';
import 'package:radar_precios_ar/data/almacen_local.dart';
import 'package:radar_precios_ar/features/shell/app_shell.dart';
import 'package:radar_precios_ar/main.dart';
import 'package:radar_precios_ar/state/providers.dart';
import 'package:radar_precios_ar/widgets/comunes.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<Widget> _app({bool bienvenidaVista = true}) async {
  SharedPreferences.setMockInitialValues({'onboarding_v1': bienvenidaVista});
  final prefs = await SharedPreferences.getInstance();
  return ProviderScope(
    overrides: [almacenProvider.overrideWithValue(AlmacenLocal(prefs))],
    child: const RadarApp(),
  );
}

void main() {
  setUpAll(() => initializeDateFormatting('es_AR'));

  testWidgets('primera apertura muestra la bienvenida', (tester) async {
    await tester.pumpWidget(await _app(bienvenidaVista: false));
    await tester.pump();
    expect(find.text('Usar mi ubicación'), findsOneWidget);
    await tester.tap(find.text('Ahora no'));
    await tester.pump();
    expect(find.text('Radar de Precios'), findsOneWidget);
  });

  testWidgets('recorre las cinco pestañas sin servidor configurado', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(await _app());
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Radar de Precios'), findsOneWidget);
    for (final pestana in ['Categorías', 'Buscar', 'Favoritos', 'Cuenta', 'Inicio']) {
      await tester.tap(find.descendant(of: find.byType(BarraPestanas), matching: find.text(pestana)));
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);
    }
  });

  test('calcularTotal aplica cada tipo de promo como la base', () {
    expect(calcularTotal(lista: 1000, promo: 500, tipo: TipoPromo.grupo, minimo: 2, cantidad: 3), 2000);
    expect(calcularTotal(lista: 1000, promo: 800, tipo: TipoPromo.umbral, minimo: 3, cantidad: 2), 2000);
    expect(calcularTotal(lista: 1000, promo: 800, tipo: TipoPromo.umbral, minimo: 3, cantidad: 3), 2400);
    expect(calcularTotal(lista: 1000, promo: 700, tipo: TipoPromo.condicional, cantidad: 1), 1000);
    expect(calcularTotal(lista: 1000, promo: 700, tipo: TipoPromo.condicional, cantidad: 1, condicionales: true), 700);
    expect(calcularTotal(lista: 1000, promo: 900, tipo: TipoPromo.directo, cantidad: 2), 1800);
  });

  test('leyendaCorta saca vigencias y stock', () {
    expect(leyendaCorta('Promo A valida desde el 02/12/2026 hasta 09/12/2026'), 'Promo · hasta 09/12');
    expect(
      leyendaCorta('25% de descuento con cualquier medio de pago - Vigencia: Desde el 02/12/2026 Hasta el 13/12/2026 - Stock: Hasta agotar stock.'),
      '25% de descuento con cualquier medio de pago · hasta 13/12',
    );
    expect(leyendaCorta('Descuentazo 20% - Vigencia desde el 30/11/2026 al 13/12/2026 hasta agotar Stock de 10 unidades.'),
        'Descuentazo 20% · hasta 13/12');
    expect(leyendaCorta('2x1'), '2x1');
  });
}
