import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/providers.dart';
import '../../widgets/comunes.dart';
import '../../widgets/ios.dart';
import '../../widgets/tarjetas_oferta.dart';
import '../lista/lista_screen.dart';

const _ordenes = {
  'descuento': 'Mayor descuento',
  'ahorro': 'Más ahorro en \$',
  'precio': 'Menor precio',
  'cercania': 'Más cerca',
};
const _tipos = {
  null: 'Todas',
  'directo': 'Precio rebajado',
  'grupo': '2x1 y similares',
  'umbral': 'Por cantidad',
  'condicional': 'Con medio de pago',
};

/// Radar de ofertas con buscador instantáneo, filtros rápidos de 1 toque y filtros avanzados.
class OfertasScreen extends ConsumerStatefulWidget {
  const OfertasScreen({super.key, this.comercioId, this.titulo});

  final int? comercioId;
  final String? titulo;

  @override
  ConsumerState<OfertasScreen> createState() => _OfertasScreenState();
}

class _OfertasScreenState extends ConsumerState<OfertasScreen> {
  final _scroll = ScrollController();
  final _buscador = TextEditingController();
  Timer? _debounce;
  final List<Oferta> _items = [];
  String _texto = '';
  String _orden = 'descuento';
  String? _tipo;
  double _descuentoMin = 10;
  bool _soloReales = false;
  bool _cerca = true;
  int? _categoria;
  bool _cargando = false;
  bool _hayMas = true;
  Object? _error;
  int _pedido = 0;

