import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/formato.dart';
import '../../data/models.dart';
import '../../services/monetizacion.dart';
import '../../state/providers.dart';
import '../../widgets/comunes.dart';
import '../../widgets/tarjetas_oferta.dart';
import '../ofertas/ofertas_screen.dart';

final ofertasSucursalProvider = FutureProvider.autoDispose.family<List<Oferta>, int>(
  (ref, id) => ref.watch(apiProvider).ofertasDeSucursal(id),
);

class SucursalScreen extends ConsumerWidget {
  const SucursalScreen({super.key, required this.sucursal});

  final Sucursal sucursal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = sucursal;
    final ofertas = ref.watch(ofertasSucursalProvider(s.id));
    final t = Theme.of(context).textTheme;
    const dias = ['lunes', 'martes', 'miercoles', 'jueves', 'viernes', 'sabado', 'domingo'];
    const nombres = ['Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado', 'Domingo'];

    return Scaffold(
      appBar: AppBar(title: Text(s.comercio)),
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(ofertasSucursalProvider(s.id)),
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (s.nombre != null) Text(s.nombre!, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text(s.direccionCompleta, style: t.bodyLarge),
                  if (s.distanciaKm != null) Text('A ${Formato.distancia(s.distanciaKm)}', style: t.bodyMedium),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        icon: const Icon(Icons.directions),
                        label: const Text('Cómo llegar'),
                        onPressed: () =>
                            launchUrl(EnlacesCompra.comoLlegar(s.lat, s.lng), mode: LaunchMode.externalApplication),
                      ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.local_offer_outlined),
                        label: Text('Ofertas de ${s.comercio}'),
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => OfertasScreen(comercioId: s.comercioId, titulo: 'Ofertas de ${s.comercio}'),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (s.horarios.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Text('Horarios informados', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    for (var i = 0; i < dias.length; i++)
                      if (s.horarios[dias[i]] != null)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 1),
                          child: Row(
                            children: [
                              SizedBox(width: 90, child: Text(nombres[i], style: t.bodyMedium)),
                              Expanded(child: Text(s.horarios[dias[i]]!, style: t.bodyMedium)),
                            ],
                          ),
                        ),
                  ],
                  if (!s.detalle)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        'Esta sucursal no tiene precios propios cargados: las ofertas son las de referencia de la cadena.',
                        style: t.bodySmall,
                      ),
                    ),
                ],
              ),
            ),
            TituloSeccion(s.detalle ? 'Ofertas en esta sucursal' : 'Ofertas de la cadena'),
            ofertas.when(
              loading: () => const CargandoLista(filas: 4),
              error: (e, _) => EstadoError(error: e, onReintentar: () => ref.invalidate(ofertasSucursalProvider(s.id))),
              data: (lista) => lista.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('No hay promociones informadas hoy para esta sucursal.'),
                    )
                  : Column(children: [for (final o in lista) TarjetaOferta(oferta: o)]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: FuenteFecha(fecha: s.actualizado, estimado: !s.detalle),
            ),
          ],
        ),
      ),
    );
  }
}
