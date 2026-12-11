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
              ImagenProducto(url: p.imagenUrl, ean: p.ean, tamano: 64, icono: icono),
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
