import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/formato.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/tiendas.dart';
import '../../services/monetizacion.dart';
import '../../state/providers.dart';
import '../../widgets/comunes.dart';
import '../alertas/crear_alerta_sheet.dart';
import 'historial_chart.dart';

final fichaProvider = FutureProvider.autoDispose.family<ProductoFicha?, int>(
  (ref, id) => ref.watch(apiProvider).productoFicha(id),
);

final cercanosProvider = FutureProvider.autoDispose.family<List<PrecioSucursal>, (int, double, double, int)>(
  (ref, k) => ref.watch(apiProvider).preciosCercanos(productoId: k.$1, lat: k.$2, lng: k.$3, radioKm: k.$4),
);

final cadenasProvider = FutureProvider.autoDispose.family<List<PrecioCadena>, int>(
  (ref, id) => ref.watch(apiProvider).preciosPorCadena(id),
);

/// Precios de las tiendas online de la ficha, vueltos a leer de la página de cada tienda al abrirla.
/// Mientras tanto (o si una tienda no responde) se muestra el precio guardado en el servidor.
final onlineEnVivoProvider = FutureProvider.autoDispose.family<List<PrecioOnline>, int>((ref, id) async {
  final ficha = await ref.watch(fichaProvider(id).future);
  final guardados = ficha?.online ?? const <PrecioOnline>[];
  if (!guardados.any((o) => o.releible)) return guardados;
  final tiendas = await ref.watch(tiendasProvider.future);
  return actualizarPreciosOnline(guardados, tiendas, ref.read(conectorTiendasProvider));
});

/// Relee en paralelo cada precio online de una tienda conectada. Si la tienda ya no tiene el
/// producto o no responde a tiempo, queda el precio guardado (con su fecha).
Future<List<PrecioOnline>> actualizarPreciosOnline(
  List<PrecioOnline> guardados,
  List<Tienda> tiendas,
  ConectorTiendas conector, {
  Duration limite = const Duration(seconds: 7),
}) async {
  final porId = {for (final t in tiendas) t.id: t};
  final nuevos = await Future.wait(
    guardados.map((o) async {
      final t = porId[o.tiendaId];
      if (!o.releible || t == null || !t.consultable) return o;
      try {
        final v = await conector
            .consultarProducto(t, sku: o.sku!, ean: o.ean, nombre: o.titulo, url: o.url)
            .timeout(limite);
        if (v == null) return o;
        return o.conPrecioDeLaPagina(
          precio: v.precio,
          precioOriginal: v.precioLista,
          cuotas: v.conCuotasSinInteres ? '${v.cuotasSinInteres} cuotas sin interés' : null,
          url: v.url,
        );
      } catch (_) {
        return o;
      }
    }),
  );
  return nuevos..sort((a, b) => a.precio.compareTo(b.precio));
}

final imagenOffProvider = FutureProvider.autoDispose.family<String?, String>(
  (ref, ean) => ref.watch(externosProvider).imagenOpenFoodFacts(ean),
);

class ProductoScreen extends ConsumerStatefulWidget {
  const ProductoScreen({super.key, required this.productoId, this.inicial});

  final int productoId;
  final ProductoResumen? inicial;

  @override
  ConsumerState<ProductoScreen> createState() => _ProductoScreenState();
}

class _ProductoScreenState extends ConsumerState<ProductoScreen> {
  int _cantidad = 1;

