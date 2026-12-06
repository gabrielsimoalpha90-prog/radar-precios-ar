import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formato.dart';
import '../../core/theme.dart';
import '../../state/providers.dart';
import '../../widgets/comunes.dart';
import '../../widgets/tarjeta_producto.dart';

/// Mis alertas de precio, con su estado actual.
class AlertasScreen extends ConsumerWidget {
  const AlertasScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final alertas = ref.watch(alertasProvider);
    final estados = ref.watch(estadoAlertasProvider);
    final push = ref.watch(pushProvider);
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Mis alertas')),
      body: alertas.isEmpty
          ? const EstadoVacio(
              icono: Icons.notifications_none,
              titulo: 'No tenés alertas',
              mensaje: 'Abrí un producto y tocá la campanita para que te avisemos cuando baje de precio.',
            )
          : RefreshIndicator(
              onRefresh: () async => ref.invalidate(estadoAlertasProvider),
              child: ListView(
                padding: const EdgeInsets.only(bottom: 24),
                children: [
                  if (!push.disponible)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      child: Text(
                        'Las alertas se revisan cada vez que abrís la app. Las notificaciones al teléfono se activan '
                        'cuando el servicio de avisos esté configurado.',
                        style: t.bodySmall,
                      ),
                    ),
                  for (final a in alertas)
                    Builder(
                      builder: (context) {
                        final estado = estados.valueOrNull?.where((e) => e.alerta.id == a.id).firstOrNull;
                        final mejor = estado?.mejor;
                        return Card(
                          margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: () => abrirProducto(context, a.producto),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      ImagenProducto(url: a.producto.imagenUrl, tamano: 48),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              a.producto.nombre,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              a.tipo.name == 'precioObjetivo' && a.precioObjetivo != null
                                                  ? 'Avisar hasta ${Formato.pesos(a.precioObjetivo)}'
                                                  : a.descripcion,
                                              style: t.bodySmall,
                                            ),
                                            if (a.radioKm != null)
                                              Text('Comercios a ${a.radioKm} km', style: t.bodySmall),
                                          ],
                                        ),
                                      ),
                                      Switch(
                                        value: a.activa,
                                        onChanged: (_) => ref.read(alertasProvider.notifier).alternar(a.id),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      if (estados.isLoading)
                                        const Text('Revisando precios…')
                                      else if (mejor == null)
                                        const Text('Sin precio disponible por ahora')
                                      else ...[
                                        Icon(
                                          estado!.cumplida ? Icons.check_circle : Icons.schedule,
                                          size: 18,
                                          color: estado.cumplida ? RadarColors.ahorro : null,
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            '${estado.cumplida ? '¡Se cumplió! ' : 'Hoy: '}${Formato.pesos(mejor.precio)}'
                                            '${mejor.comercio == null ? '' : ' en ${mejor.comercio}'}'
                                            '${mejor.estimado ? ' (referencia de la cadena)' : ''}',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w600,
                                              color: estado.cumplida ? RadarColors.ahorro : null,
                                            ),
                                          ),
                                        ),
                                      ],
                                      IconButton(
                                        tooltip: 'Borrar alerta',
                                        icon: const Icon(Icons.delete_outline),
                                        onPressed: () => ref.read(alertasProvider.notifier).borrar(a.id),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
    );
  }
}
