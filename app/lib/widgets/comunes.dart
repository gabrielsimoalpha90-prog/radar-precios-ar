import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/formato.dart';
import '../core/promo_calc.dart';
import '../core/theme.dart';
import '../data/api.dart';
import '../services/cache_imagenes.dart';
import '../state/providers.dart';
import 'ubicacion_sheet.dart';

/// Íconos de categorías (mapa fijo para que el compilador conserve solo estos).
const iconosCategoria = <String, IconData>{
  'kitchen': Icons.kitchen_outlined,
  'local_drink': Icons.local_drink_outlined,
  'wine_bar': Icons.wine_bar_outlined,
  'egg': Icons.egg_outlined,
  'set_meal': Icons.set_meal_outlined,
  'eco': Icons.eco_outlined,
  'ac_unit': Icons.ac_unit,
  'bakery_dining': Icons.bakery_dining_outlined,
  'cookie': Icons.cookie_outlined,
  'cleaning_services': Icons.cleaning_services_outlined,
  'spa': Icons.spa_outlined,
  'child_friendly': Icons.child_friendly_outlined,
  'pets': Icons.pets,
  'home': Icons.home_outlined,
  'blender': Icons.blender_outlined,
  'tv': Icons.tv,
  'smartphone': Icons.smartphone,
  'computer': Icons.computer,
  'devices': Icons.devices_other,
  'weekend': Icons.weekend_outlined,
  'handyman': Icons.handyman_outlined,
  'category': Icons.category_outlined,
  'local_florist': Icons.local_florist_outlined,
  'checkroom': Icons.checkroom_outlined,
  'toys': Icons.toys_outlined,
  'menu_book': Icons.menu_book_outlined,
};

IconData iconoCategoria(String? nombre) => iconosCategoria[nombre] ?? Icons.shopping_bag_outlined;

/// Esqueleto animado suave (shimmer liviano sin dependencias externas).
class ShimmerBox extends StatefulWidget {
  const ShimmerBox({super.key, this.width, this.height, this.radio = 10});

  final double? width;
  final double? height;
  final double radio;

  @override
  State<ShimmerBox> createState() => _ShimmerBoxState();
}

class _ShimmerBoxState extends State<ShimmerBox> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final oscuro = cs.brightness == Brightness.dark;
    final base = oscuro ? const Color(0xFF232328) : const Color(0xFFE7E9F0);
    final brillo = oscuro ? const Color(0xFF32323A) : const Color(0xFFF3F4F8);
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, _) => Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: Color.lerp(base, brillo, Curves.easeInOut.transform(_ctrl.value)),
          borderRadius: BorderRadius.circular(widget.radio),
        ),
      ),
    );
  }
}

/// Foto del producto con caché en disco + RAM, redimensionamiento dinámico de CDN,
/// cabeceras móviles, shimmer mientras carga y respaldo automático por tiendas y EAN.
class ImagenProducto extends ConsumerStatefulWidget {
  const ImagenProducto({
    super.key,
    this.url,
    this.respaldos = const [],
    this.ean,
    this.tamano = 56,
    this.icono = Icons.shopping_bag_outlined,
  });

  final String? url;
  final List<String> respaldos;
  final String? ean;
  final double tamano;
  final IconData icono;

  @override
  ConsumerState<ImagenProducto> createState() => _ImagenProductoState();
}

class _ImagenProductoState extends ConsumerState<ImagenProducto> {
  int _indice = 0;
  String? _urlDisco;
  File? _archivoDisco;

  List<String> get _urls => {
    if (widget.url != null && widget.url!.startsWith('http')) widget.url!,
    ...widget.respaldos.where((u) => u.startsWith('http')),
  }.toList();

