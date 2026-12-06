import '../core/env.dart';

/// Arquitectura preparada para publicidad (AdMob) y enlaces de afiliados.
///
/// Reglas del proyecto:
///  * La app es gratuita.
///  * La publicidad NUNCA altera el orden de los precios: los listados se ordenan
///    solo por precio final y distancia, en el servidor, antes de llegar acá.
///  * Los anuncios se muestran en espacios separados y marcados como "Publicidad".
abstract class ServicioAnuncios {
  bool get habilitado;

  /// Inicializa el SDK de anuncios (no hace nada si está deshabilitado).
  Future<void> inicializar();
}

/// Implementación por defecto: sin anuncios.
///
/// Para activar AdMob: agregar `google_mobile_ads`, configurar el App ID en
/// AndroidManifest/Info.plist, crear una implementación de esta interfaz y
/// compilar con `--dart-define=ADMOB_HABILITADO=true` (ver docs/PUBLICIDAD.md).
class SinAnuncios implements ServicioAnuncios {
  const SinAnuncios();

  @override
  bool get habilitado => false;

  @override
  Future<void> inicializar() async {}
}

ServicioAnuncios crearServicioAnuncios() => const SinAnuncios();

/// Construye enlaces de compra. Si hay un código de afiliado configurado se agrega
/// como parámetro; el destino y el precio mostrado no cambian.
class EnlacesCompra {
  const EnlacesCompra._();

  static Uri? deUrl(String? url) {
    if (url == null || url.isEmpty) return null;
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https') return null;
    if (Env.afiliadoMercadoLibre.isNotEmpty && uri.host.contains('mercadolibre.com.ar')) {
      return uri.replace(queryParameters: {...uri.queryParameters, 'matt_tool': Env.afiliadoMercadoLibre});
    }
    return uri;
  }

  /// Cómo llegar: abre la app de mapas del teléfono con la ruta hasta el comercio.
  static Uri comoLlegar(double lat, double lng) => Uri.https('www.google.com', '/maps/dir/', {
        'api': '1',
        'destination': '$lat,$lng',
      });
}
