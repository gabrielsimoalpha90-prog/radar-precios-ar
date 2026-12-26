import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/formato.dart';
import '../../core/theme.dart';
import '../../data/gangas.dart';
import '../../data/models.dart';
import '../../data/tiendas.dart';
import '../../state/providers.dart';
import '../../widgets/comunes.dart';
import '../../widgets/ios.dart';
import '../alertas/crear_alerta_sheet.dart';
import '../producto/producto_screen.dart';

/// Ícono de cada rubro (para fotos que faltan y filtros).
IconData iconoRubro(String? rubro) => switch (rubro) {
  'supermercado' => Icons.shopping_cart_outlined,
  'ropa' => Icons.checkroom_outlined,
  'cosmetica' => Icons.spa_outlined,
  'perfumes' => Icons.local_florist_outlined,
  'tecnologia' => Icons.devices_outlined,
  'hogar' => Icons.chair_outlined,
  _ => Icons.local_offer_outlined,
};

Color _colorRanking(int ranking, ColorScheme cs) => switch (ranking) {
  1 => RadarColors.oro,
  2 => RadarColors.plata,
  3 => RadarColors.bronce,
  _ => cs.onSurface,
};

/// Abre un link en el navegador del teléfono (o en la app de la tienda si está instalada).
Future<void> abrirEnlace(BuildContext context, Uri? uri) async {
  if (uri == null) return;
  final ok = await launchUrl(uri, mode: LaunchMode.externalApplication).catchError((_) => false);
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No se pudo abrir el link.')));
  }
}

ProductoResumen _resumen(Ganga g) => ProductoResumen(
  id: g.productoId!,
  nombre: g.nombre,
  ean: g.ean,
  marca: g.marca,
  presentacion: g.presentacion,
  imagenUrl: g.imagenUrl,
  precioMin: g.precioActual,
);

void _abrirGanga(BuildContext context, Ganga g) {
  if (g.productoId != null) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ProductoScreen(productoId: g.productoId!, inicial: _resumen(g)),
      ),
    );
  } else {
    abrirEnlace(context, g.enlace);
  }
}

/// Corazón para guardar la ganga (favorito de Precios Claros o de tienda online).
class BotonFavoritoGanga extends ConsumerWidget {
  const BotonFavoritoGanga({super.key, required this.ganga, this.tamano = 20});

  final Ganga ganga;
  final double tamano;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final g = ganga;
    final bool activo;
    if (g.productoId != null) {
      activo = ref.watch(favoritosProvider.select((f) => f.containsKey(g.productoId)));
    } else {
      final clave = g.claveOnline;
      activo = clave != null && ref.watch(favoritosOnlineProvider.select((f) => f.any((x) => x.clave == clave)));
    }
    return IconButton(
      visualDensity: VisualDensity.compact,
      tooltip: activo ? 'Quitar de favoritos' : 'Guardar en favoritos',
      icon: Icon(
        activo ? Icons.favorite : Icons.favorite_border,
        size: tamano,
        color: activo ? RadarColors.rojo : null,
      ),
      onPressed: () async {
        if (g.productoId != null) {
          await ref.read(favoritosProvider.notifier).alternar(_resumen(g));
        } else if (g.tiendaId != null && g.sku != null && g.url != null) {
          await ref
              .read(favoritosOnlineProvider.notifier)
              .alternar(
                FavoritoOnline(
                  tiendaId: g.tiendaId!,
                  tiendaNombre: g.tienda,
                  sku: g.sku!,
                  nombre: g.nombre,
                  url: g.url!,
                  precioGuardado: g.precioActual,
                  precioActual: g.precioActual,
                  imagenUrl: g.imagenUrl,
                  ean: g.ean,
                  actualizado: DateTime.now(),
                ),
              );
        }
        if (!activo && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('Guardado en favoritos. Te avisamos si baja de precio.'),
              action: g.productoId == null
                  ? null
                  : SnackBarAction(label: 'Fijar precio', onPressed: () => mostrarCrearAlerta(context, _resumen(g))),
            ),
          );
        }
      },
    );
  }
}

/// Tarjeta vertical para los carruseles de gangas.
class TarjetaGanga extends StatelessWidget {
  const TarjetaGanga({super.key, required this.ganga, this.ranking});

  final Ganga ganga;
  final int? ranking;