  @override
  void didUpdateWidget(covariant ImagenProducto old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url || old.ean != widget.ean) {
      _indice = 0;
      _urlDisco = null;
      _archivoDisco = null;
    }
  }

  void _siguiente() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        setState(() {
          _indice++;
          _urlDisco = null;
          _archivoDisco = null;
        });
      }
    });
  }

  void _buscarEnDisco(String urlOpt) {
    if (kIsWeb || _urlDisco == urlOpt) return;
    _urlDisco = urlOpt;
    unawaited(
      CacheDiscoImagenes.instancia.obtenerEnDisco(urlOpt).then((f) {
        if (!mounted || _urlDisco != urlOpt) return;
        if (f != null) {
          setState(() => _archivoDisco = f);
        } else {
          // Guarda en disco en segundo plano para próximas aperturas.
          unawaited(CacheDiscoImagenes.instancia.descargarYGuardar(urlOpt));
        }
      }),
    );
  }

  Widget _foto(String rawUrl, Widget placeholder, double dpr) {
    final t = widget.tamano;
    final anchoPx = (t * dpr).round().clamp(96, 600);
    final urlOpt = optimizarUrlImagen(rawUrl, anchoPx: anchoPx);
    _buscarEnDisco(urlOpt);

    final pad = (t * 0.06).clamp(2.0, 6.0);
    final archivo = _urlDisco == urlOpt ? _archivoDisco : null;

    Widget envolver(Widget img, bool lista) => AnimatedOpacity(
      opacity: lista ? 1 : 0,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      child: ColoredBox(
        color: lista ? Colors.white : Colors.transparent,
        child: Padding(padding: EdgeInsets.all(pad), child: img),
      ),
    );

    final imagenWidget = archivo != null
        ? Image.file(
            archivo,
            width: t,
            height: t,
            fit: BoxFit.contain,
            cacheWidth: anchoPx,
            filterQuality: FilterQuality.medium,
            gaplessPlayback: true,
            frameBuilder: (_, child, frame, sincronica) => sincronica ? envolver(child, true) : envolver(child, frame != null),
            errorBuilder: (_, _, _) {
              _siguiente();
              return const SizedBox.shrink();
            },
          )
        : Image.network(
            urlOpt,
            headers: headersImagen,
            width: t,
            height: t,
            fit: BoxFit.contain,
            cacheWidth: anchoPx,
            filterQuality: FilterQuality.medium,
            gaplessPlayback: true,
            frameBuilder: (_, child, frame, sincronica) => sincronica ? envolver(child, true) : envolver(child, frame != null),
            errorBuilder: (_, _, _) {
              _siguiente();
              return const SizedBox.shrink();
            },
          );

    return Stack(
      fit: StackFit.expand,
      children: [
        ShimmerBox(width: t, height: t, radio: t * 0.2),
        imagenWidget,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final oscuro = cs.brightness == Brightness.dark;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final t = widget.tamano;
    final radio = BorderRadius.circular(t * 0.2);

    final placeholder = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [cs.surfaceContainerHigh, cs.surfaceContainer],
        ),
      ),
      child: Center(
        child: Icon(widget.icono, color: cs.onSurface.withValues(alpha: 0.34), size: t * 0.44),
      ),
    );

    final urls = _urls;
    Widget contenido;
    if (_indice < urls.length) {
      contenido = _foto(urls[_indice], placeholder, dpr);
    } else if (widget.ean != null && widget.ean!.length >= 8) {
      contenido = ref
          .watch(fotoPorEanProvider(widget.ean!))
          .maybeWhen(
            data: (u) => u == null || urls.contains(u) ? placeholder : _foto(u, placeholder, dpr),
            orElse: () => placeholder,
          );
    } else {
      contenido = placeholder;
    }

    return Container(
      width: t,
      height: t,
      decoration: BoxDecoration(
        borderRadius: radio,
        border: Border.all(
          color: oscuro ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.06),
          width: 0.8,
        ),
      ),
      child: ClipRRect(borderRadius: radio, child: contenido),
    );
  }
}

/// "Fuente: … · Actualizado: …" — cada precio muestra su origen y fecha.
class FuenteFecha extends StatelessWidget {
  const FuenteFecha({super.key, this.fuente = 'Precios Claros (SEPA)', this.fecha, this.estimado = false});

  final String fuente;
  final DateTime? fecha;
  final bool estimado;

  @override
  Widget build(BuildContext context) {
    final estilo = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6));
    final partes = <String>[
      'Fuente: $fuente',
      if (fecha != null) 'Actualizado: ${Formato.fecha(fecha)}',
      if (estimado) 'Precio de referencia de la cadena',
    ];
    return Text(partes.join(' · '), style: estilo);
  }
}

class TituloSeccion extends StatelessWidget {
  const TituloSeccion(this.titulo, {super.key, this.subtitulo, this.accion, this.onAccion});

  final String titulo;
  final String? subtitulo;
  final String? accion;
  final VoidCallback? onAccion;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 8, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(titulo, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                if (subtitulo != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      subtitulo!,
                      style: t.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (accion != null) TextButton(onPressed: onAccion, child: Text(accion!)),
        ],
      ),
    );
  }
}

