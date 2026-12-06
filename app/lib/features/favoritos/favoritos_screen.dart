import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/providers.dart';
import '../../widgets/comunes.dart';
import '../../widgets/tarjeta_producto.dart';
import '../alertas/alertas_screen.dart';
import '../buscar/buscar_screen.dart';
import '../lista/lista_screen.dart';

class FavoritosScreen extends ConsumerStatefulWidget {
  const FavoritosScreen({super.key});

  @override
  ConsumerState<FavoritosScreen> createState() => _FavoritosScreenState();
}

class _FavoritosScreenState extends ConsumerState<FavoritosScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(favoritosProvider.notifier).refrescar());
  }

  @override
  Widget build(BuildContext context) {
    final favoritos = ref.watch(favoritosProvider).values.toList();
    final alertas = ref.watch(alertasProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Favoritos'), actions: const [BotonMiLista()]),
      body: RefreshIndicator(
        onRefresh: () => ref.read(favoritosProvider.notifier).refrescar(),
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            Card(
              margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: ListTile(
                leading: const Icon(Icons.notifications_active_outlined),
                title: const Text('Mis alertas de precio'),
                subtitle: Text(alertas.isEmpty
                    ? 'Creá una desde cualquier producto'
                    : '${alertas.length} ${alertas.length == 1 ? 'alerta' : 'alertas'} · ${alertas.where((a) => a.activa).length} activas'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AlertasScreen())),
              ),
            ),
            if (favoritos.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 40),
                child: EstadoVacio(
                  icono: Icons.favorite_border,
                  titulo: 'Todavía no guardaste favoritos',
                  mensaje: 'Tocá el corazón en un producto para seguir su precio desde acá.',
                  accion: 'Buscar productos',
                  onAccion: () => irABuscar(ref),
                ),
              )
            else ...[
              TituloSeccion('${favoritos.length} ${favoritos.length == 1 ? 'producto' : 'productos'}'),
              for (final p in favoritos)
                Dismissible(
                  key: ValueKey('fav-${p.id}'),
                  direction: DismissDirection.endToStart,
                  background: Container(
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 28),
                    child: const Icon(Icons.heart_broken_outlined),
                  ),
                  onDismissed: (_) => ref.read(favoritosProvider.notifier).alternar(p),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: TarjetaProducto(producto: p),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
