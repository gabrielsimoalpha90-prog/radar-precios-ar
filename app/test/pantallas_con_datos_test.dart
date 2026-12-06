import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:radar_precios_ar/data/almacen_local.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:radar_precios_ar/data/api.dart';
import 'package:radar_precios_ar/data/gangas.dart';
import 'package:radar_precios_ar/data/tiendas.dart';
import 'package:radar_precios_ar/features/shell/app_shell.dart';
import 'package:radar_precios_ar/data/models.dart';
import 'package:radar_precios_ar/features/lista/lista_screen.dart';
import 'package:radar_precios_ar/features/ofertas/ofertas_screen.dart';
import 'package:radar_precios_ar/features/cuenta/cuenta_screen.dart';
import 'package:radar_precios_ar/main.dart';
import 'package:radar_precios_ar/state/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Datos reales del backend (muestra del 05/12/2026), con nombres y leyendas largas a propósito.
final Map<String, dynamic> datos =
    jsonDecode(File('test/fixtures/datos.json').readAsStringSync()) as Map<String, dynamic>;

class ApiFalsa extends ApiRadar {
  ApiFalsa() : super(null);

  @override
  bool get configurado => true;

  @override
  Future<GangasDelDia> gangasDelDia({int porRubro = 12}) async =>
      GangasDelDia.fromJson(leerMapa(jsonDecode(File('test/fixtures/gangas.json').readAsStringSync())));

  @override
  Future<List<PromoDelDia>> promosDelDia({int limite = 30}) async => const [
        PromoDelDia(tienda: 'Carrefour', texto: '25% OFF con Banco Nación los miércoles, tope de reintegro \$10.000', productos: 120, origen: 'online'),
        PromoDelDia(tienda: 'Cooperativa Obrera Limitada de Consumo y Vivienda', texto: 'Con tarjeta de la Coope', productos: 30, origen: 'sepa'),
      ];

  @override
  Future<List<Tienda>> tiendas() async => tiendasIniciales.take(3).toList();

  @override
  Future<Map<String, String>> fotosPorEan(List<String> eans) async => const {};

  @override
  Future<EstadoDatos> estadoDatos() async => EstadoDatos.fromJson(leerMapa(datos['estado']));

  @override
  Future<List<Categoria>> categorias() async => leerListaMapas(datos['categorias']).map(Categoria.fromJson).toList();

  @override
  Future<DatosRadar> radar({double? lat, double? lng, int radioKm = 10}) async => DatosRadar.fromJson(leerMapa(datos['radar']));

  @override
  Future<List<ProductoResumen>> buscarProductos({
    String? texto,
    int? categoriaId,
    double? lat,
    double? lng,
    int radioKm = 10,
    String orden = 'relevancia',
    int limite = 30,
    int offset = 0,
  }) async =>
      offset > 0 ? const [] : leerListaMapas(datos['buscar']).map(ProductoResumen.fromJson).toList();

  @override
  Future<ProductoFicha?> productoFicha(int productoId) async => ProductoFicha.fromJson(leerMapa(datos['ficha']));

  @override
  Future<List<PrecioSucursal>> preciosCercanos({
    required int productoId,
    required double lat,
    required double lng,
    required int radioKm,
    int cantidad = 1,
    bool condicionales = false,
  }) async =>
      leerListaMapas(datos['cercanos']).map(PrecioSucursal.fromJson).toList();

  @override
  Future<List<PrecioCadena>> preciosPorCadena(int productoId, {int cantidad = 1, bool condicionales = false}) async =>
      leerListaMapas(datos['cadenas']).map(PrecioCadena.fromJson).toList();

  @override
  Future<List<PuntoHistorial>> historial(int productoId, {String ambito = 'AR', int dias = 180}) async =>
      leerListaMapas(datos['historial']).map(PuntoHistorial.fromJson).toList();

