import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:radar_precios_ar/data/gangas.dart';
import 'package:radar_precios_ar/data/models.dart';
import 'package:radar_precios_ar/data/tiendas.dart';
import 'package:radar_precios_ar/features/producto/producto_screen.dart';

const _a = Tienda(id: 'a', nombre: 'Tienda A', rubros: [Rubro.supermercado], plataforma: 'vtex', dominio: 'www.tienda-a.com.ar');
const _b = Tienda(id: 'b', nombre: 'Tienda B', rubros: [Rubro.supermercado], plataforma: 'vtex', dominio: 'www.tienda-b.com.ar');

void main() {
  final vtex = jsonDecode(File('test/fixtures/vtex_busqueda.json').readAsStringSync()) as List;

  group('VTEX', () {
    test('lee precio, lista, cuotas sin interés, medios, promos, foto y link', () {
      final o = ofertaVtex(_a, Map<String, dynamic>.from(vtex[0] as Map))!;
      expect(o.precio, 489900);
      expect(o.precioLista, 615000);
      expect(o.descuentoTienda, 20);
      expect(o.cuotasSinInteres, 3);
      expect(o.tarjetasCuotas, ['Visa', 'Mastercard']);
      expect(o.medios, containsAll(['Efectivo', 'Débito', 'Mercado Pago', 'MODO', 'Naranja X']));
      expect(o.medios.first, 'Efectivo');
      expect(o.descuentos.single, contains('Banco Nación'));
      expect(o.ean, '7793704000317');
      expect(o.imagenUrl, 'https://tiendaa.vteximg.com.br/arquivos/ids/155101-500-500/yerba.jpg?v=1');
      expect(o.url, 'https://www.tienda-a.com.ar/yerba-mate-playadito-suave-1-kg/p');
    });

    test('usa el vendedor con stock y arma el link relativo', () {
      final o = ofertaVtex(_a, Map<String, dynamic>.from(vtex[1] as Map))!;
      expect(o.precio, 269050);
      expect(o.precioLista, isNull);
      expect(o.cuotasSinInteres, 12);
      expect(o.tarjetasCuotas, ['American Express']);
      expect(o.medios, contains('Transferencia'));
      expect(o.url, 'https://www.tienda-a.com.ar/yerba-mate-taragui-500/p');
      expect(o.imagenUrl, isNull);
    });

    test('descarta productos sin stock', () {
      expect(ofertaVtex(_a, Map<String, dynamic>.from(vtex[2] as Map)), isNull);
    });
  });

  test('Magento y Shopify', () {
    const m = Tienda(id: 'm', nombre: 'M', rubros: [Rubro.hogar], plataforma: 'magento', dominio: 'www.m.com.ar');
    final om = ofertaMagento(m, {
      'name': 'Heladera &quot;No Frost&quot; 364 L',
      'sku': 'HDR370',
      'url_key': 'heladera-370',
      'url_suffix': '.html',
      'small_image': {'url': 'https://www.m.com.ar/media/catalog/product/h.jpg'},
      'price_range': {
        'minimum_price': {'regular_price': {'value': 799999}, 'final_price': {'value': 719999}},
      },
    })!;
    expect(om.nombre, 'Heladera "No Frost" 364 L');
    expect(om.precio, 71999900);
    expect(om.descuentoTienda, 10);
    expect(om.url, 'https://www.m.com.ar/heladera-370.html');

    const s = Tienda(id: 's', nombre: 'S', rubros: [Rubro.tecnologia], plataforma: 'shopify', dominio: 'www.s.com.ar');
    final os = ofertaShopify(s, {
      'id': 99,
      'title': 'Smart TV LG 43',
      'price': '664999.00',
      'compare_at_price_max': '879999.00',
      'url': '/products/tv-lg-43?_pos=1',
      'image': 'https://cdn.shopify.com/tv.jpg',
      'available': true,
    })!;
    expect(os.precio, 66499900);
    expect(os.precioLista, 87999900);
    expect(os.url, 'https://www.s.com.ar/products/tv-lg-43');
  });

  test('normaliza medios de pago', () {
    expect(normalizarMedio('Modo Payment'), 'MODO');
    expect(normalizarMedio('MercadoPagoPro'), 'Mercado Pago');
    expect(normalizarMedio('Mercado Credito'), 'Mercado Pago');
    expect(normalizarMedio('Mastercard Debit'), 'Débito');
    expect(normalizarMedio('Depósito/Transferencia Bancaria'), 'Transferencia');
    expect(normalizarMedio('Tarjeta Carrefour Mastercard'), 'Mastercard');
    expect(normalizarMedio('GOcuotas'), 'GOcuotas');
  });

  test('agrupa por código de barras, ordena y filtra', () {
    final y1 = ofertaVtex(_a, Map<String, dynamic>.from(vtex[0] as Map))!;
    final y2 = ofertaVtex(_b, Map<String, dynamic>.from(vtex[0] as Map))!;
    final t1 = ofertaVtex(_a, Map<String, dynamic>.from(vtex[1] as Map))!;
    final barata = OfertaTienda(tienda: _b, sku: 'x', nombre: 'Yerba', url: 'https://b/x', precio: 400000, ean: y1.ean);
    final grupos = agruparOfertas([y1, y2, t1, barata]);
    expect(grupos.length, 2);
    expect(grupos.first.mejor.precio, 269050);
    final yerba = grupos.firstWhere((g) => g.mejor.ean == y1.ean);
    expect(yerba.tiendas, 2);
    expect(yerba.mejor.tienda.id, 'b');
    expect(yerba.ahorro, 489900 - 400000);

    final porCuotas = agruparOfertas([y1, t1], orden: OrdenTiendas.financiacion);
    expect(porCuotas.first.maxCuotas, 12);

    final soloPromos = agruparOfertas([y1, t1, barata], soloCuotasODescuento: true);
    expect(soloPromos.every((g) => g.mejor.conCuotasSinInteres || g.mejor.conDescuento), isTrue);
    expect(agruparOfertas([y1], rubro: Rubro.ropa), isEmpty);
  });

  test('busca en varias tiendas: una falla, otra tarda y las demás igual aparecen', () async {
    final cliente = MockClient((req) async {
      if (req.url.host == 'www.tienda-a.com.ar') {
        return http.Response(jsonEncode(vtex), 206, headers: {'content-type': 'application/json; charset=utf-8'});
      }
      if (req.url.host == 'www.tienda-b.com.ar') return http.Response('bloqueado', 403);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      return http.Response('[]', 200);
    });
    const lenta = Tienda(id: 'c', nombre: 'Lenta', rubros: [Rubro.hogar], plataforma: 'vtex', dominio: 'www.lenta.com.ar');
    const sinApi = Tienda(id: 'd', nombre: 'Sin API', rubros: [Rubro.hogar], plataforma: 'sin_api', dominio: 'x');
    final conector = ConectorTiendas(cliente: cliente, tiempoPorTienda: const Duration(milliseconds: 100));
    final progreso = await conector.buscarEnTodas([_a, _b, lenta, sinApi], 'yerba').toList();
    final fin = progreso.last;
    expect(fin.terminado, isTrue);
    expect(fin.total, 3);
    expect(fin.resultados.length, 2);
    expect(fin.fallidas.keys, containsAll(['b', 'c']));
    expect(fin.fallidas['c'], 'tardó demasiado');
    expect(progreso.first.resultados, isEmpty);
  });

  test('gangas: base del descuento, enlaces y Top 10', () {
    final d = GangasDelDia.fromJson(leerMapa(jsonDecode(File('test/fixtures/gangas.json').readAsStringSync())));
    expect(d.top.length, 2);
    expect(d.top.first.posicion, 1);
    expect(d.rubrosConDatos, containsAll([Rubro.cosmetica, Rubro.hogar, Rubro.perfumes]));
    final online = d.deRubro(Rubro.perfumes).single;
    expect(online.online, isTrue);
    expect(online.enlace.toString(), 'https://www.beauty24.com.ar/ck-everyone-edt/p');
    expect(online.claveOnline, 'beauty24:77120');
    expect(online.conCuotasSinInteres, isTrue);
    final sepa = d.deRubro(Rubro.cosmetica).single;
    expect(sepa.enlace!.host, 'www.carrefour.com.ar');
    expect(sepa.textoBase, contains('otras 3 tiendas'));
    final coope = d.deRubro(Rubro.hogar).single;
    expect(coope.textoBase, 'vs. su precio anterior');
    expect(coope.conPromoBancaria, isTrue);
    expect(coope.enlace.toString(), 'https://www.californiasa.com.ar');
  });

  group('precio de la página de la tienda', () {
    Map<String, dynamic> productoVtex(List<(String, double)> skus) => {
      'productId': '1',
      'productName': 'Zapatilla',
      'link': 'https://www.tienda-a.com.ar/zapatilla/p',
      'items': [
        for (final (sku, precio) in skus)
          {
            'itemId': sku,
            'images': const [],
            'sellers': [
              {
                'commertialOffer': {'Price': precio, 'ListPrice': precio, 'AvailableQuantity': 3, 'Installments': const []},
              },
            ],
          },
      ],
    };

    test('VTEX: toma el SKU guardado, no otro talle del mismo producto', () async {
      final pedidos = <Uri>[];
      final cliente = MockClient((req) async {
        pedidos.add(req.url);
        return http.Response(jsonEncode([productoVtex([('40', 1000), ('41', 1500)])]), 200);
      });
      final o = await ConectorTiendas(cliente: cliente).consultarProducto(_a, sku: '41', nombre: 'Zapatilla');
      expect(o!.precio, 150000);
      expect(o.sku, '41');
      expect(pedidos.single.query, contains('fq=skuId:41'));
    });

    test('VTEX con Intelligent Search usa el mismo catálogo', () async {
      const intelligent = Tienda(id: 'i', nombre: 'IS', rubros: [Rubro.ropa], plataforma: 'vtex_is', dominio: 'www.is.com.ar');
      final cliente = MockClient((req) async {
        expect(req.url.path, '/api/catalog_system/pub/products/search');
        return http.Response(jsonEncode([productoVtex([('7', 99.5)])]), 200);
      });
      final o = await ConectorTiendas(cliente: cliente).consultarProducto(intelligent, sku: '7', nombre: 'x');
      expect(o!.precio, 9950);
    });

    test('Shopify: página del producto en JSON (precio ya en centavos)', () async {
      const sh = Tienda(id: 's', nombre: 'Shop', rubros: [Rubro.perfumes], plataforma: 'shopify', dominio: 'shop.com.ar');
      final cliente = MockClient((req) async {
        expect(req.url.toString(), 'https://shop.com.ar/products/perfume-x.js');
        return http.Response(
          jsonEncode({'id': 99, 'title': 'Perfume X', 'price': 4599900, 'compare_at_price': 5000000, 'available': true}),
          200,
        );
      });
      final o = await ConectorTiendas(cliente: cliente).consultarProducto(
        sh,
        sku: '99',
        nombre: 'Perfume X',
        url: 'https://shop.com.ar/products/perfume-x',
      );
      expect(o!.precio, 4599900);
      expect(o.precioLista, 5000000);
    });

    test('Magento: consulta por SKU', () async {
      const mg = Tienda(id: 'm', nombre: 'Mag', rubros: [Rubro.hogar], plataforma: 'magento', dominio: 'mag.com.ar');
      final cliente = MockClient((req) async {
        final body = jsonDecode(req.body) as Map;
        expect((body['variables'] as Map)['s'], 'H1');
        return http.Response(
          jsonEncode({
            'data': {
              'products': {
                'items': [
                  {
                    'name': 'Heladera',
                    'sku': 'H1',
                    'url_key': 'heladera',
                    'url_suffix': '.html',
                    'small_image': {},
                    'price_range': {
                      'minimum_price': {
                        'final_price': {'value': 900000},
                        'regular_price': {'value': 1000000},
                      },
                    },
                  },
                ],
              },
            },
          }),
          200,
        );
      });
      final o = await ConectorTiendas(cliente: cliente).consultarProducto(mg, sku: 'H1', nombre: 'Heladera');
      expect(o!.precio, 90000000);
    });

    test('la ficha muestra el precio nuevo de la página y deja el guardado si la tienda no responde', () async {
      final cliente = MockClient((req) async {
        if (req.url.host == 'www.tienda-b.com.ar') return http.Response('bloqueado', 403);
        return http.Response(jsonEncode([productoVtex([('41', 1200)])]), 200);
      });
      final guardados = [
        PrecioOnline.fromJson({'titulo': 'Z', 'precio': 150000, 'fuente': 'Tienda A', 'tienda_id': 'a', 'sku': '41'}),
        PrecioOnline.fromJson({'titulo': 'Z', 'precio': 130000, 'fuente': 'Tienda B', 'tienda_id': 'b', 'sku': '9'}),
        PrecioOnline.fromJson({'titulo': 'Z', 'precio': 140000, 'fuente': 'Mercado Libre'}),
      ];
      final r = await actualizarPreciosOnline(guardados, [_a, _b], ConectorTiendas(cliente: cliente));
      expect(r.map((o) => (o.fuente, o.precio, o.enVivo)).toList(), [
        ('Tienda A', 120000, true),
        ('Tienda B', 130000, false),
        ('Mercado Libre', 140000, false),
      ]);
    });
  });
}
