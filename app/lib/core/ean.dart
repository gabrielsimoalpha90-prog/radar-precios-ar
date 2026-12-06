/// Validación de códigos de barras EAN-8, UPC-A (12), EAN-13 y GTIN-14.
class Ean {
  const Ean._();

  static bool valido(String? codigo) {
    if (codigo == null) return false;
    final c = codigo.trim();
    if (![8, 12, 13, 14].contains(c.length)) return false;
    if (!RegExp(r'^\d+$').hasMatch(c)) return false;
    if (RegExp(r'^0+$').hasMatch(c)) return false;
    var suma = 0;
    var peso = 3;
    for (var i = c.length - 2; i >= 0; i--) {
      suma += (c.codeUnitAt(i) - 48) * peso;
      peso = peso == 3 ? 1 : 3;
    }
    final control = (10 - (suma % 10)) % 10;
    return control == c.codeUnitAt(c.length - 1) - 48;
  }

  /// UPC-A (12 dígitos) se normaliza a EAN-13 agregando un 0 adelante.
  static String normalizar(String codigo) {
    final c = codigo.replaceAll(RegExp(r'\D'), '');
    return c.length == 12 ? '0$c' : c;
  }
}