  @override
  void initState() {
    super.initState();
    _cargar();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 400 && _hayMas && !_cargando) _cargar();
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _buscador.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _alEscribir(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      final limpio = q.trim();
      if (limpio == _texto) return;
      _cambiar(() => _texto = limpio);
    });
  }

  bool get _hayFiltrosExtra => _texto.isNotEmpty || _tipo != null || _soloReales || _categoria != null || _descuentoMin != 10;

  void _limpiarFiltros() {
    _buscador.clear();
    _cambiar(() {
      _texto = '';
      _tipo = null;
      _soloReales = false;
      _categoria = null;
      _descuentoMin = 10;
    });
  }

  Future<void> _cargar({bool reiniciar = false, bool forzarRed = false}) async {
    final pedido = ++_pedido;
    if (forzarRed) ref.read(apiProvider).limpiarCache();
    if (reiniciar) {
      _items.clear();
      _hayMas = true;
    }
    setState(() {
      _cargando = true;
      _error = null;
    });
    final u = ref.read(ubicacionProvider);
    final ajustes = ref.read(ajustesProvider);
    final usarCerca = _cerca && u.disponible;
    try {
      final r = await ref
          .read(apiProvider)
          .buscarOfertas(
            texto: _texto.isEmpty ? null : _texto,
            categoriaId: _categoria,
            comercioId: widget.comercioId,
            lat: usarCerca ? u.lat : null,
            lng: usarCerca ? u.lng : null,
            radioKm: ajustes.radioKm,
            descuentoMin: _descuentoMin,
            tipo: _tipo,
            soloReales: _soloReales,
            condicionales: ajustes.incluirCondicionales || _tipo == 'condicional',
            orden: _orden == 'cercania' && !usarCerca ? 'descuento' : _orden,
            offset: _items.length,
          );
      if (!mounted || pedido != _pedido) return;
      setState(() {
        _items.addAll(r);
        _hayMas = r.length == 40;
        _cargando = false;
      });
    } catch (e) {
      if (!mounted || pedido != _pedido) return;
      setState(() {
        _error = e;
        _cargando = false;
      });
    }
  }

  void _cambiar(VoidCallback f) {
    setState(f);
    _cargar(reiniciar: true);
  }

  @override
  Widget build(BuildContext context) {
    final u = ref.watch(ubicacionProvider);
    final categorias = ref.watch(categoriasProvider).valueOrNull ?? const <Categoria>[];
    final cs = Theme.of(context).colorScheme;
    ref.listen(ajustesProvider.select((a) => (a.radioKm, a.incluirCondicionales)), (_, _) => _cargar(reiniciar: true));
    ref.listen(ubicacionProvider.select((x) => (x.lat, x.lng)), (_, _) => _cargar(reiniciar: true));

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.titulo ?? 'Ofertas'),
        actions: [
          IconButton(tooltip: 'Más filtros', icon: const Icon(Icons.tune), onPressed: () => _filtros(categorias)),
          const BotonMiLista(),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
            child: ValueListenableBuilder<TextEditingValue>(
              valueListenable: _buscador,
              builder: (_, val, _) => TextField(
                controller: _buscador,
                textInputAction: TextInputAction.search,
                onChanged: _alEscribir,
                onSubmitted: (q) {
                  _debounce?.cancel();
                  _cambiar(() => _texto = q.trim());
                },
                decoration: InputDecoration(
                  hintText: 'Filtrar ofertas por producto o marca',
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  isDense: true,
                  suffixIcon: val.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Borrar',
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () {
                            _buscador.clear();
                            _cambiar(() => _texto = '');
                          },
                        ),
                ),
              ),
            ),
          ),
          if (widget.comercioId == null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
              child: Segmentado<bool>(
                valor: _cerca && u.disponible,
                opciones: const {true: 'Cerca tuyo', false: 'Todo el país'},
                onCambio: (v) => _cambiar(() => _cerca = v),
              ),
            ),
          if (_cerca && u.disponible && widget.comercioId == null)
            const Padding(padding: EdgeInsets.fromLTRB(0, 6, 0, 0), child: SelectorRadio()),
          // Filtros rápidos de 1 toque + orden
          SizedBox(
            height: 46,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              children: [
                for (final e in _ordenes.entries)
                  if (e.key != 'cercania' || (_cerca && u.disponible))
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(e.value),
                        selected: _orden == e.key,
                        onSelected: (_) => _cambiar(() => _orden = e.key),
                      ),
                    ),
              ],
            ),
          ),
          SizedBox(
            height: 42,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: FilterChip(
                    avatar: Icon(
                      Icons.verified_outlined,
                      size: 16,
                      color: _soloReales ? Colors.white : RadarColors.verde,
                    ),
                    label: const Text('Solo reales'),
                    selected: _soloReales,
                    onSelected: (v) => _cambiar(() => _soloReales = v),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: FilterChip(
                    label: const Text('20%+ OFF'),
                    selected: _descuentoMin >= 20 && _descuentoMin < 30,
                    onSelected: (v) => _cambiar(() => _descuentoMin = v ? 20 : 10),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: FilterChip(
                    label: const Text('30%+ OFF'),
                    selected: _descuentoMin >= 30,
                    onSelected: (v) => _cambiar(() => _descuentoMin = v ? 30 : 10),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: FilterChip(
                    label: const Text('2x1 y promos'),
                    selected: _tipo == 'grupo',
                    onSelected: (v) => _cambiar(() => _tipo = v ? 'grupo' : null),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: FilterChip(
                    label: const Text('Bancarias'),
                    selected: _tipo == 'condicional',
                    onSelected: (v) => _cambiar(() => _tipo = v ? 'condicional' : null),
                  ),
                ),
                if (_hayFiltrosExtra)
                  ActionChip(
                    avatar: const Icon(Icons.restart_alt, size: 16),
                    label: const Text('Limpiar'),
                    onPressed: _limpiarFiltros,
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    [
                      if (!_cargando && _items.isNotEmpty) '${_items.length}${_hayMas ? '+' : ''} ofertas',
                      'Desde ${_descuentoMin.round()}%',
                      if (_tipo != null) _tipos[_tipo]!,
                      if (_soloReales) 'verificadas',
                      if (_categoria != null) categorias.where((c) => c.id == _categoria).firstOrNull?.nombre,
                    ].whereType<String>().join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurface.withValues(alpha: 0.62)),
                  ),
                ),
              ],
            ),
          ),
          Expanded(child: _lista()),
        ],
      ),
    );
  }

  Widget _lista() {
    if (_error != null && _items.isEmpty) {
      return EstadoError(error: _error!, onReintentar: () => _cargar(reiniciar: true, forzarRed: true));
    }
    if (_cargando && _items.isEmpty) return const CargandoLista();
    if (_items.isEmpty) {
      return EstadoVacio(
        icono: Icons.local_offer_outlined,
        titulo: 'No hay ofertas con estos filtros',
        mensaje: 'Probá con un radio más grande, menos descuento mínimo o buscá en todo el país.',
        accion: _hayFiltrosExtra ? 'Limpiar filtros' : null,
        onAccion: _hayFiltrosExtra ? _limpiarFiltros : null,
      );
    }
    return RefreshIndicator(
      onRefresh: () => _cargar(reiniciar: true, forzarRed: true),
      child: ListView.builder(
        controller: _scroll,
        padding: const EdgeInsets.only(top: 4, bottom: 24),
        itemCount: _items.length + (_hayMas ? 1 : 0),
        itemBuilder: (_, i) => i >= _items.length
            ? const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              )
            : TarjetaOferta(oferta: _items[i]),
      ),
    );
  }

  Future<void> _filtros(List<Categoria> categorias) async {
    var descuento = _descuentoMin;
    var tipo = _tipo;
    var reales = _soloReales;
    var categoria = _categoria;
    final aplicar = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, set) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Filtros', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                Text('Descuento mínimo: ${descuento.round()} %'),
                Slider(
                  value: descuento,
                  min: 0,
                  max: 60,
                  divisions: 12,
                  label: '${descuento.round()} %',
                  onChanged: (v) => set(() => descuento = v),
                ),
                const Text('Tipo de promoción'),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final e in _tipos.entries)
                      ChoiceChip(
                        label: Text(e.value),
                        selected: tipo == e.key,
                        onSelected: (_) => set(() => tipo = e.key),
                      ),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: reales,
                  onChanged: (v) => set(() => reales = v),
                  title: const Text('Solo ofertas reales'),
                  subtitle: const Text('Más baratas que el precio típico del último mes'),
                ),
                DropdownButtonFormField<int?>(
                  initialValue: categoria,
                  decoration: const InputDecoration(labelText: 'Categoría'),
                  items: [
                    const DropdownMenuItem<int?>(value: null, child: Text('Todas')),
                    for (final c in categorias) DropdownMenuItem<int?>(value: c.id, child: Text(c.nombre)),
                  ],
                  onChanged: (v) => set(() => categoria = v),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Aplicar')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (aplicar != true) return;
    _cambiar(() {
      _descuentoMin = descuento;
      _tipo = tipo;
      _soloReales = reales;
      _categoria = categoria;
    });
  }
}