  @override
  Widget build(BuildContext context) {
    final ficha = ref.watch(fichaProvider(widget.productoId));
    final u = ref.watch(ubicacionProvider);
    final ajustes = ref.watch(ajustesProvider);
    final esFav = ref.watch(favoritosProvider.select((f) => f.containsKey(widget.productoId)));
    final producto = ficha.valueOrNull?.producto ?? widget.inicial;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Producto'),
        actions: [
          if (producto != null)
            IconButton(
              tooltip: esFav ? 'Quitar de favoritos' : 'Agregar a favoritos',
              icon: Icon(esFav ? Icons.favorite : Icons.favorite_border, color: esFav ? RadarColors.alerta : null),
              onPressed: () => ref.read(favoritosProvider.notifier).alternar(producto),
            ),
          if (producto != null)
            IconButton(
              tooltip: 'Crear alerta de precio',
              icon: const Icon(Icons.notifications_active_outlined),
              onPressed: () => mostrarCrearAlerta(context, producto, precioActual: ficha.valueOrNull?.precioMin),
            ),
        ],
      ),
      bottomNavigationBar: producto == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton.icon(
                  icon: const Icon(Icons.add_shopping_cart),
                  label: Text(_cantidad == 1 ? 'Agregar a mi lista' : 'Agregar $_cantidad a mi lista'),
                  onPressed: () async {
                    await ref.read(listasProvider.notifier).agregar(producto, cantidad: _cantidad);
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(SnackBar(content: Text('Agregado a "${ref.read(listasProvider).activa.nombre}"')));
                  },
                ),
              ),
            ),
      body: ficha.when(
        loading: () => producto == null
            ? const Center(child: CircularProgressIndicator())
            : _cuerpo(null, producto, u, ajustes, cargando: true),
        error: (e, _) => EstadoError(error: e, onReintentar: () => ref.invalidate(fichaProvider(widget.productoId))),
        data: (f) => f == null
            ? const EstadoVacio(icono: Icons.search_off, titulo: 'Producto no encontrado')
            : _cuerpo(f, f.producto, u, ajustes),
      ),
    );
  }

  Widget _cuerpo(ProductoFicha? f, ProductoResumen p, EstadoUbicacion u, Ajustes ajustes, {bool cargando = false}) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    String? imagen = p.imagenUrl;
    if ((imagen == null || imagen.isEmpty) && p.ean != null) {
      imagen = ref.watch(imagenOffProvider(p.ean!)).valueOrNull;
    }
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(fichaProvider(widget.productoId));
        ref.invalidate(cadenasProvider(widget.productoId));
        if (u.disponible) {
          ref.invalidate(cercanosProvider((widget.productoId, u.lat!, u.lng!, ajustes.radioKm)));
        }
      },
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          _FotoGrande(
            url: imagen,
            ean: p.ean,
            respaldos: [for (final o in f?.online ?? const <PrecioOnline>[]) if (o.imagenUrl != null) o.imagenUrl!],
            icono: iconoCategoria(f?.categoria?.icono),
            titulo: p.nombre,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p.nombre, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800, height: 1.15)),
                const SizedBox(height: 4),
                if (p.subtitulo.isNotEmpty) Text(p.subtitulo, style: t.bodyMedium),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    if (p.ean != null) ChipInfo(texto: 'EAN ${p.ean}', icono: Icons.qr_code_2),
                    if (f?.categoria != null)
                      ChipInfo(texto: f!.categoria!.nombre, icono: iconoCategoria(f.categoria!.icono)),
                  ],
                ),
                if (imagen != null && (p.imagenUrl == null || p.imagenUrl!.isEmpty))
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('Foto: Open Food Facts (CC BY-SA)', style: t.labelSmall),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (f != null) _ResumenPrecio(ficha: f),
          if (cargando) const LinearProgressIndicator(minHeight: 2),
          _Calculadora(cantidad: _cantidad, onCambio: (c) => setState(() => _cantidad = c)),
          TituloSeccion('Cerca tuyo', subtitulo: u.disponible ? 'Ordenado por total a pagar y distancia' : null),
          if (!u.disponible)
            const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: BarraUbicacion())
          else ...[
            const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: BarraUbicacion()),
            const SizedBox(height: 8),
            const SelectorRadio(),
            const SizedBox(height: 8),
            _ListaCercanos(
              productoId: widget.productoId,
              lat: u.lat!,
              lng: u.lng!,
              radioKm: ajustes.radioKm,
              cantidad: _cantidad,
              condicionales: ajustes.incluirCondicionales,
            ),
          ],
          TituloSeccion(
            'Precios por cadena',
            subtitulo: 'Todo el país · total para $_cantidad ${_cantidad == 1 ? 'unidad' : 'unidades'}',
          ),
          _ListaCadenas(
            productoId: widget.productoId,
            cantidad: _cantidad,
            condicionales: ajustes.incluirCondicionales,
          ),
          if (f != null && f.online.isNotEmpty) ...[
            const TituloSeccion('Tiendas online', subtitulo: 'Precio publicado hoy en la página de cada tienda'),
            for (final o in ref.watch(onlineEnVivoProvider(widget.productoId)).valueOrNull ?? f.online)
              _FilaOnline(o: o),
          ],
          const TituloSeccion('Historial de precios', subtitulo: 'Mínimo y mediana a nivel nacional'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: HistorialChart(productoId: widget.productoId),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'Los precios los informa cada comercio al sistema oficial Precios Claros. Pueden variar en la góndola; '
              'verificá el precio antes de pagar.',
              style: t.bodySmall?.copyWith(color: cs.onSurface.withValues(alpha: 0.6)),
            ),
          ),
        ],
      ),
    );
  }
}

