import 'models.dart';
import 'tiendas.dart';

/// Una ganga del día: producto con descuento real (contra otras tiendas o contra su precio anterior).
class Ganga {
  const Ganga({
    required this.rubro,
    required this.posicion,
    required this.origen,
    required this.nombre,
    required this.tienda,
    required this.precioActual,
    required this.precioAnterior,
    required this.base,
    required this.descuentoReal,
    this.productoId,
    this.tiendaId,
    this.sku,
    this.marca,
    this.presentacion,
    this.ean,
    this.imagenUrl,
    this.tiendaDominio,
    this.url,
    this.comercioUrl,
    this.sucursal,
    this.localidad,
    this.descuentoTienda,
    this.cuotasSinInteres,
    this.tarjetasCuotas = const [],
    this.medios = const [],
    this.descuentos = const [],
    this.promoLeyenda,
    this.promoTipo,
    this.nComercios,
    this.nSucursales,
    this.mejorDelRubro = false,
  });

  factory Ganga.fromJson(Map<String, dynamic> j) {
    List<String> lista(Object? v) =>
        v is List ? v.map((e) => e.toString()).where((e) => e.isNotEmpty).toList() : const [];
    return Ganga(
      rubro: leerTexto(j['rubro']) ?? '',
      posicion: leerInt(j['posicion']) ?? 0,
      origen: leerTexto(j['origen']) ?? 'sepa',
      nombre: leerTexto(j['nombre']) ?? '',
      tienda: leerTexto(j['tienda']) ?? '',
      precioActual: leerInt(j['precio_actual']) ?? 0,
      precioAnterior: leerInt(j['precio_anterior']) ?? 0,
      base: leerTexto(j['base']) ?? 'otras_tiendas',
      descuentoReal: leerDouble(j['descuento_real']) ?? 0,
      productoId: leerInt(j['producto_id']),
      tiendaId: leerTexto(j['tienda_id']),
      sku: leerTexto(j['sku']),
      marca: leerTexto(j['marca']),
      presentacion: leerTexto(j['presentacion']),
      ean: leerTexto(j['ean']),
      imagenUrl: leerTexto(j['imagen_url']),
      tiendaDominio: leerTexto(j['tienda_dominio']),
      url: leerTexto(j['url']),
      comercioUrl: leerTexto(j['comercio_url']),
      sucursal: leerTexto(j['sucursal']),
      localidad: leerTexto(j['localidad']),
      descuentoTienda: leerDouble(j['descuento_tienda']),
      cuotasSinInteres: leerInt(j['cuotas_sin_interes']),
      tarjetasCuotas: lista(j['tarjetas_csi']),
      medios: lista(j['medios']),
      descuentos: lista(j['descuentos']),
      promoLeyenda: leerTexto(j['promo_leyenda']),
      promoTipo: leerTexto(j['promo_tipo']),
      nComercios: leerInt(j['n_comercios']),
      nSucursales: leerInt(j['n_sucursales']),
      mejorDelRubro: leerBool(j['mejor_del_rubro']),
    );
  }

  final String rubro;
  final int posicion;
  final String origen;
  final String nombre;
  final String tienda;
  final int precioActual;
  final int precioAnterior;

  /// 'otras_tiendas', 'precio_anterior' o 'historial'.
  final String base;
  final double descuentoReal;
  final int? productoId;
  final String? tiendaId;
  final String? sku;
  final String? marca;
  final String? presentacion;
  final String? ean;
  final String? imagenUrl;
  final String? tiendaDominio;
  final String? url;
  final String? comercioUrl;
  final String? sucursal;
  final String? localidad;
  final double? descuentoTienda;
  final int? cuotasSinInteres;
  final List<String> tarjetasCuotas;
  final List<String> medios;
  final List<String> descuentos;
  final String? promoLeyenda;
  final String? promoTipo;
  final int? nComercios;
  final int? nSucursales;
  final bool mejorDelRubro;

  int get porcentaje => descuentoReal.round();
  bool get online => origen == 'online';
  bool get conCuotasSinInteres => (cuotasSinInteres ?? 0) >= 2;

  /// Descuento bancario o de billetera (promoción condicional de Precios Claros o de la tienda).
  bool get conPromoBancaria => promoTipo == 'condicional' || descuentos.isNotEmpty;

  String get textoBase => switch (base) {
    'precio_anterior' => 'vs. su precio anterior',
    'historial' => 'vs. su precio del último mes',
    _ => (nComercios ?? 0) > 1 ? 'vs. promedio de otras ${nComercios! - 1} tiendas' : 'vs. promedio de otras tiendas',
  };

  /// Link directo: la página del producto si es una tienda online; si no, la búsqueda por código en la web de la cadena.
  Uri? get enlace {
    final u = url;
    if (u != null && u.startsWith('https://')) return Uri.parse(u);
    final d = tiendaDominio;
    if (d != null && d.isNotEmpty) {
      final q = ean ?? nombre;
      return Uri.parse('https://$d/${Uri.encodeComponent(q)}?_q=${Uri.encodeQueryComponent(q)}&map=ft');
    }
    // Último recurso: la portada de la cadena (solo el dominio; algunas cadenas informan links raros).
    final host = Uri.tryParse(comercioUrl ?? '')?.host.toLowerCase() ?? '';
    if (RegExp(r'^[a-z0-9.-]+\.[a-z]{2,}$').hasMatch(host)) return Uri(scheme: 'https', host: host);
    return null;
  }

  /// Clave para favoritos de productos online.
  String? get claveOnline => tiendaId != null && sku != null ? '$tiendaId:$sku' : null;
}

class GangasDelDia {
  const GangasDelDia({required this.items, this.fecha, this.actualizado});

  factory GangasDelDia.fromJson(Map<String, dynamic> j) => GangasDelDia(
    items: leerListaMapas(j['items']).map(Ganga.fromJson).where((g) => g.precioActual > 0).toList(),
    fecha: leerFecha(j['fecha']),
    actualizado: leerFecha(j['actualizado']),
  );

  final List<Ganga> items;
  final DateTime? fecha;
  final DateTime? actualizado;

  List<Ganga> get top =>
      items.where((g) => g.rubro == 'top').toList()..sort((a, b) => a.posicion.compareTo(b.posicion));

  List<Ganga> deRubro(Rubro r) =>
      items.where((g) => g.rubro == r.id).toList()..sort((a, b) => a.posicion.compareTo(b.posicion));

  List<Rubro> get rubrosConDatos => Rubro.values.where((r) => items.any((g) => g.rubro == r.id)).toList();

  bool get vacio => items.isEmpty;
}

/// Promoción bancaria o de billetera vigente hoy.
class PromoDelDia {
  const PromoDelDia({required this.tienda, required this.texto, required this.productos, required this.origen});

  factory PromoDelDia.fromJson(Map<String, dynamic> j) => PromoDelDia(
    tienda: leerTexto(j['tienda']) ?? '',
    texto: leerTexto(j['texto']) ?? '',
    productos: leerInt(j['productos']) ?? 0,
    origen: leerTexto(j['origen']) ?? 'online',
  );

  final String tienda;
  final String texto;
  final int productos;
  final String origen;
}
