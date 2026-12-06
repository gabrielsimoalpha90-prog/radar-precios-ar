import 'dart:async';
import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../core/env.dart';
import '../data/api.dart';

/// Mensaje recibido mientras la app está abierta.
class AvisoPush {
  const AvisoPush({required this.titulo, required this.cuerpo, this.productoId});
  final String titulo;
  final String cuerpo;
  final int? productoId;
}

@pragma('vm:entry-point')
Future<void> _mensajeEnSegundoPlano(RemoteMessage message) async {
  // Las notificaciones con título/cuerpo las muestra el sistema operativo.
}

/// Notificaciones push con Firebase Cloud Messaging.
///
/// Se activan solo si la app se compiló con las credenciales de Firebase
/// (ver docs/NOTIFICACIONES.md). Sin ellas, las alertas siguen funcionando dentro
/// de la app cada vez que se abre.
class ServicioPush {
  ServicioPush(this._api);

  final ApiRadar _api;
  final _avisos = StreamController<AvisoPush>.broadcast();
  final _aperturas = StreamController<int>.broadcast();
  bool _iniciado = false;

  Stream<AvisoPush> get avisos => _avisos.stream;

  /// Ids de producto de las notificaciones que el usuario tocó.
  Stream<int> get aperturas => _aperturas.stream;

  bool get disponible => Env.firebaseConfigurado && !kIsWeb;

  Future<void> iniciar() async {
    if (_iniciado || !disponible) return;
    final appId = Platform.isIOS ? Env.firebaseAppIdIos : Env.firebaseAppIdAndroid;
    if (appId.isEmpty) return;
    try {
      await Firebase.initializeApp(
        options: FirebaseOptions(
          apiKey: Env.firebaseApiKey,
          appId: appId,
          messagingSenderId: Env.firebaseSenderId,
          projectId: Env.firebaseProjectId,
          iosBundleId: Env.appId,
        ),
      );
      FirebaseMessaging.onBackgroundMessage(_mensajeEnSegundoPlano);
      FirebaseMessaging.onMessage.listen((m) {
        final n = m.notification;
        _avisos.add(
          AvisoPush(
            titulo: n?.title ?? 'Radar de Precios',
            cuerpo: n?.body ?? '',
            productoId: int.tryParse('${m.data['producto_id'] ?? ''}'),
          ),
        );
      });
      FirebaseMessaging.onMessageOpenedApp.listen(_abrir);
      final inicial = await FirebaseMessaging.instance.getInitialMessage();
      if (inicial != null) _abrir(inicial);
      _iniciado = true;
    } catch (e) {
      debugPrint('Push no disponible: $e');
    }
  }

  void _abrir(RemoteMessage m) {
    final id = int.tryParse('${m.data['producto_id'] ?? ''}');
    if (id != null) _aperturas.add(id);
  }

  /// Pide permiso y registra el token del dispositivo en el backend.
  Future<bool> activar() async {
    await iniciar();
    if (!_iniciado) return false;
    try {
      final permiso = await FirebaseMessaging.instance.requestPermission(alert: true, badge: true, sound: true);
      if (permiso.authorizationStatus == AuthorizationStatus.denied) return false;
      if (!await _api.asegurarSesion()) return false;
      final token = await FirebaseMessaging.instance.getToken();
      if (token == null) return false;
      await _api.registrarDispositivo(token, Platform.isIOS ? 'ios' : 'android');
      FirebaseMessaging.instance.onTokenRefresh.listen((t) {
        _api.registrarDispositivo(t, Platform.isIOS ? 'ios' : 'android');
      });
      return true;
    } catch (e) {
      debugPrint('No se pudo activar push: $e');
      return false;
    }
  }

  void dispose() {
    _avisos.close();
    _aperturas.close();
  }
}
