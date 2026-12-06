import 'package:flutter/material.dart';

import '../core/formato.dart';
import '../core/theme.dart';
import '../data/models.dart';
import 'comunes.dart';
import 'ios.dart';
import 'tarjeta_producto.dart';

/// Oferta en una sucursal o cadena: precio de lista tachado, precio promo y condiciones.
class TarjetaOferta extends StatelessWidget {
  const TarjetaOferta({super.key, required this.oferta, this.compacta = false});

  final Oferta oferta;
  final bool compacta;

  @override
  Widget build(BuildContext context) {
    final o = oferta;
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final donde = [
      o.comercio.isEmpty ? null : o.comercio,
      if (!o.estimado) o.sucursal ?? o.localidad,
      if (o.distanciaKm != null) Formato.distancia(o.distanciaKm),
    ].whereType<String>().where((s) => s.isNotEmpty).join(' · ');

    final precios = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Flexible(
              child: Text(
                Formato.pesos(o.precioPromo),
                style: t.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: RadarColors.ahorro,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(width: 6),
            if (o.descuentoPct >= 1)
              Text(
                '-${o.descuentoPct.round()} %',
                style: t.labelMedium?.copyWith(fontWeight: FontWeight.w800, color: RadarColors.ahorro),
              ),
          ],
        ),
        Text(
          Formato.pesos(o.precioLista),
          style: t.bodySmall?.copyWith(
            decoration: TextDecoration.lineThrough,
            color: cs.onSurface.withValues(alpha: 0.6),
          ),
        ),
      ],
    );

    final chips = Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        if (o.promo != null)
          ChipPromo(texto: textoPromo(o.promo!, o.precioLista), condicional: o.promo!.esCondicional, denso: true),
        if (o.esReal)
          const ChipInfo(
            texto: 'Más barato que lo habitual',
            icono: Icons.verified_outlined,
            color: RadarColors.ahorro,
          ),
        if (o.estimado) const ChipInfo(texto: 'Referencia de la cadena', icono: Icons.info_outline),
      ],
    );

    if (compacta) {
      return SizedBox(
        width: 210,
        child: Card(
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => abrirProducto(context, o.comoProducto),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      ImagenProducto(url: o.imagenUrl, tamano: 48),
                      const Spacer(),
                      if (o.descuentoPct >= 1)
                        BadgeDescuento(o.descuentoPct.round()),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    o.nombre,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const Spacer(),
                  precios,
                  if (donde.isNotEmpty) Text(donde, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodySmall),
                  if (o.promo != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: ChipPromo(
                        texto: textoPromo(o.promo!, o.precioLista),
                        condicional: o.promo!.esCondicional,
                        denso: true,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Card(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => abrirProducto(context, o.comoProducto),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ImagenProducto(url: o.imagenUrl, tamano: 56),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      o.nombre,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    if ([o.marca, o.presentacion].whereType<String>().isNotEmpty)
                      Text([o.marca, o.presentacion].whereType<String>().join(' · '), style: t.bodySmall),
                    const SizedBox(height: 4),
                    if (donde.isNotEmpty)
                      Row(
                        children: [
                          Icon(Icons.storefront_outlined, size: 14, color: cs.onSurface.withValues(alpha: 0.6)),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(donde, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodySmall),
                          ),
                        ],
                      ),
                    const SizedBox(height: 6),
                    chips,
                  ],
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(width: 96, child: precios),
            ],
          ),
        ),
      ),
    );
  }
}

/// Producto destacado del radar (bajas, mínimos, diferencias, promos).
class TarjetaDestacado extends StatelessWidget {
  const TarjetaDestacado({super.key, required this.destacado, required this.seccion});

  final Destacado destacado;
  final String seccion;

  @override
  Widget build(BuildContext context) {
    final d = destacado;
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final variacion = d.variacionPct ?? 0;
    final (etiqueta, detalle) = switch (seccion) {
      'bajas' => ('-${variacion.toStringAsFixed(0)} %', 'Antes ${Formato.pesos(d.valorAnterior)}'),
      'minimos' => ('Mínimo 90 días', 'Mínimo previo ${Formato.pesos(d.valorAnterior)}'),
      'diferencias' => (
        '+${variacion.toStringAsFixed(0)} % entre comercios',
        'Hasta ${Formato.pesos(d.valorAnterior)}',
      ),
      _ => ('-${variacion.toStringAsFixed(0)} %', 'Precio típico ${Formato.pesos(d.valorAnterior)}'),
    };
    return SizedBox(
      width: 200,
      child: Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => abrirProducto(context, d.comoProducto),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ImagenProducto(url: d.imagenUrl, tamano: 44),
                    const Spacer(),
                    Flexible(
                      flex: 3,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: seccion == 'diferencias' ? cs.primaryContainer : (seccion == 'minimos' ? RadarColors.verde : RadarColors.rojo),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          etiqueta,
                          maxLines: 2,
                          textAlign: TextAlign.end,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: seccion == 'diferencias' ? cs.onPrimaryContainer : Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  d.nombre,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                Text(
                  Formato.pesos(d.valorActual),
                  style: t.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: RadarColors.ahorro,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                Text(detalle, style: t.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                if (d.comercio != null)
                  Text(d.comercio!, style: t.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Fila horizontal desplazable con un título.
class Carrusel extends StatelessWidget {
  const Carrusel({
    super.key,
    required this.titulo,
    this.subtitulo,
    required this.hijos,
    this.alto = 250,
    this.accion,
    this.onAccion,
  });

  final String titulo;
  final String? subtitulo;
  final List<Widget> hijos;
  final double alto;
  final String? accion;
  final VoidCallback? onAccion;

  @override
  Widget build(BuildContext context) {
    if (hijos.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TituloSeccion(titulo, subtitulo: subtitulo, accion: accion, onAccion: onAccion),
        SizedBox(
          height: alto,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            scrollDirection: Axis.horizontal,
            itemCount: hijos.length,
            separatorBuilder: (_, _) => const SizedBox(width: 4),
            itemBuilder: (_, i) => hijos[i],
          ),
        ),
      ],
    );
  }
}
