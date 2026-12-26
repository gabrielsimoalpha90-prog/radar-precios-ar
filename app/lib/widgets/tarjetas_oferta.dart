import 'package:flutter/material.dart';

import '../core/formato.dart';
import '../core/theme.dart';
import '../data/models.dart';
import 'comunes.dart';
import 'ios.dart';
import 'tarjeta_producto.dart';

/// Oferta en una sucursal o cadena: precio de lista tachado, precio promo, ahorro en pesos y condiciones.
class TarjetaOferta extends StatelessWidget {
  const TarjetaOferta({super.key, required this.oferta, this.compacta = false});

  final Oferta oferta;
  final bool compacta;

  @override
  Widget build(BuildContext context) {
    final o = oferta;
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final oscuro = cs.brightness == Brightness.dark;
    final colorAhorro = oscuro ? RadarColors.verdeOscuro : RadarColors.ahorro;
    final ahorroPesos = o.precioLista - o.precioPromo;
    final donde = [
      o.comercio.isEmpty ? null : o.comercio,
      if (!o.estimado) o.sucursal ?? o.localidad,
      if (o.distanciaKm != null) Formato.distancia(o.distanciaKm),
    ].whereType<String>().where((s) => s.isNotEmpty).join(' · ');

    final precios = Column(
      crossAxisAlignment: compacta ? CrossAxisAlignment.start : CrossAxisAlignment.end,
      children: [
        if (!compacta && o.descuentoPct >= 1) ...[
          BadgeDescuento(o.descuentoPct.round(), chica: true),
          const SizedBox(height: 4),
        ],
        Text(
          Formato.pesos(o.precioPromo),
          style: t.titleMedium?.copyWith(
            fontSize: compacta ? 17 : 18,
            fontWeight: FontWeight.w800,
            color: colorAhorro,
            letterSpacing: -0.4,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        if (o.precioLista > o.precioPromo)
          Text(
            Formato.pesos(o.precioLista),
            style: t.bodySmall?.copyWith(
              decoration: TextDecoration.lineThrough,
              color: cs.onSurface.withValues(alpha: 0.48),
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
      ],
    );

    final chips = Wrap(
      spacing: 5,
      runSpacing: 4,
      children: [
        if (ahorroPesos >= 100) BadgeAhorro(ahorroPesos, chica: true),
        if (o.promo != null)
          ChipPromo(texto: textoPromo(o.promo!, o.precioLista), condicional: o.promo!.esCondicional, denso: true),
        if (o.esReal)
          ChipInfo(
            texto: 'Oferta real',
            icono: Icons.verified_outlined,
            color: colorAhorro,
          ),
        if (o.estimado) const ChipInfo(texto: 'Ref. cadena', icono: Icons.info_outline),
      ],
    );

    if (compacta) {
      return SizedBox(
        width: 214,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
          child: TarjetaSuave(
            radio: 18,
            padding: const EdgeInsets.all(12),
            onTap: () => abrirProducto(context, o.comoProducto),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: LayoutBuilder(
                          builder: (_, c) => Center(
                            child: ImagenProducto(
                              url: o.imagenUrl,
                              ean: o.ean,
                              tamano: (c.maxWidth < c.maxHeight ? c.maxWidth : c.maxHeight).clamp(56.0, 150.0),
                            ),
                          ),
                        ),
                      ),
                      if (o.descuentoPct >= 1)
                        Positioned(right: 0, top: 0, child: BadgeDescuento(o.descuentoPct.round())),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  o.nombre,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700, height: 1.2),
                ),
                if (donde.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(donde, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodySmall),
                  ),
                const SizedBox(height: 6),
                precios,
                if (ahorroPesos >= 100) ...[
                  const SizedBox(height: 4),
                  BadgeAhorro(ahorroPesos, chica: true),
                ] else if (o.promo != null) ...[
                  const SizedBox(height: 4),
                  ChipPromo(
                    texto: textoPromo(o.promo!, o.precioLista),
                    condicional: o.promo!.esCondicional,
                    denso: true,
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: TarjetaSuave(
        radio: 18,
        padding: const EdgeInsets.all(12),
        onTap: () => abrirProducto(context, o.comoProducto),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ImagenProducto(url: o.imagenUrl, ean: o.ean, tamano: 68),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    o.nombre,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700, height: 1.2),
                  ),
                  if ([o.marca, o.presentacion].whereType<String>().isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        [o.marca, o.presentacion].whereType<String>().join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.bodySmall,
                      ),
                    ),
                  const SizedBox(height: 4),
                  if (donde.isNotEmpty)
                    Row(
                      children: [
                        Icon(Icons.storefront_outlined, size: 14, color: cs.onSurface.withValues(alpha: 0.58)),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(donde, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodySmall),
                        ),
                      ],
                    ),
                  const SizedBox(height: 7),
                  chips,
                ],
              ),
            ),
            const SizedBox(width: 10),
            ConstrainedBox(constraints: const BoxConstraints(minWidth: 82), child: precios),
          ],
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
    final oscuro = cs.brightness == Brightness.dark;
    final colorAhorro = oscuro ? RadarColors.verdeOscuro : RadarColors.ahorro;
    final variacion = d.variacionPct ?? 0;
    final (etiqueta, detalle) = switch (seccion) {
      'bajas' => ('-${variacion.toStringAsFixed(0)}%', 'Antes ${Formato.pesos(d.valorAnterior)}'),
      'minimos' => ('Mínimo 90 días', 'Previo ${Formato.pesos(d.valorAnterior)}'),
      'diferencias' => (
        '+${variacion.toStringAsFixed(0)}% dif.',
        'Hasta ${Formato.pesos(d.valorAnterior)}',
      ),
      _ => ('-${variacion.toStringAsFixed(0)}%', 'Típico ${Formato.pesos(d.valorAnterior)}'),
    };
    return SizedBox(
      width: 204,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
        child: TarjetaSuave(
          radio: 18,
          padding: const EdgeInsets.all(12),
          onTap: () => abrirProducto(context, d.comoProducto),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ImagenProducto(url: d.imagenUrl, ean: d.ean, tamano: 54),
                  const Spacer(),
                  Flexible(
                    flex: 3,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: seccion == 'diferencias'
                            ? cs.primaryContainer
                            : (seccion == 'minimos' ? RadarColors.verde : RadarColors.rojo),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        etiqueta,
                        maxLines: 2,
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: seccion == 'diferencias' ? cs.onPrimaryContainer : Colors.white,
                          fontFeatures: const [FontFeature.tabularFigures()],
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
                style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700, height: 1.2),
              ),
              const Spacer(),
              Text(
                Formato.pesos(d.valorActual),
                style: t.titleMedium?.copyWith(
                  fontSize: 17.5,
                  fontWeight: FontWeight.w800,
                  color: colorAhorro,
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
    this.alto = 258,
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
            separatorBuilder: (_, _) => const SizedBox(width: 2),
            itemBuilder: (_, i) => hijos[i],
          ),
        ),
      ],
    );
  }
}
