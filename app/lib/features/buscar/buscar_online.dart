import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formato.dart';
import '../../core/theme.dart';
import '../../data/tiendas.dart';
import '../../state/providers.dart';
import '../../widgets/comunes.dart';
import '../../widgets/ios.dart';
import '../gangas/gangas_screen.dart';

/// Resultados de las tiendas online para una búsqueda: aparecen a medida que cada tienda responde.
class ResultadosOnline extends ConsumerStatefulWidget {
  const ResultadosOnline({super.key, required this.consulta});

  final String consulta;

  @override
  ConsumerState<ResultadosOnline> createState() => _ResultadosOnlineState();
}

class _ResultadosOnlineState extends ConsumerState<ResultadosOnline> {
  StreamSubscription<ProgresoTiendas>? _sub;
  ProgresoTiendas? _progreso;
  Rubro? _rubro;
  bool _soloCuotas = false;
  OrdenTiendas _orden = OrdenTiendas.precio;
  Map<String, String> _fotosEan = const {};
  bool _verFallidas = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _buscar());
  }

  @override
  void didUpdateWidget(covariant ResultadosOnline old) {
    super.didUpdateWidget(old);
    if (old.consulta != widget.consulta) _buscar();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _buscar() async {
    await _sub?.cancel();
    final q = widget.consulta.trim();
    setState(() {
      _progreso = null;
      _fotosEan = const {};
    });
    if (q.length < 3) return;
    final tiendas = await ref.read(tiendasActivasProvider.future);
    if (!mounted || q != widget.consulta.trim()) return;
    _sub = ref.read(conectorTiendasProvider).buscarEnTodas(tiendas, q).listen((p) {
      if (!mounted) return;
      setState(() => _progreso = p);
      if (p.terminado) _completarFotos(p.resultados);
    });
  }

  /// Fotos de respaldo por código de barras (Precios Claros u otra tienda) para los que no trajeron foto.
  Future<void> _completarFotos(List<OfertaTienda> resultados) async {
    final sinFoto = <String>{};
    final porEan = <String, bool>{};
    for (final o in resultados) {
      if (o.ean == null) continue;
      porEan[o.ean!] = (porEan[o.ean!] ?? false) || o.imagenUrl != null;
    }
    porEan.forEach((ean, tiene) {
      if (!tiene) sinFoto.add(ean);
    });
    final api = ref.read(apiProvider);
    if (sinFoto.isEmpty || !api.configurado) return;
    try {
      final fotos = await api.fotosPorEan(sinFoto.toList());
      if (mounted && fotos.isNotEmpty) setState(() => _fotosEan = fotos);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final q = widget.consulta.trim();
    if (q.length < 3) {
      return const EstadoVacio(
        icono: Icons.storefront_outlined,
        titulo: 'Buscá en las tiendas online',
        mensaje:
            'Escribí al menos 3 letras. Buscamos en supermercados, farmacias, perfumerías, '
            'tiendas de tecnología, hogar y ropa a la vez.',
      );
    }
    final p = _progreso;
    final grupos = p == null
        ? const <GrupoOfertas>[]
        : agruparOfertas(p.resultados, orden: _orden, rubro: _rubro, soloCuotasODescuento: _soloCuotas);
    GrupoOfertas? masBarato;
    for (final g in grupos) {
      if (masBarato == null || g.mejor.precio < masBarato.mejor.precio) masBarato = g;
    }
    final tiendasPorId = {for (final t in ref.watch(tiendasProvider).valueOrNull ?? tiendasIniciales) t.id: t};

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(child: _filtros(cs)),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 2, 20, 6),
            child: Row(
              children: [
                if (p == null || !p.terminado)
                  const Padding(
                    padding: EdgeInsets.only(right: 8),
                    child: SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                  ),
                Expanded(
                  child: Text(
                    p == null
                        ? 'Buscando en las tiendas…'
                        : p.terminado
                        ? '${grupos.length} productos en ${p.total - p.fallidas.length} tiendas'
                        : 'Respondieron ${p.total - p.pendientes.length} de ${p.total} tiendas…',
                    style: TextStyle(fontSize: 12.5, color: cs.onSurface.withValues(alpha: 0.6)),
                  ),
                ),
                if (p != null && p.fallidas.isNotEmpty)
                  GestureDetector(
                    onTap: () => setState(() => _verFallidas = !_verFallidas),
                    child: Text(
                      '${p.fallidas.length} sin respuesta',
                      style: TextStyle(fontSize: 12.5, color: cs.primary, fontWeight: FontWeight.w600),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (_verFallidas && p != null && p.fallidas.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                p.fallidas.entries.map((e) => '${tiendasPorId[e.key]?.nombre ?? e.key}: ${e.value}').join(' · '),
                style: TextStyle(fontSize: 12, color: cs.onSurface.withValues(alpha: 0.55)),
              ),
            ),
          ),
        if (masBarato != null && _orden != OrdenTiendas.precio)
          SliverToBoxAdapter(
            child: _MasBarato(grupo: masBarato, fotosEan: _fotosEan),
          ),
        if (p != null && p.terminado && grupos.isEmpty)
          SliverToBoxAdapter(
            child: EstadoVacio(
              icono: Icons.search_off,
              titulo: 'Sin resultados en las tiendas',
              mensaje: _soloCuotas || _rubro != null
                  ? 'Probá sacando los filtros.'
                  : 'Ninguna tienda encontró "$q". Probá con menos palabras o con la marca.',
            ),
          ),
        SliverList.builder(
          itemCount: grupos.length,
          itemBuilder: (_, i) => Aparicion(
            indice: i,
            child: TarjetaGrupoOfertas(
              grupo: grupos[i],
              destacado: i == 0 && _orden == OrdenTiendas.precio,
              fotosEan: _fotosEan,
            ),
          ),
        ),
        SliverToBoxAdapter(child: SizedBox(height: 32 + MediaQuery.paddingOf(context).bottom)),
      ],
    );
  }

  Widget _filtros(ColorScheme cs) {
    Widget chip(String texto, bool sel, VoidCallback onTap, {IconData? icono}) => Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Presionable(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: sel ? cs.primary : cs.surface, borderRadius: BorderRadius.circular(999)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icono != null) ...[
                Icon(icono, size: 15, color: sel ? Colors.white : cs.onSurface.withValues(alpha: 0.7)),
                const SizedBox(width: 4),
              ],
              Text(
                texto,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: sel ? Colors.white : cs.onSurface),
              ),
            ],
          ),
        ),
      ),
    );
    return Column(
      children: [
        SizedBox(
          height: 36,
          child: ListView(
            key: const ValueKey('filtros-rubro'),
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              chip('Todas', _rubro == null, () => setState(() => _rubro = null)),
              for (final r in Rubro.values)
                chip(
                  r.nombre,
                  _rubro == r,
                  () => setState(() => _rubro = _rubro == r ? null : r),
                  icono: iconoRubro(r.id),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 36,
          child: ListView(
            key: const ValueKey('filtros-orden'),
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              chip(
                'Cuotas sin interés o descuento',
                _soloCuotas,
                () => setState(() => _soloCuotas = !_soloCuotas),
                icono: Icons.credit_card,
              ),
              const SizedBox(width: 4),
              chip('Menor precio', _orden == OrdenTiendas.precio, () => setState(() => _orden = OrdenTiendas.precio)),
              chip(
                'Mejor financiación',
                _orden == OrdenTiendas.financiacion,
                () => setState(() => _orden = OrdenTiendas.financiacion),
              ),
              chip('Tienda', _orden == OrdenTiendas.tienda, () => setState(() => _orden = OrdenTiendas.tienda)),
            ],
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

/// El más barato de todos los resultados (cuando la lista está ordenada por otro criterio).
class _MasBarato extends StatelessWidget {
  const _MasBarato({required this.grupo, required this.fotosEan});

  final GrupoOfertas grupo;
  final Map<String, String> fotosEan;

  @override
  Widget build(BuildContext context) {
    final o = grupo.mejor;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: TarjetaSuave(
        color: RadarColors.verde.withValues(alpha: 0.10),
        onTap: () => abrirEnlace(context, Uri.parse(o.url)),
        padding: const EdgeInsets.all(10),
        child: Row(
          children: [
            ImagenProducto(
              url: o.imagenUrl,
              respaldos: [...grupo.fotos, if (o.ean != null && fotosEan[o.ean] != null) fotosEan[o.ean]!],
              ean: o.ean,
              tamano: 44,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'El más barato de la búsqueda',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: RadarColors.verde),
                  ),
                  Text(
                    o.nombre,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(Formato.pesos(o.precio), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                Text(o.tienda.nombre, style: const TextStyle(fontSize: 11.5)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Un producto con su mejor precio y, si está en varias tiendas, la comparación entre ellas.
class TarjetaGrupoOfertas extends ConsumerStatefulWidget {
  const TarjetaGrupoOfertas({super.key, required this.grupo, this.destacado = false, this.fotosEan = const {}});

  final GrupoOfertas grupo;
  final bool destacado;
  final Map<String, String> fotosEan;

  @override
  ConsumerState<TarjetaGrupoOfertas> createState() => _TarjetaGrupoOfertasState();
}

class _TarjetaGrupoOfertasState extends ConsumerState<TarjetaGrupoOfertas> {
  bool _abierto = false;

  @override
  Widget build(BuildContext context) {
    final g = widget.grupo;
    final o = g.mejor;
    final cs = Theme.of(context).colorScheme;
    final fav = ref.watch(favoritosOnlineProvider.select((f) => f.any((x) => x.clave == o.clave)));
    final otras = g.ofertas.skip(1).toList();
    final respaldoEan = o.ean == null ? null : widget.fotosEan[o.ean];
    final mejorPrecio = widget.destacado || (g.tiendas > 1 && g.ahorro > 0);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: TarjetaSuave(
        padding: const EdgeInsets.all(12),
        onTap: () => abrirEnlace(context, Uri.parse(o.url)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ImagenProducto(
                  url: o.imagenUrl,
                  respaldos: [...g.fotos, ?respaldoEan],
                  ean: o.ean,
                  tamano: 86,
                  icono: iconoRubro(o.tienda.rubros.isEmpty ? null : o.tienda.rubros.first.id),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        children: [
                          if (mejorPrecio) const BadgeMejorPrecio(chica: true),
                          if (o.descuentoTienda != null) BadgeDescuento(o.descuentoTienda!, chica: true),
                          if (o.conCuotasSinInteres) BadgeCuotas(o.cuotasSinInteres!, chica: true),
                        ],
                      ),
                      if (mejorPrecio || o.descuentoTienda != null || o.conCuotasSinInteres) const SizedBox(height: 5),
                      Text(
                        o.nombre,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, height: 1.2),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        g.tiendas < 2
                            ? o.tienda.nombre
                            : g.ahorro > 0
                            ? '${o.tienda.nombre} · el más barato de ${g.tiendas} tiendas'
                            : '${o.tienda.nombre} · mismo precio en ${g.tiendas} tiendas',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.5, color: cs.onSurface.withValues(alpha: 0.55)),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.end,
                        spacing: 8,
                        children: [
                          Text(
                            Formato.pesos(o.precio),
                            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: -0.4),
                          ),
                          if (o.precioLista != null)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 2),
                              child: Text(
                                Formato.pesos(o.precioLista),
                                style: TextStyle(
                                  fontSize: 13,
                                  color: cs.onSurface.withValues(alpha: 0.45),
                                  decoration: TextDecoration.lineThrough,
                                ),
                              ),
                            ),
                        ],
                      ),
                      if (o.conCuotasSinInteres && o.tarjetasCuotas.isNotEmpty)
                        Text(
                          '${o.cuotasSinInteres} cuotas de ${Formato.pesos((o.precio / o.cuotasSinInteres!).round())} con '
                          '${o.tarjetasCuotas.take(3).join(', ')}',
                          style: TextStyle(fontSize: 12, color: cs.onSurface.withValues(alpha: 0.7)),
                        ),
                      if (o.descuentos.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Text(
                            o.descuentos.join(' · '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: RadarColors.advertencia,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      if (o.medios.isNotEmpty) ...[const SizedBox(height: 6), ChipsMedios(o.medios)],
                    ],
                  ),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
                      onPressed: () => abrirEnlace(context, Uri.parse(o.url)),
                      icon: const Icon(Icons.open_in_new, size: 16),
                      label: Text('Ver en ${o.tienda.nombre}', maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                ),
                if (otras.isNotEmpty)
                  TextButton(
                    style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                    onPressed: () => setState(() => _abierto = !_abierto),
                    child: Text(_abierto ? 'Ocultar' : 'Otras ${otras.length}'),
                  ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: fav ? 'Quitar de favoritos' : 'Guardar y avisarme si baja',
                  icon: Icon(
                    fav ? Icons.favorite : Icons.favorite_border,
                    color: fav ? RadarColors.rojo : null,
                    size: 21,
                  ),
                  onPressed: () async {
                    await ref.read(favoritosOnlineProvider.notifier).alternar(FavoritoOnline.desde(o));
                    if (!fav && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Guardado. Te avisamos al abrir la app si baja de precio.')),
                      );
                    }
                  },
                ),
              ],
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: !_abierto
                  ? const SizedBox(width: double.infinity)
                  : Column(
                      children: [
                        for (final x in otras)
                          InkWell(
                            onTap: () => abrirEnlace(context, Uri.parse(x.url)),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 7),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(x.tienda.nombre, style: const TextStyle(fontWeight: FontWeight.w500)),
                                  ),
                                  if (x.conCuotasSinInteres)
                                    Padding(
                                      padding: const EdgeInsets.only(right: 8),
                                      child: Text(
                                        '${x.cuotasSinInteres} cuotas s/i',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: cs.primary,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  Text(Formato.pesos(x.precio), style: const TextStyle(fontWeight: FontWeight.w700)),
                                  Padding(
                                    padding: const EdgeInsets.only(left: 6),
                                    child: x.precio > o.precio
                                        ? Text(
                                            '+${Formato.pesos(x.precio - o.precio)}',
                                            style: const TextStyle(fontSize: 11.5, color: RadarColors.rojo),
                                          )
                                        : Text(
                                            'igual',
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              color: cs.onSurface.withValues(alpha: 0.5),
                                            ),
                                          ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
