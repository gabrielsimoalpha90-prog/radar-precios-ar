import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formato.dart';
import '../../core/theme.dart';
import '../../data/api.dart';
import '../../data/gangas.dart';
import '../../data/models.dart';
import '../../state/providers.dart';
import '../../widgets/comunes.dart';
import '../../widgets/ios.dart';
import '../../widgets/tarjetas_oferta.dart';
import '../gangas/gangas_screen.dart';
import '../buscar/buscar_screen.dart';
import '../escaner/escaner_screen.dart';
import '../lista/lista_screen.dart';
import '../mapa/mapa_screen.dart';
import '../ofertas/ofertas_screen.dart';

class InicioScreen extends ConsumerWidget {
  const InicioScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final estado = ref.watch(estadoDatosProvider);
    final radar = ref.watch(radarProvider);
    final u = ref.watch(ubicacionProvider);
    final api = ref.watch(apiProvider);
    final t = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          edgeOffset: 120,
          onRefresh: () async {
            ref.invalidate(estadoDatosProvider);
            ref.invalidate(radarProvider);
            ref.invalidate(gangasProvider);
            ref.invalidate(promosDelDiaProvider);
            await ref.read(radarProvider.future).catchError((_) => const DatosRadar());
          },
          child: CustomScrollView(
            slivers: [
              const SliverToBoxAdapter(child: _Encabezado()),
              SliverPersistentHeader(pinned: true, delegate: _BuscadorFijo()),
              if (api.configurado) const SliverToBoxAdapter(child: SeccionGangas()),
              if (api.configurado) const SliverToBoxAdapter(child: _PromosDelDia()),
              const SliverToBoxAdapter(child: SizedBox(height: 14)),
              const SliverToBoxAdapter(child: _AccionesRapidas()),
              const SliverToBoxAdapter(
                child: Padding(padding: EdgeInsets.fromLTRB(16, 12, 16, 0), child: BarraUbicacion()),
              ),
              SliverToBoxAdapter(
                child: !api.configurado
                    ? const Padding(
                        padding: EdgeInsets.all(16),
                        child: EstadoError(error: BackendNoConfigurado()),
                      )
                    : estado.when(
                        loading: () => const CargandoLista(filas: 3),
                        error: (e, _) => EstadoError(error: e, onReintentar: () => ref.invalidate(estadoDatosProvider)),
                        data: (e) => !e.hayDatos
                            ? const Padding(padding: EdgeInsets.only(top: 24), child: AvisoSinDatos())
                            : radar.when(
                                loading: () => const CargandoLista(filas: 3),
                                error: (err, _) =>
                                    EstadoError(error: err, onReintentar: () => ref.invalidate(radarProvider)),
                                data: (r) => _Radar(radar: r, conUbicacion: u.disponible),
                              ),
                      ),
              ),
              SliverToBoxAdapter(
                child: estado.maybeWhen(
                  data: (e) => e.hayDatos
                      ? Padding(
                          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              FuenteFecha(fecha: e.fechaDatos),
                              const SizedBox(height: 2),
                              Text(
                                '${Formato.numero(e.productos)} productos · ${Formato.numero(e.sucursales)} sucursales de '
                                '${Formato.numero(e.comercios)} cadenas',
                                style: t.bodySmall,
                              ),
                            ],
                          ),
                        )
                      : const SizedBox.shrink(),
                  orElse: () => const SizedBox.shrink(),
                ),
              ),
              SliverToBoxAdapter(child: SizedBox(height: 32 + MediaQuery.paddingOf(context).bottom)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Marca y accesos rápidos de la parte de arriba (título grande al estilo iOS).
class _Encabezado extends StatelessWidget {
  const _Encabezado();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 8, 4),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: RadarColors.navy, borderRadius: BorderRadius.circular(10)),
            child: const Icon(Icons.radar, color: RadarColors.lime, size: 22),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                'Radar de Precios',
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.8, color: cs.onSurface),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Escanear código de barras',
            icon: Icon(Icons.qr_code_scanner, color: cs.primary),
            onPressed: () => abrirEscaner(context),
          ),
          const BotonMiLista(),
        ],
      ),
    );
  }
}

/// Buscador fijo con fondo de vidrio esmerilado.
class _BuscadorFijo extends SliverPersistentHeaderDelegate {
  @override
  double get minExtent => 62;
  @override
  double get maxExtent => 62;