class _ResumenPrecio extends StatelessWidget {
  const _ResumenPrecio({required this.ficha});

  final ProductoFicha ficha;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    if (!ficha.tienePrecios) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: 16),
        child: Card(
          child: Padding(padding: EdgeInsets.all(16), child: Text('Este producto no tiene precios informados hoy.')),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [RadarColors.navy, RadarColors.navySoft],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(20),
        ),
        child: DefaultTextStyle(
          style: const TextStyle(color: Colors.white),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Mejor precio del país',
                style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    Formato.pesos(ficha.precioMin),
                    style: t.headlineMedium?.copyWith(color: RadarColors.lime, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(width: 8),
                  if (ficha.comercioMin != null)
                    Flexible(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text('en ${ficha.comercioMin}', overflow: TextOverflow.ellipsis),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Rango: ${Formato.pesos(ficha.precioMin)} – ${Formato.pesos(ficha.precioMax)} · '
                'Mediana ${Formato.pesos(ficha.precioMediana)}',
                style: const TextStyle(color: Colors.white70),
              ),
              Text(
                '${ficha.nComercios ?? 0} cadenas · ${ficha.nSucursales ?? 0} sucursales',
                style: const TextStyle(color: Colors.white70),
              ),
              const SizedBox(height: 8),
              Text(
                'Fuente: Precios Claros (SEPA) · Actualizado: ${Formato.fecha(ficha.fecha)}',
                style: const TextStyle(color: Colors.white60, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Calculadora extends ConsumerWidget {
  const _Calculadora({required this.cantidad, required this.onCambio});

  final int cantidad;
  final ValueChanged<int> onCambio;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final condicionales = ref.watch(ajustesProvider.select((a) => a.incluirCondicionales));
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.calculate_outlined, color: cs.primary),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text('¿Cuántas unidades llevás?', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                  IconButton.filledTonal(
                    tooltip: 'Menos',
                    onPressed: cantidad > 1 ? () => onCambio(cantidad - 1) : null,
                    icon: const Icon(Icons.remove),
                  ),
                  SizedBox(
                    width: 40,
                    child: Text(
                      '$cantidad',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: 'Más',
                    onPressed: cantidad < 99 ? () => onCambio(cantidad + 1) : null,
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
              const Text(
                'Los totales aplican las promos por cantidad (2x1, 3x2, 2da al 70 %, llevando N…).',
                style: TextStyle(fontSize: 12),
              ),
              SwitchListTile(
                contentPadding: const EdgeInsets.only(right: 8),
                dense: true,
                title: const Text('Incluir promos con tarjeta, banco o programa'),
                value: condicionales,
                onChanged: (v) => ref.read(ajustesProvider.notifier).cambiarCondicionales(v),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ListaCercanos extends ConsumerWidget {
  const _ListaCercanos({
    required this.productoId,
    required this.lat,
    required this.lng,
    required this.radioKm,
    required this.cantidad,
    required this.condicionales,
  });

  final int productoId;
  final double lat;
  final double lng;
  final int radioKm;
  final int cantidad;
  final bool condicionales;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final datos = ref.watch(cercanosProvider((productoId, lat, lng, radioKm)));
    return datos.when(
      loading: () => const CargandoLista(filas: 3),
      error: (e, _) =>
          EstadoError(error: e, onReintentar: () => ref.invalidate(cercanosProvider((productoId, lat, lng, radioKm)))),
      data: (lista) {
        if (lista.isEmpty) {
          return EstadoVacio(
            icono: Icons.store_mall_directory_outlined,
            titulo: 'Sin comercios con este producto a $radioKm km',
            mensaje: 'Probá ampliar el radio o mirá los precios por cadena.',
          );
        }
        final ordenados = [...lista]
          ..sort((a, b) {
            final c = a
                .totalPara(cantidad, condicionales: condicionales)
                .compareTo(b.totalPara(cantidad, condicionales: condicionales));
            return c != 0 ? c : (a.distanciaKm ?? 0).compareTo(b.distanciaKm ?? 0);
          });
        final mejor = ordenados.first.totalPara(cantidad, condicionales: condicionales);
        final peor = ordenados.last.totalPara(cantidad, condicionales: condicionales);
        return Column(
          children: [
            if (ordenados.length > 1 && peor > mejor)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: RadarColors.ahorro.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    'Comprando en el más barato ahorrás hasta ${Formato.pesos(peor - mejor)} '
                    'frente al más caro de la zona.',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            for (var i = 0; i < ordenados.length && i < 40; i++)
              _FilaSucursal(p: ordenados[i], cantidad: cantidad, condicionales: condicionales, mejor: i == 0),
          ],
        );
      },
    );
  }
}

class _FilaSucursal extends StatelessWidget {
  const _FilaSucursal({required this.p, required this.cantidad, required this.condicionales, required this.mejor});

  final PrecioSucursal p;
  final int cantidad;
  final bool condicionales;
  final bool mejor;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final total = p.totalPara(cantidad, condicionales: condicionales);
    final sinPromo = p.precioLista * cantidad;
    final promo = p.mejorPromo;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Card(
        shape: mejor
            ? RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: const BorderSide(color: RadarColors.limeDark, width: 2),
              )
            : null,
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: const EdgeInsets.fromLTRB(14, 6, 10, 6),
            childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
            title: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (mejor)
                            Flexible(
                              child: Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: ChipInfo(
                                  texto: 'Más barato',
                                  icono: Icons.emoji_events_outlined,
                                  color: RadarColors.ahorro,
                                ),
                              ),
                            ),
                          Flexible(
                            child: Text(
                              p.comercio,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                            ),
                          ),
                        ],
                      ),
                      Text(
                        [p.direccion, p.localidad].whereType<String>().join(', '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.bodySmall,
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          if (p.distanciaKm != null)
                            ChipInfo(texto: Formato.distancia(p.distanciaKm), icono: Icons.place_outlined),
                          if (promo != null)
                            ChipPromo(
                              texto: textoPromo(promo, p.precioLista),
                              condicional: promo.esCondicional,
                              denso: true,
                            ),
                          if (p.estimado) const ChipInfo(texto: 'Ref. de la cadena', icono: Icons.info_outline),
                        ],
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      Formato.pesos(total),
                      style: t.titleMedium?.copyWith(fontWeight: FontWeight.w900, color: cs.primary),
                    ),
                    if (cantidad > 1) Text('$cantidad u.', style: t.labelSmall),
                    if (total < sinPromo)
                      Text(
                        Formato.pesos(sinPromo),
                        style: t.labelSmall?.copyWith(decoration: TextDecoration.lineThrough),
                      ),
                  ],
                ),
              ],
            ),
            children: [_detalle(context, promo)],
          ),
        ),
      ),
    );
  }

  Widget _detalle(BuildContext context, dynamic promo) {
    final t = Theme.of(context).textTheme;
    final dias = ['lunes', 'martes', 'miercoles', 'jueves', 'viernes', 'sabado', 'domingo'];
    final nombres = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Precio de lista: ${Formato.pesos(p.precioLista)} por unidad', style: t.bodyMedium),
        if (p.promo1 != null)
          Text(
            'Promo: ${textoPromo(p.promo1!, p.precioLista)} → ${Formato.pesos(p.promo1!.precio)} c/u. ${p.promo1!.comoAplica}.',
            style: t.bodySmall,
          ),
        if (p.promo2 != null)
          Text(
            'Otra promo: ${textoPromo(p.promo2!, p.precioLista)} → ${Formato.pesos(p.promo2!.precio)} c/u. ${p.promo2!.comoAplica}.',
            style: t.bodySmall,
          ),
        if (p.estimado && p.precioMinCadena != null)
          Text(
            'Sin precio propio de esta sucursal: es la referencia de ${p.comercio} '
            '(${Formato.pesos(p.precioMinCadena)} – ${Formato.pesos(p.precioMaxCadena)} en ${p.nSucursalesCadena ?? 0} sucursales).',
            style: t.bodySmall,
          ),
        if (p.horarios.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('Horarios informados', style: t.labelLarge),
          for (var i = 0; i < dias.length; i++)
            if (p.horarios[dias[i]] != null) Text('${nombres[i]}: ${p.horarios[dias[i]]}', style: t.bodySmall),
        ],
        const SizedBox(height: 4),
        FuenteFecha(fecha: p.fecha, estimado: p.estimado),
        const SizedBox(height: 8),
        if (p.lat != null && p.lng != null)
          OutlinedButton.icon(
            icon: const Icon(Icons.directions),
            label: const Text('Cómo llegar'),
            onPressed: () => launchUrl(EnlacesCompra.comoLlegar(p.lat!, p.lng!), mode: LaunchMode.externalApplication),
          ),
      ],
    );
  }
}

