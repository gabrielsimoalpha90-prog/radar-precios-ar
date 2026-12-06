import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formato.dart';
import '../../data/models.dart';
import '../../state/providers.dart';

/// Hoja para crear una alerta de precio sobre un producto.
Future<void> mostrarCrearAlerta(BuildContext context, ProductoResumen producto, {int? precioActual}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) =>
        _CrearAlerta(producto: producto, precioActual: precioActual ?? producto.cercaPrecio ?? producto.precioMin),
  );
}

class _CrearAlerta extends ConsumerStatefulWidget {
  const _CrearAlerta({required this.producto, this.precioActual});

  final ProductoResumen producto;
  final int? precioActual;

  @override
  ConsumerState<_CrearAlerta> createState() => _CrearAlertaState();
}

class _CrearAlertaState extends ConsumerState<_CrearAlerta> {
  TipoAlerta _tipo = TipoAlerta.precioObjetivo;
  double _porcentaje = 10;
  bool _soloCerca = true;
  late final TextEditingController _precio;
  String? _error;
  bool _guardando = false;

  @override
  void initState() {
    super.initState();
    final actual = widget.precioActual;
    final sugerido = actual == null ? null : (actual * 0.9).round();
    _precio = TextEditingController(text: sugerido == null ? '' : (sugerido / 100).toStringAsFixed(0));
  }

  @override
  void dispose() {
    _precio.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    int? objetivo;
    if (_tipo == TipoAlerta.precioObjetivo) {
      objetivo = Formato.centavosDesdeTexto(_precio.text);
      if (objetivo == null) {
        setState(() => _error = 'Escribí un precio válido, por ejemplo 1500 o 1.499,90');
        return;
      }
    }
    setState(() {
      _guardando = true;
      _error = null;
    });
    final u = ref.read(ubicacionProvider);
    final radio = ref.read(ajustesProvider).radioKm;
    final cerca = _soloCerca && u.disponible;
    final alerta = Alerta(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      producto: widget.producto,
      tipo: _tipo,
      precioObjetivo: objetivo,
      porcentaje: _tipo == TipoAlerta.baja ? _porcentaje : null,
      lat: cerca ? u.lat : null,
      lng: cerca ? u.lng : null,
      radioKm: cerca ? radio : null,
      ultimoPrecio: widget.precioActual,
      creada: DateTime.now(),
    );
    await ref.read(alertasProvider.notifier).crear(alerta);
    if (!mounted) return;
    Navigator.of(context).pop();
    final push = ref.read(pushProvider);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          push.disponible
              ? 'Alerta creada. Te vamos a avisar cuando se cumpla.'
              : 'Alerta creada. La revisamos cada vez que abrís la app (Cuenta › Mis alertas).',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final u = ref.watch(ubicacionProvider);
    final radio = ref.watch(ajustesProvider.select((a) => a.radioKm));
    final actual = widget.precioActual;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Alerta de precio', style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(widget.producto.nombre, style: t.bodyMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
            if (actual != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('Mejor precio actual: ${Formato.pesos(actual)}', style: t.bodySmall),
              ),
            const SizedBox(height: 16),
            SegmentedButton<TipoAlerta>(
              segments: const [
                ButtonSegment(value: TipoAlerta.precioObjetivo, label: Text('Precio'), icon: Icon(Icons.flag_outlined)),
                ButtonSegment(value: TipoAlerta.baja, label: Text('Baja %'), icon: Icon(Icons.trending_down)),
                ButtonSegment(
                  value: TipoAlerta.minimoHistorico,
                  label: Text('Mínimo'),
                  icon: Icon(Icons.vertical_align_bottom),
                ),
              ],
              selected: {_tipo},
              onSelectionChanged: (s) => setState(() => _tipo = s.first),
            ),
            const SizedBox(height: 16),
            switch (_tipo) {
              TipoAlerta.precioObjetivo => TextField(
                controller: _precio,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Avisarme cuando cueste hasta',
                  prefixText: r'$ ',
                  errorText: _error,
                ),
              ),
              TipoAlerta.baja => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Avisarme si baja ${_porcentaje.round()} % o más', style: t.bodyLarge),
                  Slider(
                    value: _porcentaje,
                    min: 5,
                    max: 50,
                    divisions: 9,
                    label: '${_porcentaje.round()} %',
                    onChanged: (v) => setState(() => _porcentaje = v),
                  ),
                ],
              ),
              TipoAlerta.minimoHistorico => Text(
                'Te avisamos cuando el precio quede por debajo del mínimo de los últimos 90 días.',
                style: t.bodyLarge,
              ),
            },
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _soloCerca && u.disponible,
              onChanged: u.disponible ? (v) => setState(() => _soloCerca = v) : null,
              title: const Text('Solo comercios cerca'),
              subtitle: Text(
                u.disponible ? '${u.descripcion} · $radio km' : 'Elegí tu ubicación para usar esta opción',
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _guardando ? null : _guardar,
                icon: _guardando
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.notifications_active_outlined),
                label: const Text('Crear alerta'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
