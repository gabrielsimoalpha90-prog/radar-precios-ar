import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/api.dart';
import '../data/models.dart';
import '../state/providers.dart';

Future<void> mostrarSelectorUbicacion(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const _SelectorUbicacion(),
  );
}

class _SelectorUbicacion extends ConsumerStatefulWidget {
  const _SelectorUbicacion();

  @override
  ConsumerState<_SelectorUbicacion> createState() => _SelectorUbicacionState();
}

class _SelectorUbicacionState extends ConsumerState<_SelectorUbicacion> {
  final _texto = TextEditingController();
  Timer? _espera;
  List<Localidad> _resultados = const [];
  bool _buscando = false;
  String? _error;

  @override
  void dispose() {
    _espera?.cancel();
    _texto.dispose();
    super.dispose();
  }

  void _alEscribir(String q) {
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 450), () => _buscar(q));
  }

  Future<void> _buscar(String q) async {
    if (q.trim().length < 3) {
      setState(() {
        _resultados = const [];
        _error = null;
      });
      return;
    }
    setState(() {
      _buscando = true;
      _error = null;
    });
    try {
      final r = await ref.read(externosProvider).buscarLocalidades(q);
      if (!mounted) return;
      setState(() {
        _resultados = r;
        _buscando = false;
        _error = r.isEmpty ? 'No encontramos esa localidad.' : null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _buscando = false;
        _error = mensajeError(e);
      });
    }
  }

  Future<void> _usarGps() async {
    final ok = await ref.read(ubicacionProvider.notifier).usarGps();
    if (ok && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final u = ref.watch(ubicacionProvider);
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            Text(
              '¿Dónde buscamos precios?',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              'Usamos tu ubicación solo para calcular distancias a los comercios. No se comparte con nadie.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: u.cargando ? null : _usarGps,
              icon: u.cargando
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.my_location),
              label: Text(u.cargando ? 'Buscando…' : 'Usar mi ubicación (GPS)'),
            ),
            if (u.error != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: cs.errorContainer, borderRadius: BorderRadius.circular(12)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(u.error!, style: TextStyle(color: cs.onErrorContainer)),
                    if (u.irAAjustes || u.activarServicio)
                      TextButton(
                        onPressed: () => ref.read(ubicacionProvider.notifier).abrirAjustes(),
                        child: Text(u.activarServicio ? 'Activar ubicación' : 'Abrir ajustes'),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
            Text(
              'O buscá tu localidad',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _texto,
              textInputAction: TextInputAction.search,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                hintText: 'Ej.: Río Ceballos, Rosario, Palermo',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _buscando
                    ? const Padding(
                        padding: EdgeInsets.all(14),
                        child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                      )
                    : null,
              ),
              onChanged: _alEscribir,
              onSubmitted: _buscar,
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(_error!, style: TextStyle(color: cs.error)),
              ),
            for (final l in _resultados)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.location_on_outlined),
                title: Text(l.nombre),
                subtitle: Text([l.departamento, l.provincia].whereType<String>().join(', ')),
                onTap: () async {
                  await ref.read(ubicacionProvider.notifier).elegir(l);
                  if (context.mounted) Navigator.of(context).pop();
                },
              ),
            if (_resultados.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Localidades: API Georef Argentina (datos oficiales).',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            if (u.disponible) ...[
              const Divider(height: 32),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.place),
                title: Text(u.descripcion),
                subtitle: const Text('Ubicación actual de búsqueda'),
                trailing: TextButton(
                  onPressed: () async {
                    await ref.read(ubicacionProvider.notifier).olvidar();
                    if (context.mounted) Navigator.of(context).pop();
                  },
                  child: const Text('Quitar'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