class _ListaCadenas extends ConsumerWidget {
  const _ListaCadenas({required this.productoId, required this.cantidad, required this.condicionales});

  final int productoId;
  final int cantidad;
  final bool condicionales;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final datos = ref.watch(cadenasProvider(productoId));
    final t = Theme.of(context).textTheme;
    return datos.when(
      loading: () => const CargandoLista(filas: 3),
      error: (e, _) => EstadoError(error: e, onReintentar: () => ref.invalidate(cadenasProvider(productoId))),
      data: (lista) {
        if (lista.isEmpty) {
          return const Padding(padding: EdgeInsets.all(16), child: Text('Sin precios por cadena para este producto.'));
        }
        final ordenadas = [...lista]
          ..sort(
            (a, b) => a
                .totalPara(cantidad, condicionales: condicionales)
                .compareTo(b.totalPara(cantidad, condicionales: condicionales)),
          );
        return Column(
          children: [
            for (final c in ordenadas)
              ListTile(
                title: Text(c.comercio, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${Formato.pesos(c.precioMin)} – ${Formato.pesos(c.precioMax)} · ${c.nSucursales} sucursales',
                      style: t.bodySmall,
                    ),
                    if (c.promo != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: ChipPromo(
                          texto: textoPromo(c.promo!, c.precioMediana),
                          condicional: c.promo!.esCondicional,
                          denso: true,
                        ),
                      ),
                  ],
                ),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      Formato.pesos(c.totalPara(cantidad, condicionales: condicionales)),
                      style: const TextStyle(fontWeight: FontWeight.w900),
                    ),
                    Text(cantidad > 1 ? 'total $cantidad u.' : 'precio típico', style: t.labelSmall),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: FuenteFecha(fecha: ordenadas.first.fecha),
            ),
          ],
        );
      },
    );
  }
}