class EstadoVacio extends StatelessWidget {
  const EstadoVacio({super.key, required this.icono, required this.titulo, this.mensaje, this.accion, this.onAccion});

  final IconData icono;
  final String titulo;
  final String? mensaje;
  final String? accion;
  final VoidCallback? onAccion;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(color: cs.secondaryContainer, shape: BoxShape.circle),
            child: Icon(icono, size: 36, color: cs.onSecondaryContainer),
          ),
          const SizedBox(height: 16),
          Text(
            titulo,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          if (mensaje != null) ...[
            const SizedBox(height: 8),
            Text(
              mensaje!,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: cs.onSurface.withValues(alpha: 0.7)),
            ),
          ],
          if (accion != null) ...[
            const SizedBox(height: 16),
            FilledButton.tonal(onPressed: onAccion, child: Text(accion!)),
          ],
        ],
      ),
    );
  }
}

class EstadoError extends StatelessWidget {
  const EstadoError({super.key, required this.error, this.onReintentar});

  final Object error;
  final VoidCallback? onReintentar;

  @override
  Widget build(BuildContext context) {
    final sinBackend = error is BackendNoConfigurado;
    return EstadoVacio(
      icono: sinBackend ? Icons.cloud_off_outlined : Icons.wifi_off_rounded,
      titulo: sinBackend ? 'Servidor no configurado' : 'No pudimos cargar los datos',
      mensaje: mensajeError(error),
      accion: onReintentar == null || sinBackend ? null : 'Reintentar',
      onAccion: onReintentar,
    );
  }
}

/// Esqueleto animado tipo shimmer mientras carga una lista de productos u ofertas.
class CargandoLista extends StatelessWidget {
  const CargandoLista({super.key, this.filas = 6});

  final int filas;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: List.generate(
        filas,
        (_) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const ShimmerBox(width: 64, height: 64, radio: 14),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ShimmerBox(height: 14, width: double.infinity, radio: 6),
                        SizedBox(height: 8),
                        ShimmerBox(height: 12, width: 150, radio: 6),
                        SizedBox(height: 10),
                        Row(
                          children: [
                            ShimmerBox(height: 20, width: 72, radio: 999),
                            SizedBox(width: 6),
                            ShimmerBox(height: 20, width: 64, radio: 999),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      ShimmerBox(height: 18, width: 72, radio: 6),
                      SizedBox(height: 6),
                      ShimmerBox(height: 12, width: 48, radio: 6),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Esqueleto animado para carruseles horizontales (Gangas y Ofertas).
class CargandoCarrusel extends StatelessWidget {
  const CargandoCarrusel({super.key, this.alto = 290, this.items = 3});

  final double alto;
  final int items;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 18, 20, 12),
          child: ShimmerBox(height: 22, width: 170, radio: 8),
        ),
        SizedBox(
          height: alto,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: items,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (_, _) => SizedBox(
              width: 174,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Center(child: ShimmerBox(width: 104, height: 104, radio: 18)),
                      const SizedBox(height: 12),
                      const ShimmerBox(height: 14, width: double.infinity, radio: 6),
                      const SizedBox(height: 6),
                      const ShimmerBox(height: 12, width: 110, radio: 6),
                      const Spacer(),
                      const ShimmerBox(height: 11, width: 64, radio: 5),
                      const SizedBox(height: 6),
                      const ShimmerBox(height: 20, width: 96, radio: 6),
                      const SizedBox(height: 8),
                      const ShimmerBox(height: 18, width: 120, radio: 999),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Etiqueta de promoción.
class ChipPromo extends StatelessWidget {
  const ChipPromo({super.key, required this.texto, this.condicional = false, this.denso = false});

  final String texto;
  final bool condicional;
  final bool denso;

  @override
  Widget build(BuildContext context) {
    final oscuro = Theme.of(context).brightness == Brightness.dark;
    final base = condicional ? RadarColors.advertencia : RadarColors.rojo;
    final fondo = base.withValues(alpha: oscuro ? 0.22 : 0.10);
    final color = oscuro ? Colors.white : base;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: denso ? 6 : 8, vertical: denso ? 2 : 4),
      decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(condicional ? Icons.credit_card : Icons.local_offer, size: denso ? 12 : 14, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              texto,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: denso ? 11 : 12, fontWeight: FontWeight.w700, color: color),
            ),
          ),
        ],
      ),
    );
  }
}

