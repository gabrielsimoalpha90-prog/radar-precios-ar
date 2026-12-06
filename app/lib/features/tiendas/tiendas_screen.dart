import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../data/tiendas.dart';
import '../../state/providers.dart';
import '../../widgets/ios.dart';
import '../gangas/gangas_screen.dart';

/// Tiendas online que consulta la app, agrupadas por rubro, y las que no se pueden integrar (con el motivo).
class TiendasScreen extends ConsumerWidget {
  const TiendasScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tiendas = ref.watch(tiendasProvider).valueOrNull ?? tiendasIniciales;
    final experimentales = ref.watch(tiendasExperimentalesProvider);
    final cs = Theme.of(context).colorScheme;
    final activas = tiendas.where((t) => t.activa && t.consultable).toList();
    final otras = tiendas.where((t) => !t.activa || !t.consultable).toList();

    Widget grupo(String titulo, List<Widget> filas) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 10, 6, 6),
            child: Text(
              titulo.toUpperCase(),
              style: TextStyle(fontSize: 12, letterSpacing: 0.4, color: cs.onSurface.withValues(alpha: 0.55)),
            ),
          ),
          TarjetaSuave(
            padding: EdgeInsets.zero,
            radio: 14,
            child: Column(
              children: [
                for (var i = 0; i < filas.length; i++) ...[if (i > 0) const Divider(indent: 52), filas[i]],
              ],
            ),
          ),
        ],
      ),
    );

    Widget fila(Tienda t, {bool disponible = true}) => ListTile(
      dense: true,
      leading: Icon(
        disponible ? Icons.check_circle : (t.experimental ? Icons.science_outlined : Icons.block),
        color: disponible ? RadarColors.verde : cs.onSurface.withValues(alpha: 0.4),
        size: 22,
      ),
      title: Text(t.nombre, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(t.nota ?? t.dominio, maxLines: 2, overflow: TextOverflow.ellipsis),
      onTap: disponible ? () => abrirEnlace(context, Uri.parse('https://${t.dominio}')) : null,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Tiendas')),
      body: ListView(
        padding: EdgeInsets.only(bottom: 24 + MediaQuery.paddingOf(context).bottom),
        children: [
          TituloGrande(
            '${activas.length} tiendas',
            subtitulo: 'Se consultan a la vez cuando buscás en "Tiendas online".',
          ),
          for (final r in Rubro.values)
            if (activas.any((t) => t.rubros.contains(r)))
              grupo(r.nombre, [for (final t in activas.where((t) => t.rubros.contains(r))) fila(t)]),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: TarjetaSuave(
              padding: EdgeInsets.zero,
              radio: 14,
              child: SwitchListTile.adaptive(
                value: experimentales,
                title: const Text('Probar tiendas experimentales'),
                subtitle: const Text(
                  'Algunas tiendas rechazan consultas desde servidores. Desde tu celular quizás respondan.',
                ),
                onChanged: (v) {
                  ref.read(tiendasExperimentalesProvider.notifier).state = v;
                  ref.read(almacenProvider).guardarTiendasExperimentales(v);
                },
              ),
            ),
          ),
          if (otras.isNotEmpty) grupo('No disponibles', [for (final t in otras) fila(t, disponible: false)]),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 4, 22, 0),
            child: Text(
              'Usamos solo las búsquedas públicas que cada tienda ofrece en su web. Los precios, las cuotas y las '
              'promociones son los que publica cada tienda en el momento de la búsqueda; confirmalos antes de comprar.',
              style: TextStyle(fontSize: 12, color: cs.onSurface.withValues(alpha: 0.55)),
            ),
          ),
        ],
      ),
    );
  }
}
