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
import '../buscar/buscar_screen.dart';
import '../escaner/escaner_screen.dart';
import '../gangas/gangas_screen.dart';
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
          edgeOffset: 150,
          onRefresh: () async {
            ref.read(apiProvider).limpiarCache();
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
                        loading: () => const CargandoCarrusel(alto: 256),
                        error: (e, _) => EstadoError(error: e, onReintentar: () => ref.invalidate(estadoDatosProvider)),
                        data: (e) => !e.hayDatos
                            ? const Padding(padding: EdgeInsets.only(top: 24), child: AvisoSinDatos())
                            : radar.when(
                                loading: () => const CargandoCarrusel(alto: 256),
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

/// Marca en una franja azul con el lema y accesos rápidos (escáner y lista).
class _Encabezado extends StatelessWidget {
  const _Encabezado();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 6, 14),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [RadarColors.navySoft, RadarColors.navyDeep],
          ),
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(color: RadarColors.navy.withValues(alpha: 0.16), blurRadius: 14, offset: const Offset(0, 6)),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: RadarColors.lime.withValues(alpha: 0.35)),
              ),
              child: const Icon(Icons.radar, color: RadarColors.lime, size: 26),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Radar de Precios',
                      style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.7, color: Colors.white),
                    ),
                  ),
                  SizedBox(height: 1),
                  Text(
                    'Encontrá. Compará. Ahorrá.',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: RadarColors.lime),
                  ),
                ],
              ),
            ),
            IconTheme(
              data: const IconThemeData(color: Colors.white),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Escanear código de barras',
                    icon: const Icon(Icons.qr_code_scanner, color: Colors.white),
                    onPressed: () => abrirEscaner(context),
                  ),
                  Theme(
                    data: Theme.of(context).copyWith(
                      iconTheme: const IconThemeData(color: Colors.white),
                      iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(foregroundColor: Colors.white)),
                      colorScheme: Theme.of(context).colorScheme.copyWith(primary: Colors.white),
                    ),
                    child: const BotonMiLista(),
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

/// Buscador fijo con fondo de vidrio esmerilado y acceso rápido al escáner.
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
        final oscuro = cs.brightness == Brightness.dark;
        final campo = Padding(
          padding: const EdgeInsets.fromLTRB(16, 9, 16, 9),
          child: Presionable(
            escala: 0.985,
            onTap: () => irABuscar(ref),
            child: Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 13),
              decoration: BoxDecoration(
                color: oscuro ? const Color(0xFF1C1C20) : Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: oscuro ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.07),
                ),
                boxShadow: oscuro
                    ? null
                    : [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 8, offset: const Offset(0, 2))],
              ),
              child: Row(
                children: [
                  Icon(Icons.search_rounded, color: cs.primary, size: 21),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      'Buscar productos, marcas o tiendas',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: cs.onSurface.withValues(alpha: 0.52), fontSize: 15),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => abrirEscaner(context),
                    child: Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: cs.primary.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(Icons.qr_code_scanner, size: 17, color: cs.primary),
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
          padding: EdgeInsets.fromLTRB(20, 14, 20, 8),
          child: Text(
            'Promos bancarias de hoy',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: -0.3),
          ),
        ),
        SizedBox(
          height: 76,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            itemCount: promos.length,
            itemBuilder: (_, i) {
              final p = promos[i];
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: SizedBox(
                  width: 244,
                  child: TarjetaSuave(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    radio: 16,
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: RadarColors.advertencia.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.account_balance_outlined, size: 19, color: RadarColors.advertencia),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      p.tienda,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: cs.onSurface.withValues(alpha: 0.62),
                                      ),
                                    ),
                                  ),
                                  if (p.productos > 0)
                                    Text(
                                      '${p.productos} prod.',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                        color: RadarColors.advertencia.withValues(alpha: 0.9),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                leyendaCorta(p.texto),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, height: 1.18),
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
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icono, color: color, size: 21),
              ),
              const SizedBox(height: 6),
              Text(
                texto,
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: cs.onSurface),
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
            Icons.local_offer_rounded,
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
            alto: 268,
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
            alto: 244,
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
