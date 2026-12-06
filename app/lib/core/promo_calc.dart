import 'formato.dart';

/// Tipos de promoción (mismo criterio que la función SQL `calcular_total`).
enum TipoPromo {
  /// Todas las unidades al precio promocional.
  directo,

  /// La promo se aplica por grupos completos: 2x1, 3x2, 2da al 70 %.
  grupo,

  /// Llevando N o más, todas las unidades al precio promocional.
  umbral,

  /// Requiere un medio de pago, banco o programa de fidelidad.
  condicional,
}

TipoPromo? tipoPromoDesde(String? valor) {
  switch (valor) {
    case 'directo':
      return TipoPromo.directo;
    case 'grupo':
      return TipoPromo.grupo;
    case 'umbral':
      return TipoPromo.umbral;
    case 'condicional':
      return TipoPromo.condicional;
  }
  return null;
}

/// Total en centavos por [cantidad] unidades.
///
/// Es la misma lógica que `public.calcular_total` en la base: así la app puede
/// recalcular al instante cuando el usuario cambia la cantidad.
int calcularTotal({
  required int lista,
  int? promo,
  TipoPromo? tipo,
  int minimo = 1,
  required int cantidad,
  bool condicionales = false,
}) {
  if (cantidad < 1) return 0;
  if (promo == null || promo <= 0 || promo >= lista || tipo == null) {
    return lista * cantidad;
  }
  final m = minimo < 1 ? 1 : minimo;
  switch (tipo) {
    case TipoPromo.condicional:
      if (!condicionales) return lista * cantidad;
      return cantidad >= m ? promo * cantidad : lista * cantidad;
    case TipoPromo.grupo:
      return (cantidad ~/ m) * m * promo + (cantidad % m) * lista;
    case TipoPromo.umbral:
      return cantidad >= m ? promo * cantidad : lista * cantidad;
    case TipoPromo.directo:
      return promo * cantidad;
  }
}

/// Promoción tal como viene de la base.
class Promo {
  const Promo({
    required this.precio,
    this.leyenda,
    this.tipo,
    this.minimo = 1,
    this.condicion,
  });

  /// Precio unitario con la promo aplicada (centavos).
  final int precio;
  final String? leyenda;
  final TipoPromo? tipo;
  final int minimo;
  final String? condicion;

  bool get esCondicional => tipo == TipoPromo.condicional;

  int total(int lista, int cantidad, {bool condicionales = false}) => calcularTotal(
        lista: lista,
        promo: precio,
        tipo: tipo,
        minimo: minimo,
        cantidad: cantidad,
        condicionales: condicionales,
      );

  /// Descuento por unidad respecto del precio de lista, en %.
  double descuentoPct(int lista) => lista <= 0 ? 0 : (lista - precio) * 100 / lista;

  /// Cuántas unidades hacen falta para aprovecharla.
  String get comoAplica {
    switch (tipo) {
      case TipoPromo.grupo:
        return minimo <= 1 ? 'Se aplica por unidad' : 'Se aplica cada $minimo unidades';
      case TipoPromo.umbral:
        return minimo <= 1 ? 'Se aplica por unidad' : 'Llevando $minimo o más';
      case TipoPromo.condicional:
        return condicion == null || condicion!.isEmpty
            ? 'Requiere un medio de pago o programa'
            : 'Requiere: $condicion';
      case TipoPromo.directo:
      case null:
        return 'Precio promocional';
    }
  }
}

/// Mejor total entre dos promociones posibles (SEPA informa hasta 2).
int mejorTotal({
  required int lista,
  required int cantidad,
  Promo? promo1,
  Promo? promo2,
  bool condicionales = false,
}) {
  final base = lista * cantidad;
  final t1 = promo1?.total(lista, cantidad, condicionales: condicionales) ?? base;
  final t2 = promo2?.total(lista, cantidad, condicionales: condicionales) ?? base;
  return t1 < t2 ? t1 : t2;
}

/// Texto breve para mostrar el resultado de la calculadora.
String resumenCalculo({required int lista, required int total, required int cantidad}) {
  final sinPromo = lista * cantidad;
  final ahorro = sinPromo - total;
  if (ahorro <= 0) return '$cantidad × ${Formato.pesos(lista)} = ${Formato.pesos(total)}';
  return '${Formato.pesos(total)} por $cantidad (ahorrás ${Formato.pesos(ahorro)})';
}
