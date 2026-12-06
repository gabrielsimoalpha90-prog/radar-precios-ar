import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/env.dart';
import '../../core/formato.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../services/monetizacion.dart';
import '../../state/providers.dart';
import '../../widgets/comunes.dart';
import '../../widgets/ubicacion_sheet.dart';
import '../sucursal/sucursal_screen.dart';

final sucursalesCercanasProvider = FutureProvider.autoDispose.family<List<Sucursal>, (double, double, int)>(
  (ref, k) => ref.watch(apiProvider).sucursalesCercanas(lat: k.$1, lng: k.$2, radioKm: k.$3),
);

const _paleta = [
  Color(0xFF1E88E5),
  Color(0xFFE53935),
  Color(0xFF43A047),
  Color(0xFFFB8C00),
  Color(0xFF8E24AA),
  Color(0xFF00ACC1),
  Color(0xFF6D4C41),
  Color(0xFFD81B60),
  Color(0xFF3949AB),
  Color(0xFF7CB342),
];

Color colorComercio(int comercioId) => _paleta[comercioId.abs() % _paleta.length];

/// Mapa de sucursales dentro del radio elegido (OpenStreetMap).
class MapaScreen extends ConsumerStatefulWidget {
  const MapaScreen({super.key});

  @override
  ConsumerState<MapaScreen> createState() => _MapaScreenState();
}

class _MapaScreenState extends ConsumerState<MapaScreen> {
  final _mapa = MapController();
  Sucursal? _elegida;
  int? _filtroComercio;

  double _zoomPara(int km) => (14.6 - math.log(km) / math.ln2).clamp(7, 15).toDouble();

