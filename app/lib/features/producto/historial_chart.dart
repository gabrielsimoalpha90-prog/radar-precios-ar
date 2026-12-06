import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formato.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/providers.dart';
import '../../widgets/comunes.dart';

final historialProvider = FutureProvider.autoDispose.family<List<PuntoHistorial>, (int, String, int)>(
  (ref, k) => ref.watch(apiProvider).historial(k.$1, ambito: k.$2, dias: k.$3),
);

/// Gráfico del precio mínimo y la mediana en el tiempo.
class HistorialChart extends ConsumerStatefulWidget {
  const HistorialChart({super.key, required this.productoId});

  final int productoId;

  @override
  ConsumerState<HistorialChart> createState() => _HistorialChartState();
}

class _HistorialChartState extends ConsumerState<HistorialChart> {
  int _dias = 90;
  String _ambito = 'AR';

  static const _rangos = {30: '30 días', 90: '3 meses', 180: '6 meses', 365: '1 año'};

  @override
  Widget build(BuildContext context) {
    final provincias = ref.watch(estadoDatosProvider).valueOrNull?.provinciasDetalle ?? const <String>[];
    final datos = ref.watch(historialProvider((widget.productoId, _ambito, _dias)));
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final e in _rangos.entries)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(e.value),
                    selected: _dias == e.key,
                    onSelected: (_) => setState(() => _dias = e.key),
                  ),
                ),
              if (provincias.isNotEmpty) ...[
                const SizedBox(width: 6),
                ChoiceChip(
                  label: const Text('País'),
                  selected: _ambito == 'AR',
                  onSelected: (_) => setState(() => _ambito = 'AR'),
                ),
                for (final p in provincias)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: ChoiceChip(
                      label: Text(nombreProvincia(p)),
                      selected: _ambito == p,
                      onSelected: (_) => setState(() => _ambito = p),
                    ),
                  ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        datos.when(
          loading: () => const SizedBox(height: 180, child: Center(child: CircularProgressIndicator())),
          error: (e, _) => EstadoError(
            error: e,
            onReintentar: () => ref.invalidate(historialProvider((widget.productoId, _ambito, _dias))),
          ),
          data: (puntos) {
            if (puntos.length < 2) {
              return Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cs.surfaceContainer,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  puntos.isEmpty
                      ? 'Todavía no hay historial para este producto. Se arma día a día con cada actualización de precios.'
                      : 'Hay un solo registro (${Formato.fecha(puntos.first.fecha)}: mínimo ${Formato.pesos(puntos.first.precioMin)}). '
                          'El gráfico aparece cuando haya al menos dos días.',
                  style: t.bodyMedium,
                ),
              );
            }
            return _Grafico(puntos: puntos);
          },
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            _Leyenda(color: RadarColors.ahorro, texto: 'Mínimo'),
            const SizedBox(width: 16),
            _Leyenda(color: cs.primary, texto: 'Mediana'),
          ],
        ),
      ],
    );
  }
}

class _Leyenda extends StatelessWidget {
  const _Leyenda({required this.color, required this.texto});

  final Color color;
  final String texto;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 14, height: 4, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
          const SizedBox(width: 6),
          Text(texto, style: Theme.of(context).textTheme.bodySmall),
        ],
      );
}

class _Grafico extends StatelessWidget {
  const _Grafico({required this.puntos});

  final List<PuntoHistorial> puntos;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ordenados = [...puntos]..sort((a, b) => a.fecha.compareTo(b.fecha));
    final inicio = ordenados.first.fecha;
    double x(DateTime d) => d.difference(inicio).inHours / 24.0;
    final minimos = [for (final p in ordenados) FlSpot(x(p.fecha), p.precioMin / 100)];
    final medianas = [for (final p in ordenados) FlSpot(x(p.fecha), p.precioMediana / 100)];
    final valores = [...minimos.map((s) => s.y), ...medianas.map((s) => s.y)];
    var minY = valores.reduce((a, b) => a < b ? a : b);
    var maxY = valores.reduce((a, b) => a > b ? a : b);
    final margen = ((maxY - minY) * 0.15).clamp(1.0, double.infinity);
    minY = (minY - margen).clamp(0, double.infinity).toDouble();
    maxY = maxY + margen;
    final maxX = minimos.last.x <= 0 ? 1.0 : minimos.last.x;

    LineChartBarData serie(List<FlSpot> spots, Color color, {bool area = false}) => LineChartBarData(
          spots: spots,
          isCurved: false,
          color: color,
          barWidth: 2.5,
          dotData: FlDotData(show: spots.length < 12),
          belowBarData: BarAreaData(show: area, color: color.withValues(alpha: 0.10)),
        );

    return SizedBox(
      height: 200,
      child: LineChart(
        LineChartData(
          minX: 0,
          maxX: maxX,
          minY: minY,
          maxY: maxY,
          gridData: FlGridData(
            drawVerticalLine: false,
            getDrawingHorizontalLine: (_) => FlLine(color: cs.outlineVariant.withValues(alpha: 0.5), strokeWidth: 1),
          ),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 64,
                getTitlesWidget: (v, meta) => SideTitleWidget(
                  meta: meta,
                  child: Text(Formato.pesos((v * 100).round()), style: const TextStyle(fontSize: 10)),
                ),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 26,
                interval: (maxX / 3).clamp(1, 365).toDouble(),
                getTitlesWidget: (v, meta) => SideTitleWidget(
                  meta: meta,
                  child: Text(
                    Formato.fechaCorta(inicio.add(Duration(hours: (v * 24).round()))),
                    style: const TextStyle(fontSize: 10),
                  ),
                ),
              ),
            ),
          ),
          lineTouchData: LineTouchData(
            touchTooltipData: LineTouchTooltipData(
              getTooltipColor: (_) => cs.inverseSurface,
              getTooltipItems: (items) => [
                for (final it in items)
                  LineTooltipItem(
                    '${it.barIndex == 0 ? 'Mín.' : 'Mediana'} ${Formato.pesos((it.y * 100).round())}\n'
                    '${Formato.fechaCorta(inicio.add(Duration(hours: (it.x * 24).round())))}',
                    TextStyle(color: cs.onInverseSurface, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
              ],
            ),
          ),
          lineBarsData: [
            serie(minimos, RadarColors.ahorro, area: true),
            serie(medianas, cs.primary),
          ],
        ),
      ),
    );
  }
}

/// Nombre de provincia a partir del código ISO usado por SEPA (AR-X → Córdoba).
String nombreProvincia(String codigo) => const {
      'AR-C': 'CABA',
      'AR-B': 'Buenos Aires',
      'AR-K': 'Catamarca',
      'AR-H': 'Chaco',
      'AR-U': 'Chubut',
      'AR-X': 'Córdoba',
      'AR-W': 'Corrientes',
      'AR-E': 'Entre Ríos',
      'AR-P': 'Formosa',
      'AR-Y': 'Jujuy',
      'AR-L': 'La Pampa',
      'AR-F': 'La Rioja',
      'AR-M': 'Mendoza',
      'AR-N': 'Misiones',
      'AR-Q': 'Neuquén',
      'AR-R': 'Río Negro',
      'AR-A': 'Salta',
      'AR-J': 'San Juan',
      'AR-D': 'San Luis',
      'AR-Z': 'Santa Cruz',
      'AR-S': 'Santa Fe',
      'AR-G': 'Santiago del Estero',
      'AR-V': 'Tierra del Fuego',
      'AR-T': 'Tucumán',
    }[codigo] ??
    codigo;