  @override
  bool shouldRebuild(covariant SliverPersistentHeaderDelegate oldDelegate) => false;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Consumer(
      builder: (context, ref, _) {
        final cs = Theme.of(context).colorScheme;
        final campo = Padding(
          padding: const EdgeInsets.fromLTRB(16, 9, 16, 9),
          child: Presionable(
            escala: 0.98,
            onTap: () => irABuscar(ref),
            child: Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: cs.brightness == Brightness.dark ? const Color(0xFF1C1C1E) : const Color(0xFFE6E6EB),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(Icons.search, color: cs.onSurface.withValues(alpha: 0.5), size: 21),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Buscar productos, marcas o tiendas',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: cs.onSurface.withValues(alpha: 0.5), fontSize: 15.5),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        return SizedBox.expand(child: shrinkOffset > 0 || overlapsContent ? Vidrio(arriba: true, child: campo) : campo);
      },
    );
  }
}

/// Promociones bancarias y de billeteras vigentes hoy.
class _PromosDelDia extends ConsumerWidget {
  const _PromosDelDia();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final promos = ref.watch(promosDelDiaProvider).maybeWhen(data: (p) => p, orElse: () => const <PromoDelDia>[]);
    if (promos.isEmpty) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 14, 20, 6),
          child: Text(
            'Promos bancarias de hoy',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, letterSpacing: -0.3),
          ),
        ),
        SizedBox(
          height: 66,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            itemCount: promos.length,
            itemBuilder: (_, i) {
              final p = promos[i];
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: SizedBox(
                  width: 230,
                  child: TarjetaSuave(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    radio: 14,
                    child: Row(
                      children: [
                        const Icon(Icons.account_balance_outlined, size: 20, color: RadarColors.advertencia),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                p.tienda,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 11.5, color: cs.onSurface.withValues(alpha: 0.55)),
                              ),
                              Text(
                                leyendaCorta(p.texto),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, height: 1.15),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _AccionesRapidas extends StatelessWidget {
  const _AccionesRapidas();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget boton(IconData icono, String texto, Color color, VoidCallback onTap) => Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: TarjetaSuave(
          onTap: onTap,
          radio: 16,
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icono, color: color, size: 21),
              ),
              const SizedBox(height: 6),
              Text(
                texto,
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: cs.onSurface),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          boton(
            Icons.local_offer_outlined,
            'Ofertas',
            RadarColors.rojo,
            () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const OfertasScreen())),
          ),
          boton(
            Icons.map_outlined,
            'Mapa',
            RadarColors.verde,
            () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MapaScreen())),
          ),
          boton(Icons.qr_code_scanner, 'Escanear', cs.primary, () => abrirEscaner(context)),
          boton(Icons.shopping_basket_outlined, 'Mi lista', RadarColors.advertencia, () => abrirLista(context)),
        ],
      ),
    );
  }
}

class _Radar extends StatelessWidget {
  const _Radar({required this.radar, required this.conUbicacion});

  final DatosRadar radar;
  final bool conUbicacion;

  @override
  Widget build(BuildContext context) {
    final secciones = <(String, String, String)>[
      ('bajas', 'Bajaron de precio', 'Mínimo del país frente al día anterior'),
      ('minimos', 'En su mínimo de 90 días', 'El precio más bajo de los últimos 3 meses'),
      ('promos', 'Promos destacadas', 'Por debajo del precio típico del mercado'),
      ('diferencias', 'Mirá dónde comprás', 'Mucha diferencia de precio entre comercios'),
    ];
    final hayAlgo = radar.cerca.isNotEmpty || secciones.any((s) => radar.seccion(s.$1).isNotEmpty);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (conUbicacion)
          Carrusel(
            titulo: 'Ofertas cerca tuyo',
            subtitulo: 'Solo descuentos reales, sin requisitos de pago',
            alto: 260,
            accion: 'Ver todas',
            onAccion: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const OfertasScreen())),
            hijos: [for (final o in radar.cerca) TarjetaOferta(oferta: o, compacta: true)],
          )
        else
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Text('Elegí tu ubicación para ver las ofertas de los comercios cercanos.'),
          ),
        for (final s in secciones)
          Carrusel(
            titulo: s.$2,
            subtitulo: s.$3,
            alto: 236,
            hijos: [for (final d in radar.seccion(s.$1)) TarjetaDestacado(destacado: d, seccion: s.$1)],
          ),
        if (!hayAlgo)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'El radar compara cada día con el anterior: las bajas y los mínimos aparecen a partir de la segunda actualización.',
            ),
          ),
      ],
    );
  }
}
