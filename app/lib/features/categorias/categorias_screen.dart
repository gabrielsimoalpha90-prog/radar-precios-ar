import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models.dart';
import '../../state/providers.dart';
import '../../widgets/comunes.dart';
import '../../widgets/tarjeta_producto.dart';
import '../buscar/buscar_screen.dart';
import '../lista/lista_screen.dart';

const _grupos = {
  'supermercado': 'Supermercado',
  'tecnologia': 'Tecnología y electro',
  'hogar': 'Hogar',
  'otros': 'Otros',
};

class CategoriasScreen extends ConsumerWidget {
  const CategoriasScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cats = ref.watch(categoriasProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Categorías'), actions: const [BotonMiLista()]),
      body: cats.when(
        loading: () => const CargandoLista(),
        error: (e, _) => EstadoError(error: e, onReintentar: () => ref.invalidate(categoriasProvider)),
        data: (lista) => ListView(
          padding: EdgeInsets.only(bottom: 24 + MediaQuery.paddingOf(context).bottom),
          children: [
            for (final g in _grupos.entries)
              if (lista.any((c) => c.grupo == g.key)) ...[
                TituloSeccion(g.value),
                GridView.count(
                  crossAxisCount: 3,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  childAspectRatio: 0.95,
                  children: [
                    for (final c in lista.where((c) => c.grupo == g.key))
                      Card(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(18),
                          onTap: () => Navigator.of(
                            context,
                          ).push(MaterialPageRoute<void>(builder: (_) => CategoriaProductosScreen(categoria: c))),
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                CircleAvatar(
                                  radius: 22,
                                  backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                                  child: Icon(
                                    iconoCategoria(c.icono),
                                    color: Theme.of(context).colorScheme.onPrimaryContainer,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  c.nombre,
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Text(
                'Las categorías se asignan automáticamente según el nombre de cada producto. '
                'Electro y tecnología se completan cuando haya tiendas conectadas.',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Productos de una categoría, con orden y carga por páginas.
class CategoriaProductosScreen extends ConsumerStatefulWidget {
  const CategoriaProductosScreen({super.key, required this.categoria});

  final Categoria categoria;

  @override
  ConsumerState<CategoriaProductosScreen> createState() => _CategoriaProductosScreenState();
}

class _CategoriaProductosScreenState extends ConsumerState<CategoriaProductosScreen> {
  final _scroll = ScrollController();
  final List<ProductoResumen> _items = [];
  String _orden = 'relevancia';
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
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _cargar({bool reiniciar = false}) async {
    final pedido = ++_pedido;
    if (reiniciar) {
      _items.clear();
      _hayMas = true;
    }
    setState(() {
      _cargando = true;
      _error = null;
    });
    final u = ref.read(ubicacionProvider);
    try {
      final r = await ref
          .read(apiProvider)
          .buscarProductos(
            categoriaId: widget.categoria.id,
            lat: u.lat,
            lng: u.lng,
            radioKm: ref.read(ajustesProvider).radioKm,
            orden: _orden == 'cercania' && !u.disponible ? 'relevancia' : _orden,
            offset: _items.length,
          );
      if (!mounted || pedido != _pedido) return;
      setState(() {
        _items.addAll(r);
        _hayMas = r.length == 30;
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.categoria.nombre),
        actions: [
          IconButton(
            tooltip: 'Buscar',
            icon: const Icon(Icons.search),
            onPressed: () {
              Navigator.of(context).popUntil((r) => r.isFirst);
              irABuscar(ref);
            },
          ),
          const BotonMiLista(),
        ],
      ),
      body: Column(
        children: [
          SizedBox(
            height: 50,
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
                        _cargar(reiniciar: true);
                      },
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: _error != null && _items.isEmpty
                ? EstadoError(error: _error!, onReintentar: () => _cargar(reiniciar: true))
                : _items.isEmpty && _cargando
                ? const CargandoLista()
                : _items.isEmpty
                ? const EstadoVacio(
                    icono: Icons.inventory_2_outlined,
                    titulo: 'Sin productos todavía',
                    mensaje: 'No hay precios cargados en esta categoría por ahora.',
                  )
                : RefreshIndicator(
                    onRefresh: () => _cargar(reiniciar: true),
                    child: ListView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.only(bottom: 24),
                      itemCount: _items.length + (_hayMas ? 1 : 0),
                      itemBuilder: (_, i) => i >= _items.length
                          ? const Padding(
                              padding: EdgeInsets.all(16),
                              child: Center(child: CircularProgressIndicator()),
                            )
                          : Padding(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                              child: TarjetaProducto(producto: _items[i]),
                            ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