  @override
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
  }) async =>
      offset > 0 ? const [] : DatosRadar.fromJson(leerMapa(datos['radar'])).cerca;

  @override
  Future<ResultadoCanasta> compararCanasta({
    required List<ItemLista> items,
    double? lat,
    double? lng,
    int radioKm = 10,
    bool condicionales = false,
  }) async =>
      ResultadoCanasta.fromJson({
        'items': items.length,
        'total_min_completa': 301500,
        'total_max_completa': 345000,
        'mejor_combinacion': {'total': 210000, 'items_con_precio': items.length},
        'resultados': [
          {
            'sucursal_id': 70, 'comercio_id': 1, 'comercio': 'Cooperativa Obrera Limitada de Consumo y Vivienda',
            'sucursal': 'Córdoba Recta Martinolli', 'direccion': 'Recta Martinolli 7850', 'lat': -31.34, 'lng': -64.26,
            'distancia_km': 20.5, 'estimado': false, 'total': 301500, 'encontrados': items.length, 'completa': true,
            'faltantes': <int>[],
            'detalle': [
              for (final i in items)
                {'producto_id': i.producto.id, 'cantidad': i.cantidad, 'precio_lista': 351500, 'precio_promo': 301500,
                 'leyenda': 'Promo A valida desde el 02/12/2026 hasta 09/12/2026', 'total': 301500 * i.cantidad},
            ],
          },
          {
            'sucursal_id': 2918, 'comercio_id': 29, 'comercio': 'Disco', 'sucursal': 'Cosquín.', 'distancia_km': 16.6,
            'estimado': true, 'total': 345000, 'encontrados': 0, 'completa': false,
            'faltantes': [for (final i in items) i.producto.id], 'detalle': <Map<String, dynamic>>[],
          },
        ],
      });

  @override
  Future<List<ProductoResumen>> resumenProductos(List<int> ids) async => const [];

  @override
  Future<MejorPrecio?> mejorPrecio(int productoId, {double? lat, double? lng, int? radioKm}) async =>
      const MejorPrecio(precio: 210000, comercio: 'La Anonima');
}

class ExternosFalsos extends ServiciosExternos {
  @override
  Future<String?> imagenOpenFoodFacts(String ean) async => null;
}

Future<Widget> _app() async {
  SharedPreferences.setMockInitialValues({
    'onboarding_v1': true,
    'ubicacion_v1': jsonEncode({'lat': -31.1667, 'lng': -64.3167, 'etiqueta': 'Río Ceballos, Córdoba', 'origen': 'manual'}),
  });
  final prefs = await SharedPreferences.getInstance();
  return ProviderScope(
    overrides: [
      almacenProvider.overrideWithValue(AlmacenLocal(prefs)),
      apiProvider.overrideWithValue(ApiFalsa()),
      externosProvider.overrideWithValue(ExternosFalsos()),
      conectorTiendasProvider.overrideWithValue(ConectorTiendas(
        cliente: MockClient((req) async => http.Response(
              File('test/fixtures/vtex_busqueda.json').readAsStringSync(),
              206,
              headers: {'content-type': 'application/json; charset=utf-8'},
            )),
      )),
    ],
    child: const RadarApp(),
  );
}

