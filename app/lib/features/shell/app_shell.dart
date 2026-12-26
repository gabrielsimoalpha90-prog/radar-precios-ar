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
import '../../data/tiendas.dart';
import '../../state/providers.dart';
import '../../widgets/ios.dart';

/// Navegación principal: Inicio, Categorías, Buscar, Favoritos y Cuenta.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> with WidgetsBindingObserver {
  DateTime _actualizado = DateTime.now();
  final List<StreamSubscription<Object>> _subs = [];

  static const _pantallas = [InicioScreen(), CategoriasScreen(), BuscarScreen(), FavoritosScreen(), CuentaScreen()];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _alIniciar());
  }

  Future<void> _alIniciar() async {
    final push = ref.read(pushProvider);
    await push.iniciar();
    _subs.add(
      push.aperturas.listen((id) {
        if (!mounted) return;
        Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ProductoScreen(productoId: id)));
      }),
    );
    _subs.add(
      push.avisos.listen((a) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${a.titulo}\n${a.cuerpo}'),
            action: a.productoId == null
                ? null
                : SnackBarAction(
                    label: 'Ver',
                    onPressed: () => Navigator.of(
                      context,
                    ).push(MaterialPageRoute<void>(builder: (_) => ProductoScreen(productoId: a.productoId!))),
                  ),
          ),
        );
      }),
    );

    // Favoritos de tiendas online: se revisa el precio de hoy y se avisa si alguno bajó.
    unawaited(
      ref
          .read(favoritosOnlineProvider.notifier)
          .actualizarPrecios()
          .then((bajaron) {
            if (bajaron.isEmpty || !mounted) return;
            final f = bajaron.first;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                duration: const Duration(seconds: 8),
                content: Text(
                  bajaron.length == 1
                      ? 'Bajó ${f.baja}%: ${f.nombre} en ${f.tiendaNombre}.'
                      : 'Bajaron de precio ${bajaron.length} de tus favoritos online.',
                ),
                action: SnackBarAction(label: 'Ver', onPressed: () => ref.read(pestanaProvider.notifier).state = 3),
              ),
            );
          })
          .catchError((_) {}),
    );

    // Sin notificaciones push: avisamos al abrir la app si alguna alerta se cumplió.
    if (ref.read(alertasProvider).isEmpty) return;
    try {
      final estados = await ref.read(estadoAlertasProvider.future);
      final cumplidas = estados.where((e) => e.cumplida).length;
      if (cumplidas == 0 || !mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 8),
          content: Text(
            cumplidas == 1 ? 'Se cumplió una de tus alertas de precio.' : 'Se cumplieron $cumplidas alertas de precio.',
          ),
          action: SnackBarAction(
            label: 'Ver',
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AlertasScreen())),
          ),
        ),
      );
    } catch (_) {}
  }

  /// Al volver a la app después de un rato, se piden los precios de nuevo (no hace falta tirar para actualizar).
  @override
  void didChangeAppLifecycleState(AppLifecycleState estado) {
    if (estado != AppLifecycleState.resumed) return;
    if (DateTime.now().difference(_actualizado) < const Duration(minutes: 30)) return;
    _actualizado = DateTime.now();
    ref.invalidate(estadoDatosProvider);
    ref.invalidate(radarProvider);
    ref.invalidate(gangasProvider);
    ref.invalidate(promosDelDiaProvider);
    unawaited(ref.read(favoritosProvider.notifier).refrescar());
    unawaited(ref.read(favoritosOnlineProvider.notifier).actualizarPrecios().then((_) {}).catchError((_) {}));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pestana = ref.watch(pestanaProvider);
    final int nFav =
        ref.watch(favoritosProvider.select((f) => f.length)) +
        ref.watch(favoritosOnlineProvider.select((List<FavoritoOnline> f) => f.length));
    return PopScope(
      canPop: pestana == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) ref.read(pestanaProvider.notifier).state = 0;
      },
      child: Scaffold(
        extendBody: true,
        body: IndexedStack(index: pestana, children: _pantallas),
        bottomNavigationBar: BarraPestanas(
          actual: pestana,
          onCambio: (i) {
            ref.read(pestanaProvider.notifier).state = i;
            if (i == 2) ref.read(pedidoBusquedaProvider.notifier).state++;
          },
          items: [
            const ItemPestana(Icons.radar_outlined, Icons.radar, 'Inicio'),
            const ItemPestana(Icons.grid_view_outlined, Icons.grid_view_rounded, 'Categorías'),
            const ItemPestana(Icons.search, Icons.search, 'Buscar'),
            ItemPestana(Icons.favorite_border, Icons.favorite, 'Favoritos', insignia: nFav),
            const ItemPestana(Icons.person_outline, Icons.person, 'Cuenta'),
          ],
        ),
      ),
    );
  }
}

class ItemPestana {
  const ItemPestana(this.icono, this.iconoActivo, this.texto, {this.insignia = 0});
  final IconData icono;
  final IconData iconoActivo;
  final String texto;
  final int insignia;
}

/// Barra de pestañas inferior de vidrio esmerilado, al estilo iOS.
class BarraPestanas extends StatelessWidget {
  const BarraPestanas({super.key, required this.actual, required this.onCambio, required this.items});

  final int actual;
  final ValueChanged<int> onCambio;
  final List<ItemPestana> items;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Vidrio(
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 58,
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
                  child: Semantics(
                    selected: i == actual,
                    button: true,
                    label: items[i].texto,
                    excludeSemantics: true,
                    child: Presionable(
                      escala: 0.9,
                      onTap: () => onCambio(i),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Badge(
                            isLabelVisible: items[i].insignia > 0,
                            label: Text('${items[i].insignia}'),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 220),
                              curve: Curves.easeOutCubic,
                              padding: EdgeInsets.symmetric(horizontal: i == actual ? 16 : 10, vertical: 3),
                              decoration: BoxDecoration(
                                color: i == actual ? cs.primary.withValues(alpha: 0.12) : Colors.transparent,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 180),
                                child: Icon(
                                  i == actual ? items[i].iconoActivo : items[i].icono,
                                  key: ValueKey(i == actual),
                                  size: 23,
                                  color: i == actual ? cs.primary : cs.onSurface.withValues(alpha: 0.45),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            items[i].texto,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: i == actual ? cs.primary : cs.onSurface.withValues(alpha: 0.5),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
