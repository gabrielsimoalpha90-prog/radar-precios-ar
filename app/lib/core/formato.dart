import 'package:intl/intl.dart';

/// Formatos en español argentino. Los precios viajan en centavos (enteros).
class Formato {
  const Formato._();

  static final _pesos2 = NumberFormat.currency(locale: 'es_AR', symbol: r'$', decimalDigits: 2);
  static final _pesos0 = NumberFormat.currency(locale: 'es_AR', symbol: r'$', decimalDigits: 0);
  static final _numero = NumberFormat.decimalPattern('es_AR');

  /// `$ 1.234,50` (sin decimales si son ,00). Usa espacio común.
  static String pesos(num? centavos) {
    if (centavos == null) return '—';
    final f = centavos % 100 == 0 ? _pesos0 : _pesos2;
    return f.format(centavos / 100).replaceAll(' ', ' ');
  }

  static String numero(num? n) => n == null ? '—' : _numero.format(n);

  static String fecha(DateTime? d) {
    if (d == null) return '—';
    return DateFormat('dd/MM/yyyy', 'es_AR').format(d);
  }

  static String fechaCorta(DateTime? d) {
    if (d == null) return '';
    return DateFormat('d MMM', 'es_AR').format(d);
  }

  static String fechaHora(DateTime? d) {
    if (d == null) return '—';
    return DateFormat("dd/MM/yyyy HH:mm", 'es_AR').format(d.toLocal());
  }

  static String distancia(double? km) {
    if (km == null) return '';
    if (km < 1) return '${(km * 1000).round()} m';
    final s = km < 10 ? km.toStringAsFixed(1) : km.toStringAsFixed(0);
    return '${s.replaceAll('.', ',')} km';
  }

  static String porcentaje(num? p, {int decimales = 0}) {
    if (p == null) return '';
    return '${p.toStringAsFixed(decimales).replaceAll('.', ',')} %';
  }

  /// "hoy", "ayer", "hace 3 días" o la fecha.
  static String relativa(DateTime? d, {DateTime? ahora}) {
    if (d == null) return 'sin fecha';
    final hoy = _soloFecha(ahora ?? DateTime.now());
    final dias = hoy.difference(_soloFecha(d)).inDays;
    if (dias <= 0) return 'hoy';
    if (dias == 1) return 'ayer';
    if (dias < 7) return 'hace $dias días';
    return fecha(d);
  }

  static DateTime _soloFecha(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Convierte un texto como "1.234,50" o "1234.5" a centavos.
  static int? centavosDesdeTexto(String texto) {
    var t = texto.trim().replaceAll(r'$', '').replaceAll(' ', '');
    if (t.isEmpty) return null;
    if (t.contains(',') && t.contains('.')) {
      t = t.lastIndexOf(',') > t.lastIndexOf('.')
          ? t.replaceAll('.', '').replaceAll(',', '.')
          : t.replaceAll(',', '');
    } else if (t.contains(',')) {
      t = t.replaceAll(',', '.');
    } else if (RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(t)) {
      t = t.replaceAll('.', '');
    }
    final v = double.tryParse(t);
    if (v == null || v <= 0) return null;
    return (v * 100).round();
  }
}
