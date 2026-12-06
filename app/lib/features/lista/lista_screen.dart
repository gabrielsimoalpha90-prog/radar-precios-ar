import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/formato.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../services/monetizacion.dart';
import '../../state/providers.dart';
import '../../widgets/comunes.dart';
import '../../widgets/tarjeta_producto.dart';
import '../buscar/buscar_screen.dart';

void abrirLista(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ListaScreen()));

/// Botón de la barra superior con la cantidad de productos en la lista activa.
class BotonMiLista extends ConsumerWidget {
  const BotonMiLista({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n = ref.watch(listasProvider.select((l) => l.activa.items.length));
    return IconButton(
      tooltip: 'Mi lista',
      onPressed: () => abrirLista(context),
      icon: Badge(isLabelVisible: n > 0, label: Text('$n'), child: const Icon(Icons.shopping_basket_outlined)),
    );
  }
}

class ListaScreen extends ConsumerStatefulWidget {
  const ListaScreen({super.key});

  @override
  ConsumerState<ListaScreen> createState() => _ListaScreenState();
}

class _ListaScreenState extends ConsumerState<ListaScreen> {
  ResultadoCanasta? _resultado;
  bool _comparando = false;
  Object? _error;

  Future<void> _comparar() async {
    final lista = ref.read(listasProvider).activa;
    final u = ref.read(ubicacionProvider);
    final ajustes = ref.read(ajustesProvider);
    setState(() {
      _comparando = true;
      _error = null;
    });
    try {
      final r = await ref
          .read(apiProvider)
          .compararCanasta(
            items: lista.items,
            lat: u.lat,
            lng: u.lng,
            radioKm: ajustes.radioKm,
            condicionales: ajustes.incluirCondicionales,
          );
      if (mounted) setState(() => _resultado = r);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _comparando = false);
    }
  }

  Future<String?> _pedirNombre(String titulo, {String inicial = ''}) {
    final c = TextEditingController(text: inicial);
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(titulo),
        content: TextField(
          controller: c,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Nombre'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(context, c.text), child: const Text('Guardar')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final estado = ref.watch(listasProvider);
    final lista = estado.activa;
    final ctrl = ref.read(listasProvider.notifier);
    final u = ref.watch(ubicacionProvider);
    final ajustes = ref.watch(ajustesProvider);
    ref.listen(listasProvider.select((l) => (l.activaId, l.activa.items.length, l.activa.unidades)), (_, _) {
      if (_resultado != null) setState(() => _resultado = null);
    });

    return Scaffold(
      appBar: AppBar(
        title: PopupMenuButton<String>(
          tooltip: 'Cambiar de lista',
          onSelected: (id) => ctrl.activar(id),
          itemBuilder: (_) => [
            for (final l in estado.listas) PopupMenuItem(value: l.id, child: Text('${l.nombre} (${l.items.length})')),
          ],
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(child: Text(lista.nombre, overflow: TextOverflow.ellipsis)),
              const Icon(Icons.arrow_drop_down),
            ],
          ),
        ),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) async {
              switch (v) {
                case 'nueva':
                  final n = await _pedirNombre('Nueva lista');
                  if (n != null) await ctrl.crear(n);
                case 'renombrar':
                  final n = await _pedirNombre('Renombrar lista', inicial: lista.nombre);
                  if (n != null && n.trim().isNotEmpty) await ctrl.renombrar(n);
                case 'vaciar':
                  await ctrl.vaciar();
                case 'borrar':
                  await ctrl.borrarActiva();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'nueva', child: Text('Nueva lista')),
              PopupMenuItem(value: 'renombrar', child: Text('Renombrar')),
              PopupMenuItem(value: 'vaciar', child: Text('Vaciar')),
              PopupMenuItem(value: 'borrar', child: Text('Borrar esta lista')),
            ],
          ),
        ],
      ),
      bottomNavigationBar: lista.items.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton.icon(
                  onPressed: _comparando ? null : _comparar,
                  icon: _comparando
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.compare_arrows),
                  label: Text(u.disponible ? 'Comparar dónde conviene (${ajustes.radioKm} km)' : 'Comparar por cadena'),
                ),
              ),
            ),
      body: lista.items.isEmpty
          ? EstadoVacio(
              icono: Icons.shopping_basket_outlined,
              titulo: 'Tu lista está vacía',
              mensaje: 'Agregá productos desde el buscador y compará en qué comercio te conviene comprar todo junto.',
              accion: 'Buscar productos',
              onAccion: () {
                Navigator.of(context).popUntil((r) => r.isFirst);
                irABuscar(ref);
              },
            )
          : ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                const Padding(padding: EdgeInsets.fromLTRB(16, 8, 16, 0), child: BarraUbicacion()),
                SwitchListTile(
                  value: ajustes.incluirCondicionales,
                  onChanged: (v) => ref.read(ajustesProvider.notifier).cambiarCondicionales(v),
                  title: const Text('Incluir promos con medio de pago'),
                  subtitle: const Text('Tarjetas, billeteras o programas de cada comercio'),
                ),
                TituloSeccion('${lista.items.length} productos · ${lista.unidades} unidades'),
                for (final i in lista.items) _FilaItem(item: i),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: EstadoError(error: _error!, onReintentar: _comparar),
                  ),
                if (_resultado != null) _Resultado(resultado: _resultado!, lista: lista),
              ],
            ),
    );
  }
}

