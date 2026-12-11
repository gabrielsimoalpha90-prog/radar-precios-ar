import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/env.dart';
import 'core/theme.dart';
import 'data/almacen_local.dart';
import 'features/shell/app_shell.dart';
import 'features/shell/bienvenida_screen.dart';
import 'services/cache_imagenes.dart';
import 'state/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Caché de imágenes en RAM ampliada para evitar redescargas al navegar o scrollear.
  PaintingBinding.instance.imageCache.maximumSize = 350;
  PaintingBinding.instance.imageCache.maximumSizeBytes = 120 * 1024 * 1024;
  unawaited(CacheDiscoImagenes.instancia.limpiarAntiguas());

  await initializeDateFormatting('es_AR');
  final prefs = await SharedPreferences.getInstance();

  if (Env.backendConfigurado) {
    try {
      await Supabase.initialize(
        url: Env.supabaseUrl,
        anonKey: Env.supabaseAnonKey,
        authOptions: const FlutterAuthClientOptions(authFlowType: AuthFlowType.pkce),
      );
    } catch (_) {
      // Sin conexión al iniciar: la app sigue con lo guardado en el teléfono.
    }
  }

  runApp(ProviderScope(overrides: [almacenProvider.overrideWithValue(AlmacenLocal(prefs))], child: const RadarApp()));
}

class RadarApp extends ConsumerStatefulWidget {
  const RadarApp({super.key});

  @override
  ConsumerState<RadarApp> createState() => _RadarAppState();
}

class _RadarAppState extends ConsumerState<RadarApp> {
  late bool _bienvenida = !ref.read(almacenProvider).onboardingVisto();

  void _terminarBienvenida() {
    ref.read(almacenProvider).marcarOnboardingVisto();
    setState(() => _bienvenida = false);
  }

  @override
  Widget build(BuildContext context) {
    final tema = ref.watch(ajustesProvider.select((a) => a.tema));
    return MaterialApp(
      title: 'Radar de Precios',
      debugShowCheckedModeBanner: false,
      theme: RadarTheme.claro(),
      darkTheme: RadarTheme.oscuro(),
      themeMode: tema,
      locale: const Locale('es', 'AR'),
      supportedLocales: const [Locale('es', 'AR'), Locale('es')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: _bienvenida ? BienvenidaScreen(onListo: _terminarBienvenida) : const AppShell(),
    );
  }
}