class ChipInfo extends StatelessWidget {
  const ChipInfo({super.key, required this.texto, this.icono, this.color});

  final String texto;
  final IconData? icono;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final c = color ?? cs.onSurface.withValues(alpha: 0.7);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: (color ?? cs.onSurface).withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icono != null) ...[Icon(icono, size: 13, color: c), const SizedBox(width: 4)],
          Flexible(
            child: Text(
              texto,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: c),
            ),
          ),
        ],
      ),
    );
  }
}

/// Acorta las leyendas que informan los comercios ("… - Vigencia: Desde … Hasta el 13/12/2026 - Stock: …").
String leyendaCorta(String leyenda) {
  var t = leyenda.replaceAll(RegExp(r'\s+'), ' ').trim();
  final hasta = RegExp(
    r'(?:hasta|al)(?: el)? (\d{1,2}/\d{1,2})/\d{2,4}',
    caseSensitive: false,
  ).allMatches(t).map((m) => m.group(1)).lastOrNull;
  t = t
      .replaceAll(RegExp(r'\s*[-.,]?\s*Stock:.*$', caseSensitive: false), '')
      .replaceAll(RegExp(r'\s*[-.,]?\s*Vigencia:?.*$', caseSensitive: false), '')
      .replaceAll(RegExp(r'\s*v[aá]lida desde.*$', caseSensitive: false), '')
      .replaceAll(RegExp(r'\s*hasta agotar.*$', caseSensitive: false), '')
      .replaceAll(RegExp(r'[\s.,;-]+$'), '')
      .trim();
  if (t.isEmpty || RegExp(r'^promo [a-z]$', caseSensitive: false).hasMatch(t)) t = 'Promo';
  return hasta == null ? t : '$t · hasta $hasta';
}

String textoPromo(Promo p, int lista) {
  final leyenda = p.leyenda;
  if (leyenda != null && leyenda.isNotEmpty) return leyendaCorta(leyenda);
  final pct = p.descuentoPct(lista);
  return pct >= 1 ? '-${pct.round()} %' : 'Promo';
}

/// Selector de radio: 5, 10, 25, 50 y 100 km.
class SelectorRadio extends ConsumerWidget {
  const SelectorRadio({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final radio = ref.watch(ajustesProvider.select((a) => a.radioKm));
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          for (final r in radiosDisponibles)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text('$r km'),
                selected: r == radio,
                onSelected: (_) => ref.read(ajustesProvider.notifier).cambiarRadio(r),
              ),
            ),
        ],
      ),
    );
  }
}

/// Muestra dónde se está buscando y permite cambiarlo.
class BarraUbicacion extends ConsumerWidget {
  const BarraUbicacion({super.key, this.mostrarRadio = true});

  final bool mostrarRadio;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final u = ref.watch(ubicacionProvider);
    final radio = ref.watch(ajustesProvider.select((a) => a.radioKm));
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: cs.brightness == Brightness.dark
              ? Colors.white.withValues(alpha: 0.07)
              : Colors.black.withValues(alpha: 0.05),
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => mostrarSelectorUbicacion(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: cs.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(
                  u.disponible
                      ? (u.origen == OrigenUbicacion.gps ? Icons.my_location : Icons.location_city)
                      : Icons.location_off_outlined,
                  size: 17,
                  color: cs.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: u.cargando
                    ? const Text('Buscando tu ubicación…')
                    : Text(
                        u.disponible
                            ? (mostrarRadio ? '${u.descripcion} · $radio km' : u.descripcion)
                            : 'Elegí tu ubicación para ver precios cerca',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
              ),
              Text(
                'Cambiar',
                style: TextStyle(color: cs.primary, fontWeight: FontWeight.w700, fontSize: 13.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Aviso cuando la app no tiene datos todavía (primera carga pendiente).
class AvisoSinDatos extends StatelessWidget {
  const AvisoSinDatos({super.key});

  @override
  Widget build(BuildContext context) {
    return const EstadoVacio(
      icono: Icons.hourglass_top_rounded,
      titulo: 'Todavía no hay precios cargados',
      mensaje:
          'La base se completa con la descarga diaria de Precios Claros (SEPA). Apenas termine la primera carga vas a ver los precios acá.',
    );
  }
}