class _FilaItem extends ConsumerWidget {
  const _FilaItem({required this.item});

  final ItemLista item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = item.producto;
    final ctrl = ref.read(listasProvider.notifier);
    final t = Theme.of(context).textTheme;
    return Dismissible(
      key: ValueKey('item-${p.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        color: RadarColors.alerta,
        child: const Icon(Icons.delete_outline, color: Colors.white),
      ),
      onDismissed: (_) => ctrl.quitar(p.id),
      child: ListTile(
        onTap: () => abrirProducto(context, p),
        leading: ImagenProducto(url: p.imagenUrl, tamano: 44),
        title: Text(p.nombre, maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          [
            if (p.subtitulo.isNotEmpty) p.subtitulo,
            if (p.precioMin != null) 'desde ${Formato.pesos(p.precioMin)}',
          ].join(' · '),
          style: t.bodySmall,
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'Menos',
              icon: const Icon(Icons.remove_circle_outline),
              onPressed: () => ctrl.cambiarCantidad(p.id, item.cantidad - 1),
            ),
            Text('${item.cantidad}', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'Más',
              icon: const Icon(Icons.add_circle_outline),
              onPressed: () => ctrl.cambiarCantidad(p.id, item.cantidad + 1),
            ),
          ],
        ),
      ),
    );
  }
}

class _Resultado extends StatelessWidget {
  const _Resultado({required this.resultado, required this.lista});

  final ResultadoCanasta resultado;
  final ListaCompras lista;

  @override
  Widget build(BuildContext context) {
    final r = resultado;
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final nombres = {for (final i in lista.items) i.producto.id: i.producto.nombre};
    if (r.resultados.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: EstadoVacio(
          icono: Icons.store_mall_directory_outlined,
          titulo: 'Sin comercios para comparar',
          mensaje: 'No encontramos precios de estos productos en la zona. Probá con un radio más grande.',
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const TituloSeccion('Dónde te conviene comprar'),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: BorderRadius.circular(18)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Con precio: ${r.itemsConPrecio} de ${r.items} productos', style: t.bodyMedium),
              if (r.totalMinCompleta != null)
                Text(
                  'Compra completa: de ${Formato.pesos(r.totalMinCompleta)} a ${Formato.pesos(r.totalMaxCompleta)}',
                  style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
              if (r.ahorroPotencial != null && r.ahorroPotencial! > 0)
                Text(
                  'Elegir bien te ahorra hasta ${Formato.pesos(r.ahorroPotencial)}',
                  style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800, color: RadarColors.ahorro),
                ),
              if (r.mejorCombinacionTotal != null)
                Text(
                  'Comprando cada producto donde está más barato: ${Formato.pesos(r.mejorCombinacionTotal)}',
                  style: t.bodySmall,
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        for (final (i, l) in r.resultados.indexed)
          Card(
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: ExpansionTile(
              shape: const Border(),
              leading: CircleAvatar(
                backgroundColor: i == 0 && l.completa ? RadarColors.lime : cs.surfaceContainerHighest,
                foregroundColor: RadarColors.navy,
                child: Text('${i + 1}', style: const TextStyle(fontWeight: FontWeight.w800)),
              ),
              title: Text(l.comercio, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(
                [
                  if (!l.estimado) l.sucursal ?? l.direccion,
                  if (l.distanciaKm != null) Formato.distancia(l.distanciaKm),
                  l.completa ? 'Tiene todo' : 'Tiene ${l.encontrados} de ${r.items}',
                  if (l.estimado) 'precio de referencia de la cadena',
                ].whereType<String>().join(' · '),
              ),
              trailing: Text(
                Formato.pesos(l.total),
                style: t.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: i == 0 ? RadarColors.ahorro : null,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              children: [
                for (final d in l.detalle)
                  ListTile(
                    dense: true,
                    title: Text(nombres[d.productoId] ?? 'Producto', maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: d.leyenda == null
                        ? null
                        : Text(leyendaCorta(d.leyenda!), maxLines: 2, overflow: TextOverflow.ellipsis),
                    trailing: Text(
                      '${d.cantidad} × ${Formato.pesos(d.precioPromo ?? d.precioLista)}\n${Formato.pesos(d.total)}',
                      textAlign: TextAlign.end,
                    ),
                  ),
                if (l.faltantes.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: Text(
                      'Sin precio acá: ${l.faltantes.map((id) => nombres[id] ?? '#$id').join(', ')}',
                      style: t.bodySmall?.copyWith(color: RadarColors.alerta),
                    ),
                  ),
                if (l.lat != null && l.lng != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.directions),
                        label: const Text('Cómo llegar'),
                        onPressed: () =>
                            launchUrl(EnlacesCompra.comoLlegar(l.lat!, l.lng!), mode: LaunchMode.externalApplication),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        const Padding(padding: EdgeInsets.fromLTRB(16, 12, 16, 0), child: FuenteFecha()),
      ],
    );
  }
}
