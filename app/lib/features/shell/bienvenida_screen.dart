import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../state/providers.dart';
import '../../widgets/ubicacion_sheet.dart';

/// Primera apertura: qué hace la app y de dónde salen los precios. Pide la ubicación.
class BienvenidaScreen extends ConsumerWidget {
  const BienvenidaScreen({super.key, required this.onListo});

  final VoidCallback onListo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final u = ref.watch(ubicacionProvider);
    Widget punto(IconData icono, String titulo, String texto) => Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: RadarColors.lime, borderRadius: BorderRadius.circular(12)),
            child: Icon(icono, color: RadarColors.navy),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16),
                ),
                const SizedBox(height: 2),
                Text(texto, style: TextStyle(color: Colors.white.withValues(alpha: 0.8))),
              ],
            ),
          ),
        ],
      ),
    );

    return Scaffold(
      backgroundColor: RadarColors.navy,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.radar, color: RadarColors.lime, size: 48),
              const SizedBox(height: 16),
              const Text(
                'Radar de Precios',
                style: TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w900, height: 1.05),
              ),
              const Text(
                'Encontrá. Compará. Ahorrá.',
                style: TextStyle(color: RadarColors.lime, fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 28),
              punto(
                Icons.verified_outlined,
                'Precios oficiales',
                'Usamos la base pública Precios Claros (SEPA), que actualizan cada día los supermercados.',
              ),
              punto(
                Icons.near_me_outlined,
                'Cerca tuyo o en todo el país',
                'Compará sucursales en 5, 10, 25, 50 o 100 km, o mirá el precio más bajo del país.',
              ),
              punto(
                Icons.shopping_basket_outlined,
                'Tu lista, más barata',
                'Armá la lista del súper y te decimos en qué comercio te conviene comprar todo.',
              ),
              const Spacer(),
              if (u.error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(u.error!, style: const TextStyle(color: RadarColors.advertencia)),
                ),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: RadarColors.lime,
                    foregroundColor: RadarColors.navy,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  icon: u.cargando
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: RadarColors.navy),
                        )
                      : const Icon(Icons.my_location),
                  label: const Text('Usar mi ubicación', style: TextStyle(fontWeight: FontWeight.w800)),
                  onPressed: u.cargando
                      ? null
                      : () async {
                          if (await ref.read(ubicacionProvider.notifier).usarGps()) onListo();
                        },
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white54),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: () async {
                    await mostrarSelectorUbicacion(context);
                    if (ref.read(ubicacionProvider).disponible) onListo();
                  },
                  child: const Text('Elegir mi localidad'),
                ),
              ),
              TextButton(
                onPressed: onListo,
                child: const Text('Ahora no', style: TextStyle(color: Colors.white70)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
