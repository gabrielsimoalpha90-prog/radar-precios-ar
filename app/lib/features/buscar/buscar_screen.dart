import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api.dart';
import '../../data/models.dart';
import '../../state/providers.dart';
import '../../widgets/comunes.dart';
import '../../widgets/ios.dart';
import '../../widgets/tarjeta_producto.dart';
import '../escaner/escaner_screen.dart';
import '../lista/lista_screen.dart';
import '../ofertas/ofertas_screen.dart';
import 'buscar_online.dart';

/// Pedido para enfocar el buscador (desde otras pestañas).
final pedidoBusquedaProvider = StateProvider<int>((ref) => 0);

void irABuscar(WidgetRef ref) {
  ref.read(pestanaProvider.notifier).state = 2;
  ref.read(pedidoBusquedaProvider.notifier).state++;
}

const ordenesBusqueda = {'relevancia': 'Relevancia', 'precio': 'Menor precio', 'cercania': 'Más cerca'};

class BuscarScreen extends ConsumerStatefulWidget {
  const BuscarScreen({super.key});

  @override
  ConsumerState<BuscarScreen> createState() => _BuscarScreenState();
}

class _BuscarScreenState extends ConsumerState<BuscarScreen> {
  final _texto = TextEditingController();
  final _foco = FocusNode();
  final _scroll = ScrollController();
  Timer? _espera;

  String _consulta = '';
  late String _modo = ref.read(almacenProvider).modoBusqueda();
  String _orden = 'relevancia';
  int? _categoria;
  final List<ProductoResumen> _resultados = [];
  bool _cargando = false;
  bool _hayMas = false;
  Object? _error;
  int _pedido = 0;

