/// Configuración de compilación. Se define con `--dart-define-from-file=env/prod.json`.
///
/// Las claves de Supabase incluidas acá son *publicables*: están pensadas para ir
/// dentro de la app. La seguridad de los datos la dan las políticas RLS del backend.
class Env {
  const Env._();

  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  // Firebase Cloud Messaging (opcional). Si falta algún dato, las push quedan desactivadas.
  static const firebaseApiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const firebaseProjectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const firebaseSenderId = String.fromEnvironment('FIREBASE_SENDER_ID');
  static const firebaseAppIdAndroid = String.fromEnvironment('FIREBASE_APP_ID_ANDROID');
  static const firebaseAppIdIos = String.fromEnvironment('FIREBASE_APP_ID_IOS');

  /// Teselas del mapa. Por defecto OpenStreetMap (uso moderado, con atribución).
  static const tilesUrl = String.fromEnvironment(
    'MAP_TILES_URL',
    defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
  );

  /// Código de afiliado opcional para enlaces de compra (no altera el orden de precios).
  static const afiliadoMercadoLibre = String.fromEnvironment('AFILIADO_MERCADOLIBRE');

  /// AdMob queda preparado pero apagado hasta configurar IDs reales.
  static const admobHabilitado = bool.fromEnvironment('ADMOB_HABILITADO');

  static const appVersion = String.fromEnvironment('APP_VERSION', defaultValue: '1.0.0');
  static const appId = 'ar.com.radardeprecios.app';
  static const userAgent = 'RadarDePreciosAR/1.0 (+https://github.com/gabrielsimoalpha90-prog/radar-precios-ar)';
  static const authRedirect = 'ar.com.radardeprecios.app://login-callback';

  static bool get backendConfigurado => supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;

  static bool get firebaseConfigurado =>
      firebaseApiKey.isNotEmpty &&
      firebaseProjectId.isNotEmpty &&
      firebaseSenderId.isNotEmpty &&
      (firebaseAppIdAndroid.isNotEmpty || firebaseAppIdIos.isNotEmpty);
}