class _FilaOnline extends StatelessWidget {
  const _FilaOnline({required this.o});

  final PrecioOnline o;

  @override
  Widget build(BuildContext context) {
    final url = EnlacesCompra.deUrl(o.url);
    return ListTile(
      leading: ImagenProducto(url: o.imagenUrl, tamano: 56),
      title: Text(o.titulo, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [
          o.fuente,
          o.cuotas,
          o.envio,
          if (o.enVivo)
            'recién leído de la página'
          else if (o.actualizado != null && o.releible)
            'leído ${Formato.relativa(o.actualizado!.toLocal())} ${Formato.fechaHora(o.actualizado).split(' ').last}',
        ].whereType<String>().join(' · '),
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(Formato.pesos(o.precio), style: const TextStyle(fontWeight: FontWeight.w900)),
          if (o.precioOriginal != null && o.precioOriginal! > o.precio)
            Text(
              Formato.pesos(o.precioOriginal),
              style: const TextStyle(decoration: TextDecoration.lineThrough, fontSize: 11),
            ),
        ],
      ),
      onTap: url == null ? null : () => launchUrl(url, mode: LaunchMode.externalApplication),
    );
  }
}

/// Foto del producto a todo el ancho. Al tocarla se abre en pantalla completa con zoom.
class _FotoGrande extends StatelessWidget {
  const _FotoGrande({required this.url, required this.ean, required this.respaldos, required this.icono, required this.titulo});

  final String? url;
  final String? ean;
  final List<String> respaldos;
  final IconData icono;
  final String titulo;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ampliable = [url, ...respaldos].whereType<String>().where((u) => u.startsWith('https://')).firstOrNull;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: LayoutBuilder(
        builder: (context, c) {
          final lado = (c.maxWidth - 24).clamp(120.0, 300.0);
          return Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: ampliable == null ? null : () => _abrirVisor(context, ampliable),
              child: Stack(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Center(
                      child: ImagenProducto(url: url, respaldos: respaldos, ean: ean, tamano: lado, icono: icono),
                    ),
                  ),
                  if (ampliable != null)
                    Positioned(
                      right: 10,
                      bottom: 10,
                      child: DecoratedBox(
                        decoration: BoxDecoration(color: cs.surface.withValues(alpha: 0.85), shape: BoxShape.circle),
                        child: const Padding(padding: EdgeInsets.all(6), child: Icon(Icons.zoom_in, size: 20)),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _abrirVisor(BuildContext context, String foto) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => Scaffold(
          backgroundColor: Colors.white,
          appBar: AppBar(title: Text(titulo, maxLines: 1, overflow: TextOverflow.ellipsis)),
          body: InteractiveViewer(
            maxScale: 5,
            child: Center(
              child: Image.network(
                foto,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => Icon(icono, size: 96),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
