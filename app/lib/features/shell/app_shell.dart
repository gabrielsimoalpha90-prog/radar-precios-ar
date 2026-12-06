import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../alertas/alertas_screen.dart';
import '../buscar/buscar_screen.dart';
import '../categorias/categorias_screen.dart';
import '../cuenta/cuenta_screen.dart';
import '../favoritos/favoritos_screen.dart';
import '../inicio/inicio_screen.dart';
import '../producto/producto_screen.dart';
import '../../state/providers.dart';

/// Navegación principal: Inicio, Categorías, Buscar, Favoritos y Cuenta.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  final List<StreamSubscription<Object>> _subs = [];

  static const _pantallas = [
    InicioScreen(),
    CategoriasScreen(),
    BuscarScreen(),
    FavoritosScreen(),
    CuentaScreen(),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _alIniciar());
  }

  Future<void> _alIniciar() async {
    final push = ref.read(pushProvider);
    await push.iniciar();
    _subs.add(push.aperturas.listen((id) {
      if (!mounted) return;
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ProductoScreen(productoId: id)));
    }));
    _subs.add(push.avisos.listen((a) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('${a.titulo}\n${a.cuerpo}'),
        action: a.productoId == null
            ? null
            : SnackBarAction(
                label: 'Ver',
                onPressed: () => Navigator.of(context)
                    .push(MaterialPageRoute<void>(builder: (_) => ProductoScreen(productoId: a.productoId!))),
              ),
      ));
    }));

    // Sin notificaciones push: avisamos al abrir la app si alguna alerta se cumplió.
    if (ref.read(alertasProvider).isEmpty) return;
    try {
      final estados = await ref.read(estadoAlertasProvider.future);
      final cumplidas = estados.where((e) => e.cumplida).length;
      if (cumplidas == 0 || !mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        duration: const Duration(seconds: 8),
        content: Text(cumplidas == 1 ? 'Se cumplió una de tus alertas de precio.' : 'Se cumplieron $cumplidas alertas de precio.'),
        action: SnackBarAction(
          label: 'Ver',
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AlertasScreen())),
        ),
      ));
    } catch (_) {}
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pestana = ref.watch(pestanaProvider);
    final nFav = ref.watch(favoritosProvider.select((f) => f.length));
    return PopScope(
      canPop: pestana == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) ref.read(pestanaProvider.notifier).state = 0;
      },
      child: Scaffold(
        body: IndexedStack(index: pestana, children: _pantallas),
        bottomNavigationBar: NavigationBar(
          selectedIndex: pestana,
          onDestinationSelected: (i) {
            ref.read(pestanaProvider.notifier).state = i;
            if (i == 2) ref.read(pedidoBusquedaProvider.notifier).state++;
          },
          destinations: [
            const NavigationDestination(icon: Icon(Icons.radar_outlined), selectedIcon: Icon(Icons.radar), label: 'Inicio'),
            const NavigationDestination(
                icon: Icon(Icons.grid_view_outlined), selectedIcon: Icon(Icons.grid_view_rounded), label: 'Categorías'),
            const NavigationDestination(icon: Icon(Icons.search), label: 'Buscar'),
            NavigationDestination(
              icon: Badge(isLabelVisible: nFav > 0, label: Text('$nFav'), child: const Icon(Icons.favorite_border)),
              selectedIcon: const Icon(Icons.favorite),
              label: 'Favoritos',
            ),
            const NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Cuenta'),
          ],
        ),
      ),
    );
  }
}
