import 'package:geolocator/geolocator.dart';

/// Resultado de pedir la ubicación por GPS.
sealed class ResultadoGps {
  const ResultadoGps();
}

class GpsOk extends ResultadoGps {
  const GpsOk(this.lat, this.lng);
  final double lat;
  final double lng;
}

class GpsError extends ResultadoGps {
  const GpsError(this.mensaje, {this.irAAjustes = false, this.activarServicio = false});
  final String mensaje;
  final bool irAAjustes;
  final bool activarServicio;
}

/// Geolocalización nativa (Android: FusedLocation / iOS: CoreLocation).
class ServicioUbicacion {
  const ServicioUbicacion();

  Future<ResultadoGps> obtener() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return const GpsError(
          'La ubicación del teléfono está apagada. Activala para ver comercios cercanos.',
          activarServicio: true,
        );
      }
      var permiso = await Geolocator.checkPermission();
      if (permiso == LocationPermission.denied) {
        permiso = await Geolocator.requestPermission();
      }
      if (permiso == LocationPermission.denied) {
        return const GpsError('Sin permiso de ubicación. Podés elegir tu localidad a mano.');
      }
      if (permiso == LocationPermission.deniedForever) {
        return const GpsError(
          'El permiso de ubicación está bloqueado. Habilitalo en Ajustes o elegí tu localidad a mano.',
          irAAjustes: true,
        );
      }
      try {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
            timeLimit: Duration(seconds: 15),
          ),
        );
        return GpsOk(pos.latitude, pos.longitude);
      } catch (_) {
        final ultima = await Geolocator.getLastKnownPosition();
        if (ultima != null) return GpsOk(ultima.latitude, ultima.longitude);
        return const GpsError('No pudimos obtener tu ubicación. Probá de nuevo o elegí tu localidad.');
      }
    } catch (_) {
      return const GpsError('No pudimos obtener tu ubicación. Probá de nuevo o elegí tu localidad.');
    }
  }

  Future<void> abrirAjustesApp() => Geolocator.openAppSettings();
  Future<void> abrirAjustesUbicacion() => Geolocator.openLocationSettings();
}
