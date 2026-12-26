import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/formato.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../features/producto/producto_screen.dart';
import '../state/providers.dart';
import 'comunes.dart';

void abrirProducto(BuildContext context, ProductoResumen p) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ProductoScreen(productoId: p.id, inicial: p),
    ),
  );
}

/// Fila de producto con su mejor precio (cerca o nacional).
class TarjetaProducto extends ConsumerWidget {
  const TarjetaProducto({super.key, required this.producto, this.onTap, this.trailing});

  final ProductoResumen producto;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = producto;
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final cerca = p.cercaPrecio != null;
    final precio = p.cercaPrecio ?? p.precioMin;
    final donde = cerca
        ? [
            p.cercaComercio,
            Formato.distancia(p.cercaDistanciaKm),
          ].whereType<String>().where((s) => s.isNotEmpty).join(' · ')
        : (p.comercioMin == null ? null : 'Más barato del país: ${p.comercioMin}');
    final iconos = ref.watch(categoriasProvider).valueOrNull;
    final icono = iconoCategoria(iconos?.where((c) => c.id == p.categoriaId).firstOrNull?.icono);

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap ?? () => abrirProducto(context, p),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ImagenProducto(url: p.imagenUrl, ean: p.ean, tamano: 80, icono: icono),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.nombre,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700, height: 1.2),
                    ),
                    if (p.subtitulo.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(p.subtitulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodySmall),
                      ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        if (cerca)
                          ChipInfo(
                            texto: p.cercaEstimado ? 'Cerca (ref. cadena)' : 'Cerca tuyo',
                            icono: Icons.near_me,
                            color: RadarColors.ahorro,
                          ),
                        if ((p.nComercios ?? 0) > 0)
                          ChipInfo(texto: '${p.nComercios} comercios', icono: Icons.storefront),
                        if ((p.nPromos ?? 0) > 0)
                          const ChipInfo(texto: 'Con promo', icono: Icons.local_offer, color: RadarColors.rojo),
                      ],
                    ),
                    if (donde != null && donde.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(donde, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodySmall),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    precio == null ? 'Sin precio' : Formato.pesos(precio),
                    style: t.titleMedium?.copyWith(
                      fontWeight: FontWeight.w900,
                      color: cs.primary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  if (precio != null)
                    Text(
                      cerca ? 'mejor cerca' : 'desde',
                      style: t.labelSmall?.copyWith(color: cs.onSurface.withValues(alpha: 0.55)),
                    ),
                  if (trailing != null) trailing!,
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tarjeta para la vista en cuadrícula: la foto del producto grande arriba, nombre y precio abajo.
class TarjetaProductoGrilla extends ConsumerWidget {
  const TarjetaProductoGrilla({super.key, required this.producto, this.onTap});

  final ProductoResumen producto;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = producto;
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final cerca = p.cercaPrecio != null;
    final precio = p.cercaPrecio ?? p.precioMin;
    final donde = cerca
        ? [p.cercaComercio, Formato.distancia(p.cercaDistanciaKm)]
              .whereType<String>()
              .where((s) => s.isNotEmpty)
              .join(' · ')
        : p.comercioMin;
    final iconos = ref.watch(categoriasProvider).valueOrNull;
    final icono = iconoCategoria(iconos?.where((c) => c.id == p.categoriaId).firstOrNull?.icono);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap ?? () => abrirProducto(context, p),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ColoredBox(
                color: Colors.white,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: LayoutBuilder(
                        builder: (_, c) => Center(
                          child: ImagenProducto(
                            url: p.imagenUrl,
                            ean: p.ean,
                            tamano: (c.maxWidth < c.maxHeight ? c.maxWidth : c.maxHeight) - 12,
                            icono: icono,
                          ),
                        ),
                      ),
                    ),
                    if ((p.nPromos ?? 0) > 0 || cerca)
                      Positioned(
                        left: 8,
                        top: 8,
                        child: ChipInfo(
                          texto: (p.nPromos ?? 0) > 0 ? 'Con promo' : 'Cerca tuyo',
                          icono: (p.nPromos ?? 0) > 0 ? Icons.local_offer : Icons.near_me,
                          color: (p.nPromos ?? 0) > 0 ? RadarColors.rojo : RadarColors.ahorro,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: 36,
                    child: Text(
                      p.nombre,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w700, height: 1.15),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    precio == null ? 'Sin precio' : Formato.pesos(precio),
                    maxLines: 1,
                    style: t.titleLarge?.copyWith(
                      fontWeight: FontWeight.w900,
                      color: cs.primary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  Text(
                    donde == null || donde.isEmpty ? (cerca ? 'mejor cerca' : 'desde') : donde,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.labelSmall?.copyWith(color: cs.onSurface.withValues(alpha: 0.6)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Productos en cuadrícula con fotos grandes o en lista, según [vistaGrillaProvider].
class ListaProductos extends ConsumerWidget {
  const ListaProductos({
    super.key,
    required this.productos,
    this.hayMas = false,
    this.controller,
    this.margenInferior = 24,
  });

  final List<ProductoResumen> productos;
  final bool hayMas;
  final ScrollController? controller;
  final double margenInferior;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final grilla = ref.watch(vistaGrillaProvider);
    final n = productos.length + (hayMas ? 1 : 0);
    const cargando = Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()));
    if (!grilla) {
      return ListView.builder(
        controller: controller,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.only(bottom: margenInferior),
        itemCount: n,
        itemBuilder: (_, i) => i >= productos.length
            ? cargando
            : Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: TarjetaProducto(producto: productos[i]),
              ),
      );
    }
    return GridView.builder(
      controller: controller,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(12, 0, 12, margenInferior),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 220,
        mainAxisExtent: 290,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
      ),
      itemCount: n,
      itemBuilder: (_, i) => i >= productos.length ? cargando : TarjetaProductoGrilla(producto: productos[i]),
    );
  }
}

/// Botón para pasar de cuadrícula con fotos a lista y al revés (se recuerda en el teléfono).
class BotonVista extends ConsumerWidget {
  const BotonVista({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final grilla = ref.watch(vistaGrillaProvider);
    return IconButton(
      tooltip: grilla ? 'Ver en lista' : 'Ver con fotos grandes',
      icon: Icon(grilla ? Icons.view_list_rounded : Icons.grid_view_rounded),
      onPressed: () {
        ref.read(vistaGrillaProvider.notifier).state = !grilla;
        ref.read(almacenProvider).guardarVistaGrilla(!grilla);
      },
    );
  }
}