  @override
  Widget build(BuildContext context) {
    final g = ganga;
    final cs = Theme.of(context).colorScheme;
    final ahorro = g.precioAnterior - g.precioActual;
    return SizedBox(
      width: 182,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
        child: TarjetaSuave(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
          onTap: () => _abrirGanga(context, g),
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
                          url: g.imagenUrl,
                          ean: g.ean,
                          tamano: (c.maxWidth < c.maxHeight ? c.maxWidth : c.maxHeight).clamp(60.0, 170.0),
                          icono: iconoRubro(g.rubro),
                        ),
                      ),
                    ),
                  ),
                  Positioned(left: 0, top: 0, child: BadgeDescuento(g.porcentaje)),
                  if (ranking != null)
                    Positioned(
                      right: 0,
                      top: 0,
                      child: Container(
                        width: 24,
                        height: 24,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _colorRanking(ranking!, cs),
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 4, offset: const Offset(0, 1)),
                          ],
                        ),
                        child: Text(
                          '$ranking',
                          style: TextStyle(
                            color: ranking! <= 3 ? Colors.white : cs.surface,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              ),
              const SizedBox(height: 8),
              if (g.mejorDelRubro) ...[const BadgeMejorPrecio(chica: true), const SizedBox(height: 4)],
              Text(
                g.nombre,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, height: 1.2),
              ),
              const SizedBox(height: 2),
              Text(
                g.tienda,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, color: cs.onSurface.withValues(alpha: 0.56)),
              ),
              const SizedBox(height: 4),
              Text(
                Formato.pesos(g.precioAnterior),
                style: TextStyle(
                  fontSize: 11.5,
                  color: cs.onSurface.withValues(alpha: 0.45),
                  decoration: TextDecoration.lineThrough,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  Formato.pesos(g.precioActual),
                  style: const TextStyle(
                    fontSize: 18.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: g.conCuotasSinInteres
                        ? BadgeCuotas(g.cuotasSinInteres!, chica: true)
                        : g.conPromoBancaria
                        ? const Pildora(
                            texto: 'Promo bancaria',
                            color: RadarColors.advertencia,
                            relleno: false,
                            chica: true,
                          )
                        : ahorro >= 100
                        ? BadgeAhorro(ahorro, chica: true)
                        : Text(
                            g.textoBase,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 10.5, color: cs.onSurface.withValues(alpha: 0.5)),
                          ),
                  ),
                  SizedBox(width: 30, height: 30, child: BotonFavoritoGanga(ganga: g, tamano: 18)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Fila completa (pantalla de gangas): foto, badges, precios, ahorro en pesos, medios de pago y acciones.
class FilaGanga extends StatelessWidget {
  const FilaGanga({super.key, required this.ganga, this.ranking});

  final Ganga ganga;
  final int? ranking;

  @override
  Widget build(BuildContext context) {
    final g = ganga;
    final cs = Theme.of(context).colorScheme;
    final enlace = g.enlace;
    final ahorro = g.precioAnterior - g.precioActual;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      child: TarjetaSuave(
        onTap: () => _abrirGanga(context, g),
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                ImagenProducto(url: g.imagenUrl, ean: g.ean, tamano: 86, icono: iconoRubro(g.rubro)),
                if (ranking != null)
                  Positioned(
                    left: -6,
                    top: -6,
                    child: Container(
                      width: 24,
                      height: 24,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: _colorRanking(ranking!, cs), shape: BoxShape.circle),
                      child: Text(
                        '$ranking',
                        style: TextStyle(
                          color: ranking! <= 3 ? Colors.white : cs.surface,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      BadgeDescuento(g.porcentaje),
                      if (ahorro >= 100) BadgeAhorro(ahorro, chica: true),
                      if (g.mejorDelRubro) const BadgeMejorPrecio(chica: true),
                      if (g.conCuotasSinInteres) BadgeCuotas(g.cuotasSinInteres!, chica: true),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    g.nombre,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, height: 1.2),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [g.tienda, if (g.localidad != null) g.localidad!].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: cs.onSurface.withValues(alpha: 0.56)),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.end,
                    spacing: 8,
                    children: [
                      Text(
                        Formato.pesos(g.precioActual),
                        style: const TextStyle(
                          fontSize: 19.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Text(
                          Formato.pesos(g.precioAnterior),
                          style: TextStyle(
                            fontSize: 13,
                            color: cs.onSurface.withValues(alpha: 0.45),
                            decoration: TextDecoration.lineThrough,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ],
                  ),
                  Text(g.textoBase, style: TextStyle(fontSize: 11.5, color: cs.onSurface.withValues(alpha: 0.52))),
                  if (g.promoLeyenda != null || g.descuentos.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      g.descuentos.isNotEmpty ? g.descuentos.join(' · ') : leyendaCorta(g.promoLeyenda!),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: RadarColors.advertencia, fontWeight: FontWeight.w600),
                    ),
                  ],
                  if (g.medios.isNotEmpty) ...[const SizedBox(height: 6), ChipsMedios(g.medios)],
                  if (g.tarjetasCuotas.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        'Cuotas sin interés con ${g.tarjetasCuotas.take(3).join(', ')}',
                        style: TextStyle(fontSize: 11.5, color: cs.onSurface.withValues(alpha: 0.6)),
                      ),
                    ),
                  Row(
                    children: [
                      Expanded(
                        child: enlace == null
                            ? const SizedBox.shrink()
                            : Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton.icon(
                                  style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
                                  onPressed: () => abrirEnlace(context, enlace),
                                  icon: const Icon(Icons.open_in_new, size: 16),
                                  label: Text(
                                    g.online ? 'Ver en ${g.tienda}' : 'Ver en la web',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                      ),
                      BotonFavoritoGanga(ganga: g),
                    ],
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

/// Sección de gangas para el inicio: Top 10 y un selector por rubro.
class SeccionGangas extends ConsumerStatefulWidget {
  const SeccionGangas({super.key});

  @override
  ConsumerState<SeccionGangas> createState() => _SeccionGangasState();
}

class _SeccionGangasState extends ConsumerState<SeccionGangas> {
  String _vista = 'top';

  @override
  Widget build(BuildContext context) {
    final gangas = ref.watch(gangasProvider);
    return gangas.when(
      loading: () => const CargandoCarrusel(alto: 310),
      error: (_, _) => const SizedBox.shrink(),
      data: (d) {
        if (d.vacio) return const SizedBox.shrink();
        final rubros = d.rubrosConDatos;
        final items = _vista == 'top' ? d.top : d.deRubro(Rubro.desde(_vista) ?? Rubro.supermercado);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 8, 4),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Gangas del día',
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.5),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(
                      context,
                    ).push(MaterialPageRoute<void>(builder: (_) => GangasScreen(rubroInicial: _vista))),
                    child: const Text('Ver todas'),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  _chip('top', 'Top 10', Icons.local_fire_department_outlined),
                  for (final r in rubros) _chip(r.id, r.nombre, iconoRubro(r.id)),
                ],
              ),
            ),
            SizedBox(
              height: 342,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: ListView.builder(
                  key: ValueKey(_vista),
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  itemCount: items.length,
                  itemBuilder: (_, i) => Aparicion(
                    indice: i,
                    child: TarjetaGanga(ganga: items[i], ranking: _vista == 'top' ? i + 1 : null),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _chip(String id, String texto, IconData icono) {
    final sel = _vista == id;
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Presionable(
        onTap: () => setState(() => _vista = id),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: sel ? cs.primary : cs.surface,
            borderRadius: BorderRadius.circular(999),
            border: sel ? null : Border.all(color: cs.outlineVariant.withValues(alpha: 0.7)),
          ),
          child: Row(
            children: [
              Icon(icono, size: 16, color: sel ? Colors.white : cs.onSurface.withValues(alpha: 0.7)),
              const SizedBox(width: 5),
              Text(
                texto,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: sel ? Colors.white : cs.onSurface),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _OrdenGangas { descuento, ahorro, precio }

/// Pantalla completa: Top 10 del día y gangas por rubro, con ordenamiento y filtros rápidos.
class GangasScreen extends ConsumerStatefulWidget {
  const GangasScreen({super.key, this.rubroInicial = 'top'});

  final String rubroInicial;

  @override
  ConsumerState<GangasScreen> createState() => _GangasScreenState();
}

class _GangasScreenState extends ConsumerState<GangasScreen> {
  late String _vista = widget.rubroInicial;
  _OrdenGangas _orden = _OrdenGangas.descuento;
  bool _soloCuotas = false;
  bool _soloBancarias = false;

  @override
  Widget build(BuildContext context) {
    final gangas = ref.watch(gangasProvider);
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Gangas')),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.read(apiProvider).limpiarCache();
          ref.invalidate(gangasProvider);
          await ref.read(gangasProvider.future).catchError((_) => const GangasDelDia(items: []));
        },
        child: gangas.when(
          loading: () => const CargandoLista(filas: 5),
          error: (e, _) => ListView(
            children: [EstadoError(error: e, onReintentar: () => ref.invalidate(gangasProvider))],
          ),
          data: (d) {
            final rubros = d.rubrosConDatos;
            final base = _vista == 'top' ? d.top : d.deRubro(Rubro.desde(_vista) ?? Rubro.supermercado);
            final items = base.where((g) {
              if (_soloCuotas && !g.conCuotasSinInteres) return false;
              if (_soloBancarias && !g.conPromoBancaria) return false;
              return true;
            }).toList();
            switch (_orden) {
              case _OrdenGangas.descuento:
                items.sort((a, b) => b.descuentoReal.compareTo(a.descuentoReal));
              case _OrdenGangas.ahorro:
                items.sort((a, b) => (b.precioAnterior - b.precioActual).compareTo(a.precioAnterior - a.precioActual));
              case _OrdenGangas.precio:
                items.sort((a, b) => a.precioActual.compareTo(b.precioActual));
            }
            return ListView(
              padding: EdgeInsets.only(bottom: 24 + MediaQuery.paddingOf(context).bottom),
              children: [
                TituloGrande(
                  _vista == 'top' ? 'Top 10 del día' : (Rubro.desde(_vista)?.nombre ?? 'Gangas'),
                  subtitulo: d.fecha == null ? null : 'Actualizado el ${Formato.fecha(d.fecha)}',
                ),
                SizedBox(
                  height: 40,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [_chip('top', 'Top 10'), for (final r in rubros) _chip(r.id, r.nombre)],
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 40,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: const Text('Mayor %'),
                          selected: _orden == _OrdenGangas.descuento,
                          onSelected: (_) => setState(() => _orden = _OrdenGangas.descuento),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: const Text('Mayor ahorro \$'),
                          selected: _orden == _OrdenGangas.ahorro,
                          onSelected: (_) => setState(() => _orden = _OrdenGangas.ahorro),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: const Text('Menor precio'),
                          selected: _orden == _OrdenGangas.precio,
                          onSelected: (_) => setState(() => _orden = _OrdenGangas.precio),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: FilterChip(
                          label: const Text('Cuotas s/i'),
                          selected: _soloCuotas,
                          onSelected: (v) => setState(() => _soloCuotas = v),
                        ),
                      ),
                      FilterChip(
                        label: const Text('Promo bancaria'),
                        selected: _soloBancarias,
                        onSelected: (v) => setState(() => _soloBancarias = v),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                if (items.isEmpty)
                  EstadoVacio(
                    icono: Icons.hourglass_empty,
                    titulo: _soloCuotas || _soloBancarias
                        ? 'Sin gangas con esos filtros'
                        : 'Todavía no hay gangas en este rubro',
                    mensaje: _soloCuotas || _soloBancarias
                        ? 'Probá sacando los filtros de cuotas o promo bancaria.'
                        : 'Las gangas aparecen cuando el precio baja de verdad frente a otras tiendas o a su precio anterior.',
                    accion: _soloCuotas || _soloBancarias ? 'Limpiar filtros' : null,
                    onAccion: _soloCuotas || _soloBancarias
                        ? () => setState(() {
                            _soloCuotas = false;
                            _soloBancarias = false;
                          })
                        : null,
                  )
                else
                  for (var i = 0; i < items.length; i++)
                    Aparicion(
                      indice: i,
                      child: FilaGanga(
                        ganga: items[i],
                        ranking: _vista == 'top' && _orden == _OrdenGangas.descuento && !_soloCuotas && !_soloBancarias
                            ? i + 1
                            : null,
                      ),
                    ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                  child: Text(
                    'Cómo calculamos el descuento: comparamos el precio de hoy con lo que cuesta el mismo producto '
                    '(mismo código de barras) en otras tiendas, o con su precio anterior, y usamos la comparación '
                    'más baja. Por eso no mostramos el "antes" que anuncia cada tienda: así evitamos ofertas infladas.',
                    style: TextStyle(fontSize: 12, color: cs.onSurface.withValues(alpha: 0.55)),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _chip(String id, String texto) {
    final sel = _vista == id;
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Presionable(
        onTap: () => setState(() => _vista = id),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: sel ? cs.primary : cs.surface,
            borderRadius: BorderRadius.circular(999),
            border: sel ? null : Border.all(color: cs.outlineVariant.withValues(alpha: 0.7)),
          ),
          child: Text(
            texto,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: sel ? Colors.white : cs.onSurface),
          ),
        ),
      ),
    );
  }
}
