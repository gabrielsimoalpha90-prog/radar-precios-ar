import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formato.dart';
import '../../core/theme.dart';
import '../../state/providers.dart';
import '../../widgets/comunes.dart';
import '../../widgets/ios.dart';
import '../../widgets/tarjeta_producto.dart';
import '../alertas/alertas_screen.dart';
import '../buscar/buscar_screen.dart';
import '../gangas/gangas_screen.dart';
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
    final online = ref.watch(favoritosOnlineProvider);
    final alertas = ref.watch(alertasProvider);
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Favoritos'), actions: const [BotonMiLista()]),
      body: RefreshIndicator(
        onRefresh: () async {
          await Future.wait([
            ref.read(favoritosProvider.notifier).refrescar(),
            ref.read(favoritosOnlineProvider.notifier).actualizarPrecios(),
          ]);
        },
        child: ListView(
          padding: EdgeInsets.only(bottom: 24 + MediaQuery.paddingOf(context).bottom),
          children: [
            Card(
              margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: ListTile(
                leading: const Icon(Icons.notifications_active_outlined),
                title: const Text('Mis alertas de precio'),
                subtitle: Text(
                  alertas.isEmpty
                      ? 'Creá una desde cualquier producto'
                      : '${alertas.length} ${alertas.length == 1 ? 'alerta' : 'alertas'} · ${alertas.where((a) => a.activa).length} activas',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AlertasScreen())),
              ),
            ),
            if (online.isNotEmpty) ...[
              const TituloSeccion('Tiendas online', subtitulo: 'Revisamos el precio cada vez que abrís la app'),
              for (final f in online)
                Dismissible(
                  key: ValueKey('fav-online-${f.clave}'),
                  direction: DismissDirection.endToStart,
                  background: Container(
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 28),
                    child: const Icon(Icons.heart_broken_outlined),
                  ),
                  onDismissed: (_) => ref.read(favoritosOnlineProvider.notifier).quitar(f.clave),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: TarjetaSuave(
                      padding: const EdgeInsets.all(10),
                      onTap: () => abrirEnlace(context, Uri.tryParse(f.url)),
                      child: Row(
                        children: [
                          ImagenProducto(url: f.imagenUrl, ean: f.ean, tamano: 56),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  f.nombre,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w600, height: 1.2),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  f.tiendaNombre,
                                  style: TextStyle(fontSize: 12.5, color: cs.onSurface.withValues(alpha: 0.55)),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                Formato.pesos(f.precioActual ?? f.precioGuardado),
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                              ),
                              if (f.baja != null)
                                Pildora(
                                  texto: 'Bajó ${f.baja}%',
                                  color: RadarColors.verde,
                                  icono: Icons.south,
                                  chica: true,
                                )
                              else if ((f.precioActual ?? f.precioGuardado) > f.precioGuardado)
                                Text(
                                  'Subió',
                                  style: TextStyle(fontSize: 11.5, color: cs.onSurface.withValues(alpha: 0.5)),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
            if (favoritos.isEmpty && online.isEmpty)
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
            else if (favoritos.isNotEmpty) ...[
              TituloSeccion(
                'Precios de góndola · ${favoritos.length} ${favoritos.length == 1 ? 'producto' : 'productos'}',
              ),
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
