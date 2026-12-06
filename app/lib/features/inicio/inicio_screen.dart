import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formato.dart';
import '../../core/theme.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../../state/providers.dart';
import '../../widgets/comunes.dart';
import '../../widgets/tarjetas_oferta.dart';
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
      appBar: AppBar(
        titleSpacing: 16,
        title: const _Marca(),
        actions: [
          IconButton(
            tooltip: 'Escanear código de barras',
            icon: const Icon(Icons.qr_code_scanner),
            onPressed: () => abrirEscaner(context),
          ),
          const BotonMiLista(),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(estadoDatosProvider);
          ref.invalidate(radarProvider);
          await ref.read(radarProvider.future).catchError((_) => const DatosRadar());
        },
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            const _Hero(),
            const Padding(padding: EdgeInsets.fromLTRB(16, 12, 16, 0), child: BarraUbicacion()),
            const SizedBox(height: 12),
            const _AccionesRapidas(),
            if (!api.configurado)
              const Padding(
                padding: EdgeInsets.all(16),
                child: EstadoError(error: BackendNoConfigurado()),
              )
            else
              estado.when(
                loading: () => const CargandoLista(filas: 3),
                error: (e, _) => EstadoError(error: e, onReintentar: () => ref.invalidate(estadoDatosProvider)),
                data: (e) => !e.hayDatos
                    ? const Padding(padding: EdgeInsets.only(top: 24), child: AvisoSinDatos())
                    : radar.when(
                        loading: () => const CargandoLista(filas: 3),
                        error: (err, _) => EstadoError(error: err, onReintentar: () => ref.invalidate(radarProvider)),
                        data: (r) => _Radar(radar: r, conUbicacion: u.disponible),
                      ),
              ),
            estado.maybeWhen(
              data: (e) => e.hayDatos
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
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
          ],
        ),
      ),
    );
  }
}

class _Marca extends StatelessWidget {
  const _Marca();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: RadarColors.navy, borderRadius: BorderRadius.circular(10)),
            child: const Icon(Icons.radar, color: RadarColors.lime, size: 22),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'RADAR DE PRECIOS',
                style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 0.5, fontSize: 16, color: cs.onSurface),
              ),
              Text(
                'ARGENTINA',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  letterSpacing: 2.5,
                  fontSize: 10,
                  color: cs.onSurface.withValues(alpha: 0.6),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Hero extends ConsumerWidget {
  const _Hero();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          colors: [RadarColors.navy, RadarColors.navySoft],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Comprá mejor.',
            style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w900, height: 1.1),
          ),
          const Text(
            'Pagá menos.',
            style: TextStyle(color: RadarColors.lime, fontSize: 26, fontWeight: FontWeight.w900, height: 1.1),
          ),
          const SizedBox(height: 6),
          Text(
            'Precios oficiales de supermercados, cerca tuyo o en todo el país.',
            style: TextStyle(color: Colors.white.withValues(alpha: 0.8)),
          ),
          const SizedBox(height: 14),
          Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => irABuscar(ref),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                child: Row(
                  children: [
                    Icon(Icons.search, color: RadarColors.navy),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '¿Qué estás buscando? Ej. aceite, yerba…',
                        style: TextStyle(color: Color(0xFF5B6B80)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AccionesRapidas extends StatelessWidget {
  const _AccionesRapidas();

  @override
  Widget build(BuildContext context) {
    Widget boton(IconData icono, String texto, VoidCallback onTap) => Expanded(
      child: Card(
        margin: const EdgeInsets.symmetric(horizontal: 4),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              children: [
                Icon(icono, color: Theme.of(context).colorScheme.primary),
                const SizedBox(height: 6),
                Text(
                  texto,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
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
            () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const OfertasScreen())),
          ),
          boton(
            Icons.map_outlined,
            'Mapa',
            () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MapaScreen())),
          ),
          boton(Icons.qr_code_scanner, 'Escanear', () => abrirEscaner(context)),
          boton(Icons.shopping_basket_outlined, 'Mi lista', () => abrirLista(context)),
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