Future<void> _esperar(WidgetTester tester, [int ms = 600]) async {
  for (var i = 0; i < ms ~/ 100; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUpAll(() => initializeDateFormatting('es_AR'));

  for (final ancho in [360.0, 412.0]) {
    testWidgets('flujo completo con datos reales (ancho $ancho)', (tester) async {
      tester.view.physicalSize = Size(ancho * 3, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(await _app());
      final original = FlutterError.onError;
      FlutterError.onError = (d) {
        debugPrint('DETALLE>>> ${d.toString()}');
        original?.call(d);
      };
      addTearDown(() => FlutterError.onError = original);
      await _esperar(tester);
      // Gangas arriba de todo, apenas se abre la app
      expect(find.text('Gangas del día'), findsOneWidget);
      expect(find.text('Top 10'), findsOneWidget);
      expect(find.text('-24%'), findsWidgets);
      await tester.ensureVisible(find.text('Perfumes'));
      await tester.pump();
      await tester.tap(find.text('Perfumes'));
      await _esperar(tester);
      expect(find.text('Mejor precio'), findsWidgets);
      expect(find.text('Promos bancarias de hoy'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.drag(find.byType(CustomScrollView).first, const Offset(0, 600));
      await _esperar(tester);
      await tester.tap(find.text('Ver todas').first);
      await _esperar(tester);
      expect(find.text('Perfumes'), findsWidgets);
      await tester.tap(find.text('Top 10'));
      await _esperar(tester);
      expect(find.text('Top 10 del día'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byType(BackButton));
      await _esperar(tester);

      final vertical = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first;
      await tester.scrollUntilVisible(find.text('Ofertas cerca tuyo'), 300, scrollable: vertical);
      await _esperar(tester, 300);
      await tester.scrollUntilVisible(find.text('Promos destacadas'), 300, scrollable: vertical);
      expect(tester.takeException(), isNull);

      // Buscar en tiendas online y volver a los precios de góndola
      await tester.tap(find.descendant(of: find.byType(BarraPestanas), matching: find.text('Buscar')));
      await _esperar(tester);
      await tester.enterText(find.byType(TextField).first, 'yerba');
      await _esperar(tester, 900);
      expect(find.text('Yerba'), findsWidgets);
      await tester.tap(find.text('Tiendas online'));
      await _esperar(tester, 900);
      expect(find.textContaining('Playadito'), findsWidgets);
      expect(find.text('12 cuotas sin interés'), findsWidgets);
      expect(find.text('Mejor precio'), findsWidgets);
      final filaOrden = find.byKey(const ValueKey('filtros-orden'));
      await tester.dragUntilVisible(find.text('Mejor financiación'), filaOrden, const Offset(-150, 0));
      await _esperar(tester, 300);
      await tester.tap(find.text('Mejor financiación'));
      await _esperar(tester);
      expect(find.text('El más barato de la búsqueda'), findsOneWidget);
      await tester.dragUntilVisible(find.text('Cuotas sin interés o descuento'), filaOrden, const Offset(150, 0));
      await _esperar(tester, 300);
      await tester.tap(find.text('Cuotas sin interés o descuento'));
      await _esperar(tester);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Guardar y avisarme si baja').first);
      await _esperar(tester);
      await tester.tap(find.text('Cerca (góndola)'));
      await _esperar(tester, 900);
      expect(find.text('Yerba'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Yerba').first);
      await _esperar(tester);
      expect(find.text('Producto'), findsOneWidget);
      expect(tester.takeException(), isNull);
      for (final titulo in ['Precios por cadena', 'Historial de precios']) {
        await tester.dragUntilVisible(find.text(titulo), find.byType(ListView).last, const Offset(0, -300));
        await _esperar(tester, 300);
        final ex = tester.takeException();
        if (ex != null) debugPrint('EXC>>> ${(ex as FlutterError).toStringDeep()}');
        expect(ex, isNull);
      }

      // Agregar a la lista y comparar
      await tester.tap(find.text('Agregar a mi lista'));
      await _esperar(tester);
      final contexto = tester.element(find.byType(Scaffold).last);
      abrirLista(contexto);
      await _esperar(tester);
      expect(find.textContaining('Comparar'), findsOneWidget);
      await tester.tap(find.textContaining('Comparar'));
      await _esperar(tester);
      expect(find.text('Dónde te conviene comprar'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Ofertas y fuentes
      Navigator.of(contexto).push(MaterialPageRoute<void>(builder: (_) => const OfertasScreen()));
      await _esperar(tester);
      expect(tester.takeException(), isNull);
      Navigator.of(contexto).push(MaterialPageRoute<void>(builder: (_) => const FuentesScreen()));
      await _esperar(tester);
      expect(find.textContaining('Precios Claros'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }
}