  static const _pagina = 30;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 400 && _hayMas && !_cargando) {
        _buscar(agregar: true);
      }
    });
  }

  @override
  void dispose() {
    _espera?.cancel();
    _texto.dispose();
    _foco.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _alEscribir(String q) {
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 300), () => _nuevaBusqueda(q));
  }

  void _nuevaBusqueda(String q) {
    final limpio = q.trim();
    if (limpio == _consulta && _resultados.isNotEmpty) return;
    setState(() {
      _consulta = limpio;
      _resultados.clear();
      _error = null;
      _hayMas = false;
    });
    if (_modo == 'online') {
      if (limpio.length >= 3) unawaited(ref.read(almacenProvider).agregarBusqueda(limpio));
      return;
    }
    if (limpio.length >= 2 || _categoria != null) _buscar();
  }

  void _cambiarModo(String m) {
    setState(() => _modo = m);
    unawaited(ref.read(almacenProvider).guardarModoBusqueda(m));
    if (m == 'cerca' && (_consulta.length >= 2 || _categoria != null)) {
      _resultados.clear();
      _buscar();
    }
  }

  Future<void> _buscar({bool agregar = false}) async {
    final pedido = ++_pedido;
    setState(() => _cargando = true);
    final u = ref.read(ubicacionProvider);
    final radio = ref.read(ajustesProvider).radioKm;
    try {
      final r = await ref
          .read(apiProvider)
          .buscarProductos(
            texto: _consulta.isEmpty ? null : _consulta,
            categoriaId: _categoria,
            lat: u.lat,
            lng: u.lng,
            radioKm: radio,
            orden: _orden == 'cercania' && !u.disponible ? 'relevancia' : _orden,
            limite: _pagina,
            offset: agregar ? _resultados.length : 0,
          );
      if (!mounted || pedido != _pedido) return;
      setState(() {
        if (!agregar) _resultados.clear();
        _resultados.addAll(r);
        _hayMas = r.length == _pagina;
        _cargando = false;
      });
      if (!agregar && _consulta.length >= 3) {
        unawaited(ref.read(almacenProvider).agregarBusqueda(_consulta));
      }
    } catch (e) {
      if (!mounted || pedido != _pedido) return;
      setState(() {
        _error = e;
        _cargando = false;
      });
    }
  }

  void _usar(String q) {
    _texto.text = q;
    _texto.selection = TextSelection.collapsed(offset: q.length);
    _nuevaBusqueda(q);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(pedidoBusquedaProvider, (_, _) {
      Future<void>.delayed(const Duration(milliseconds: 120), () {
        if (mounted) _foco.requestFocus();
      });
    });
    ref.listen(ubicacionProvider.select((u) => (u.lat, u.lng)), (_, _) {
      if (_consulta.length >= 2 || _categoria != null) _nuevaBusqueda(_consulta);
    });
    ref.listen(ajustesProvider.select((a) => a.radioKm), (_, _) {
      if (_consulta.length >= 2 || _categoria != null) {
        _resultados.clear();
        _buscar();
      }
    });

    final categorias = ref.watch(categoriasProvider).valueOrNull ?? const <Categoria>[];
    final recientes = ref.watch(almacenProvider).busquedasRecientes();
    final activo = _consulta.length >= 2 || (_modo == 'cerca' && _categoria != null);

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 12,
        title: ValueListenableBuilder<TextEditingValue>(
          valueListenable: _texto,
          builder: (_, val, _) => TextField(
            controller: _texto,
            focusNode: _foco,
            textInputAction: TextInputAction.search,
            onChanged: _alEscribir,
            onSubmitted: _nuevaBusqueda,
            decoration: InputDecoration(
              hintText: 'Buscar productos o código EAN',
              prefixIcon: const Icon(Icons.search),
              isDense: true,
              suffixIcon: val.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Borrar',
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        _texto.clear();
                        _nuevaBusqueda('');
                      },
                    ),
            ),
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Escanear código de barras',
            icon: const Icon(Icons.qr_code_scanner),
            onPressed: () => abrirEscaner(context),
          ),
          const BotonMiLista(),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
            child: Segmentado<String>(
              valor: _modo,
              opciones: const {'cerca': 'Cerca (góndola)', 'online': 'Tiendas online'},
              onCambio: _cambiarModo,
            ),
          ),
          if (_modo == 'online')
            Expanded(
              child: !activo
                  ? _Sugerencias(
                      recientes: recientes,
                      onUsar: _usar,
                      onBorrar: () async {
                        await ref.read(almacenProvider).borrarBusquedas();
                        setState(() {});
                      },
                    )
                  : ResultadosOnline(consulta: _consulta),
            ),
          if (_modo == 'cerca') ...[
            const Padding(padding: EdgeInsets.fromLTRB(16, 4, 16, 4), child: BarraUbicacion()),
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                children: [
                  for (final e in ordenesBusqueda.entries)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(e.value),
                        selected: _orden == e.key,
                        onSelected: (_) {
                          setState(() => _orden = e.key);
                          if (activo) {
                            _resultados.clear();
                            _buscar();
                          }
                        },
                      ),
                    ),
                  const SizedBox(width: 6),
                  ActionChip(
                    avatar: const Icon(Icons.category_outlined, size: 18),
                    label: Text(
                      _categoria == null
                          ? 'Categoría'
                          : categorias.where((c) => c.id == _categoria).firstOrNull?.nombre ?? 'Categoría',
                    ),
                    onPressed: () => _elegirCategoria(categorias),
                  ),
                ],
              ),
            ),
            Expanded(
              child: !activo
                  ? _Sugerencias(
                      recientes: recientes,
                      onUsar: _usar,
                      onBorrar: () async {
                        await ref.read(almacenProvider).borrarBusquedas();
                        setState(() {});
                      },
                    )
                  : _cuerpoResultados(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _cuerpoResultados() {
    if (_error != null && _resultados.isEmpty) {
      return EstadoError(error: _error!, onReintentar: _buscar);
    }
    if (_cargando && _resultados.isEmpty) return const CargandoLista();
    if (_resultados.isEmpty) {
      return EstadoVacio(
        icono: Icons.search_off,
        titulo: 'Sin resultados',
        mensaje: 'No encontramos "$_consulta" en los precios oficiales. Probá con menos palabras o con la marca.',
      );
    }
    return ListView.builder(
      controller: _scroll,
      padding: EdgeInsets.only(bottom: 24 + MediaQuery.paddingOf(context).bottom),
      itemCount: _resultados.length + (_hayMas ? 1 : 0),
      itemBuilder: (_, i) {
        if (i >= _resultados.length) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: TarjetaProducto(producto: _resultados[i]),
        );
      },
    );
  }

  Future<void> _elegirCategoria(List<Categoria> categorias) async {
    final elegida = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        builder: (context, scroll) => ListView(
          controller: scroll,
          children: [
            ListTile(
              leading: const Icon(Icons.clear_all),
              title: const Text('Todas las categorías'),
              onTap: () => Navigator.pop(context, -1),
            ),
            for (final c in categorias)
              ListTile(
                leading: Icon(iconoCategoria(c.icono)),
                title: Text(c.nombre),
                selected: c.id == _categoria,
                onTap: () => Navigator.pop(context, c.id),
              ),
          ],
        ),
      ),
    );
    if (elegida == null) return;
    setState(() => _categoria = elegida == -1 ? null : elegida);
    _resultados.clear();
    if (_consulta.length >= 2 || _categoria != null) _buscar();
  }
}

class _Sugerencias extends ConsumerWidget {
  const _Sugerencias({required this.recientes, required this.onUsar, required this.onBorrar});

  final List<String> recientes;
  final ValueChanged<String> onUsar;
  final VoidCallback onBorrar;

  static const _populares = ['Aceite girasol', 'Yerba mate', 'Leche', 'Azúcar', 'Fideos', 'Arroz', 'Café', 'Pañales'];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.watch(apiProvider);
    return ListView(
      padding: EdgeInsets.only(bottom: 24 + MediaQuery.paddingOf(context).bottom),
      children: [
        if (!api.configurado)
          const Padding(
            padding: EdgeInsets.all(16),
            child: EstadoError(error: BackendNoConfigurado()),
          ),
        if (recientes.isNotEmpty) ...[
          TituloSeccion('Búsquedas recientes', accion: 'Borrar', onAccion: onBorrar),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final r in recientes.take(10))
                  ActionChip(avatar: const Icon(Icons.history, size: 18), label: Text(r), onPressed: () => onUsar(r)),
              ],
            ),
          ),
        ],
        const TituloSeccion('Lo más buscado'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [for (final p in _populares) ActionChip(label: Text(p), onPressed: () => onUsar(p))],
          ),
        ),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: OutlinedButton.icon(
            icon: const Icon(Icons.local_offer_outlined),
            label: const Text('Ver todas las ofertas'),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const OfertasScreen())),
          ),
        ),
        const SizedBox(height: 16),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: Text('Tip: también podés escribir el código de barras (EAN) que figura en el envase.'),
        ),
      ],
    );
  }
}
