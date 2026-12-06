import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/formato.dart';
import '../core/promo_calc.dart';
import '../core/theme.dart';
import '../data/api.dart';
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
};

IconData iconoCategoria(String? nombre) => iconosCategoria[nombre] ?? Icons.shopping_bag_outlined;

/// Foto del producto con carga diferida y fundido. Si la foto falla, prueba las de respaldo
/// (la misma foto en otra tienda) y después Open Food Facts por código de barras; si no hay
/// ninguna, muestra un ícono prolijo.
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

  List<String> get _urls => {
    if (widget.url != null && widget.url!.startsWith('http')) widget.url!,
    ...widget.respaldos.where((u) => u.startsWith('http')),
  }.toList();

  @override
  void didUpdateWidget(covariant ImagenProducto old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url) _indice = 0;
  }

  void _siguiente() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _indice++);
    });
  }

  Widget _foto(String url, Widget placeholder) {
    final t = widget.tamano;
    return Stack(
      fit: StackFit.expand,
      children: [
        placeholder,
        Image.network(
          url,
          width: t,
          height: t,
          fit: BoxFit.contain,
          cacheWidth: (t * 3).round(),
          gaplessPlayback: true,
          frameBuilder: (context, child, frame, sincronica) => sincronica
              ? child
              : AnimatedOpacity(
                  opacity: frame == null ? 0 : 1,
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeOut,
                  child: ColoredBox(color: frame == null ? Colors.transparent : Colors.white, child: child),
                ),
          errorBuilder: (_, _, _) {
            _siguiente();
            return const SizedBox.shrink();
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = widget.tamano;
    final radio = BorderRadius.circular(t * 0.22);
    final placeholder = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [cs.surfaceContainerHigh, cs.surfaceContainer],
        ),
      ),
      child: Center(
        child: Icon(widget.icono, color: cs.onSurface.withValues(alpha: 0.35), size: t * 0.46),
      ),
    );
    final urls = _urls;
    Widget contenido;
    if (_indice < urls.length) {
      contenido = _foto(urls[_indice], placeholder);
    } else if (widget.ean != null && widget.ean!.length >= 8) {
      contenido = ref
          .watch(fotoPorEanProvider(widget.ean!))
          .maybeWhen(
            data: (u) => u == null || urls.contains(u) ? placeholder : _foto(u, placeholder),
            orElse: () => placeholder,
          );
    } else {
      contenido = placeholder;
    }
    return ClipRRect(
      borderRadius: radio,
      child: SizedBox(width: t, height: t, child: contenido),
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

/// Esqueleto mientras carga una lista.
class CargandoLista extends StatelessWidget {
  const CargandoLista({super.key, this.filas = 6});

  final int filas;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme.surfaceContainerHigh;
    return Column(
      children: List.generate(
        filas,
        (i) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(12)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(height: 14, width: double.infinity, color: c),
                    const SizedBox(height: 8),
                    Container(height: 12, width: 140, color: c),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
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
        color: (color ?? cs.onSurface).withValues(alpha: 0.08),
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
      color: cs.surfaceContainer,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => mostrarSelectorUbicacion(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Icon(
                u.disponible
                    ? (u.origen == OrigenUbicacion.gps ? Icons.my_location : Icons.location_city)
                    : Icons.location_off_outlined,
                size: 20,
                color: cs.primary,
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
                style: TextStyle(color: cs.primary, fontWeight: FontWeight.w700),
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