  @override
  Widget build(BuildContext context) {
    final u = ref.watch(ubicacionProvider);
    final radio = ref.watch(ajustesProvider.select((a) => a.radioKm));
    ref.listen(ajustesProvider.select((a) => a.radioKm), (_, km) {
      if (u.disponible) _mapa.move(LatLng(u.lat!, u.lng!), _zoomPara(km));
    });

    if (!u.disponible) {
      return Scaffold(
        appBar: AppBar(title: const Text('Mapa de sucursales')),
        body: EstadoVacio(
          icono: Icons.location_searching,
          titulo: 'Elegí tu ubicación',
          mensaje: 'Para ver las sucursales cercanas necesitamos saber dónde buscar.',
          accion: 'Elegir ubicación',
          onAccion: () => mostrarSelectorUbicacion(context),
        ),
      );
    }

    final centro = LatLng(u.lat!, u.lng!);
    final datos = ref.watch(sucursalesCercanasProvider((u.lat!, u.lng!, radio)));
    final todas = datos.valueOrNull ?? const <Sucursal>[];
    final comercios = <int, String>{for (final s in todas) s.comercioId: s.comercio};
    final visibles = _filtroComercio == null ? todas : todas.where((s) => s.comercioId == _filtroComercio).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mapa de sucursales'),
        actions: [
          IconButton(
            tooltip: 'Lista',
            icon: const Icon(Icons.list),
            onPressed: visibles.isEmpty ? null : () => _lista(visibles),
          ),
        ],
      ),
      body: Column(
        children: [
          const Padding(padding: EdgeInsets.fromLTRB(16, 8, 16, 4), child: BarraUbicacion()),
          const SelectorRadio(),
          if (comercios.length > 1)
            SizedBox(
              height: 46,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text('Todas (${todas.length})'),
                      selected: _filtroComercio == null,
                      onSelected: (_) => setState(() => _filtroComercio = null),
                    ),
                  ),
                  for (final c in comercios.entries)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        avatar: CircleAvatar(backgroundColor: colorComercio(c.key), radius: 6),
                        label: Text(c.value),
                        selected: _filtroComercio == c.key,
                        onSelected: (_) => setState(() => _filtroComercio = c.key),
                      ),
                    ),
                ],
              ),
            ),
          Expanded(
            child: Stack(
              children: [
                FlutterMap(
                  mapController: _mapa,
                  options: MapOptions(
                    initialCenter: centro,
                    initialZoom: _zoomPara(radio),
                    minZoom: 4,
                    maxZoom: 18,
                    onTap: (_, _) => setState(() => _elegida = null),
                  ),
                  children: [
                    TileLayer(urlTemplate: Env.tilesUrl, userAgentPackageName: Env.appId, maxZoom: 19),
                    CircleLayer(
                      circles: [
                        CircleMarker(
                          point: centro,
                          radius: radio * 1000.0,
                          useRadiusInMeter: true,
                          color: RadarColors.lime.withValues(alpha: 0.08),
                          borderColor: RadarColors.navySoft.withValues(alpha: 0.5),
                          borderStrokeWidth: 1.5,
                        ),
                      ],
                    ),
                    MarkerLayer(
                      markers: [
                        for (final s in visibles)
                          Marker(
                            point: LatLng(s.lat, s.lng),
                            width: 34,
                            height: 34,
                            child: GestureDetector(
                              onTap: () => setState(() => _elegida = s),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: colorComercio(s.comercioId),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white, width: _elegida?.id == s.id ? 3 : 2),
                                  boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
                                ),
                                child: const Icon(Icons.storefront, size: 18, color: Colors.white),
                              ),
                            ),
                          ),
                        Marker(
                          point: centro,
                          width: 22,
                          height: 22,
                          child: Container(
                            decoration: BoxDecoration(
                              color: RadarColors.navy,
                              shape: BoxShape.circle,
                              border: Border.all(color: RadarColors.lime, width: 4),
                            ),
                          ),
                        ),
                      ],
                    ),
                    RichAttributionWidget(
                      attributions: [
                        TextSourceAttribution(
                          'Colaboradores de OpenStreetMap',
                          onTap: () => launchUrl(
                            Uri.parse('https://www.openstreetmap.org/copyright'),
                            mode: LaunchMode.externalApplication,
                          ),
                        ),
                        const TextSourceAttribution('Sucursales: Precios Claros (SEPA)', prependCopyright: false),
                      ],
                    ),
                  ],
                ),
                if (datos.isLoading) const Positioned(top: 12, right: 12, child: _Cargando()),
                if (datos.hasError)
                  Positioned(
                    left: 16,
                    right: 16,
                    top: 12,
                    child: Material(
                      borderRadius: BorderRadius.circular(12),
                      color: Theme.of(context).colorScheme.errorContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(
                          'No se pudieron cargar las sucursales. Deslizá para reintentar.',
                          style: TextStyle(color: Theme.of(context).colorScheme.onErrorContainer),
                        ),
                      ),
                    ),
                  ),
                if (!datos.isLoading && !datos.hasError && todas.isEmpty)
                  const Positioned(
                    left: 16,
                    right: 16,
                    top: 12,
                    child: Card(
                      child: Padding(
                        padding: EdgeInsets.all(12),
                        child: Text('No hay sucursales informadas en este radio. Probá con uno más grande.'),
                      ),
                    ),
                  ),
                if (_elegida != null)
                  Positioned(left: 12, right: 12, bottom: 12, child: _FichaSucursal(sucursal: _elegida!)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _lista(List<Sucursal> sucursales) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        builder: (context, scroll) => ListView.builder(
          controller: scroll,
          itemCount: sucursales.length,
          itemBuilder: (_, i) {
            final s = sucursales[i];
            return ListTile(
              leading: CircleAvatar(
                backgroundColor: colorComercio(s.comercioId),
                child: const Icon(Icons.storefront, color: Colors.white, size: 18),
              ),
              title: Text(s.comercio),
              subtitle: Text(
                [s.nombre, s.direccionCompleta].whereType<String>().where((x) => x.isNotEmpty).join(' · '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Text(Formato.distancia(s.distanciaKm)),
              onTap: () {
                Navigator.pop(context);
                Navigator.of(this.context).push(MaterialPageRoute<void>(builder: (_) => SucursalScreen(sucursal: s)));
              },
            );
          },
        ),
      ),
    );
  }
}

class _Cargando extends StatelessWidget {
  const _Cargando();

  @override
  Widget build(BuildContext context) => const Card(
    child: Padding(
      padding: EdgeInsets.all(10),
      child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
    ),
  );
}

class _FichaSucursal extends StatelessWidget {
  const _FichaSucursal({required this.sucursal});

  final Sucursal sucursal;

  @override
  Widget build(BuildContext context) {
    final s = sucursal;
    final t = Theme.of(context).textTheme;
    return Card(
      elevation: 6,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                CircleAvatar(radius: 6, backgroundColor: colorComercio(s.comercioId)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(s.comercio, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                ),
                Text(Formato.distancia(s.distanciaKm), style: t.bodyMedium),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              [s.nombre, s.direccionCompleta].whereType<String>().where((x) => x.isNotEmpty).join(' · '),
              style: t.bodyMedium,
            ),
            if (!s.detalle)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('Sin precios propios: se muestran los de referencia de la cadena.', style: t.bodySmall),
              ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    icon: const Icon(Icons.local_offer_outlined),
                    label: const Text('Ver ofertas'),
                    onPressed: () => Navigator.of(
                      context,
                    ).push(MaterialPageRoute<void>(builder: (_) => SucursalScreen(sucursal: s))),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  icon: const Icon(Icons.directions),
                  label: const Text('Ir'),
                  onPressed: () =>
                      launchUrl(EnlacesCompra.comoLlegar(s.lat, s.lng), mode: LaunchMode.externalApplication),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
