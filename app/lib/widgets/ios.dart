import 'dart:ui' show ImageFilter;

import 'package:flutter/cupertino.dart' show CupertinoSlidingSegmentedControl;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';

/// Achica levemente lo que se toca (como los botones de iOS) y da una vibración suave.
class Presionable extends StatefulWidget {
  const Presionable({super.key, required this.child, this.onTap, this.onLongPress, this.escala = 0.96});

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double escala;

  @override
  State<Presionable> createState() => _PresionableState();
}

class _PresionableState extends State<Presionable> {
  bool _abajo = false;

  void _cambiar(bool v) {
    if (widget.onTap == null && widget.onLongPress == null) return;
    if (_abajo != v) setState(() => _abajo = v);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _cambiar(true),
      onTapUp: (_) => _cambiar(false),
      onTapCancel: () => _cambiar(false),
      onTap: widget.onTap == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              widget.onTap!();
            },
      onLongPress: widget.onLongPress,
      child: AnimatedScale(
        scale: _abajo ? widget.escala : 1,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: AnimatedOpacity(
          opacity: _abajo ? 0.85 : 1,
          duration: const Duration(milliseconds: 120),
          child: widget.child,
        ),
      ),
    );
  }
}

/// Tarjeta redondeada con sombra suave (en modo oscuro, borde fino en lugar de sombra).
class TarjetaSuave extends StatelessWidget {
  const TarjetaSuave({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.radio = 20,
    this.color,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radio;
  final Color? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final oscuro = cs.brightness == Brightness.dark;
    final caja = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? cs.surface,
        borderRadius: BorderRadius.circular(radio),
        border: oscuro ? Border.all(color: Colors.white.withValues(alpha: 0.06)) : null,
        boxShadow: oscuro
            ? null
            : [
                BoxShadow(color: Colors.black.withValues(alpha: 0.045), blurRadius: 16, offset: const Offset(0, 3)),
                BoxShadow(color: Colors.black.withValues(alpha: 0.025), blurRadius: 1.5, offset: const Offset(0, 0.5)),
              ],
      ),
      child: child,
    );
    return onTap == null ? caja : Presionable(onTap: onTap, child: caja);
  }
}

/// Fondo de vidrio esmerilado (desenfoca lo que pasa por debajo).
class Vidrio extends StatelessWidget {
  const Vidrio({super.key, required this.child, this.radio = 0, this.borde = true, this.arriba = false});

  final Widget child;
  final double radio;
  final bool borde;

  /// true: la línea fina va abajo (barra superior); false: arriba (barra inferior).
  final bool arriba;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final oscuro = cs.brightness == Brightness.dark;
    final linea = BorderSide(
      color: oscuro ? Colors.white.withValues(alpha: 0.10) : Colors.black.withValues(alpha: 0.08),
      width: 0.5,
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(radio),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: (oscuro ? const Color(0xFF1C1C1E) : const Color(0xFFF9F9FB)).withValues(alpha: oscuro ? 0.72 : 0.78),
            border: borde
                ? Border(top: arriba ? BorderSide.none : linea, bottom: arriba ? linea : BorderSide.none)
                : null,
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Título grande al estilo iOS.
class TituloGrande extends StatelessWidget {
  const TituloGrande(this.texto, {super.key, this.subtitulo, this.accion});

  final String texto;
  final String? subtitulo;
  final Widget? accion;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 12, 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  texto,
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.8,
                    color: cs.onSurface,
                    height: 1.1,
                  ),
                ),
                if (subtitulo != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      subtitulo!,
                      style: TextStyle(fontSize: 14, color: cs.onSurface.withValues(alpha: 0.55)),
                    ),
                  ),
              ],
            ),
          ),
          ?accion,
        ],
      ),
    );
  }
}

/// Control segmentado de iOS.
class Segmentado<T extends Object> extends StatelessWidget {
  const Segmentado({super.key, required this.valor, required this.opciones, required this.onCambio});

  final T valor;
  final Map<T, String> opciones;
  final ValueChanged<T> onCambio;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final oscuro = cs.brightness == Brightness.dark;
    return SizedBox(
      width: double.infinity,
      child: CupertinoSlidingSegmentedControl<T>(
        groupValue: valor,
        backgroundColor: oscuro ? const Color(0xFF1C1C1E) : const Color(0xFFE3E3E8),
        thumbColor: oscuro ? const Color(0xFF3A3A3C) : Colors.white,
        onValueChanged: (v) {
          if (v == null) return;
          HapticFeedback.selectionClick();
          onCambio(v);
        },
        children: {
          for (final e in opciones.entries)
            e.key: Padding(
              padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 6),
              child: Text(
                e.value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: cs.onSurface),
              ),
            ),
        },
      ),
    );
  }
}

/// Aparece con un fundido y un leve desplazamiento (escalonado por posición).
class Aparicion extends StatelessWidget {
  const Aparicion({super.key, required this.child, this.indice = 0});

  final Widget child;
  final int indice;

  @override
  Widget build(BuildContext context) {
    final demora = (indice.clamp(0, 8)) * 40;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 320 + demora),
      curve: Interval(demora / (320 + demora), 1, curve: Curves.easeOutCubic),
      builder: (context, v, hijo) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, (1 - v) * 14), child: hijo),
      ),
      child: child,
    );
  }
}

/// Píldora de color (descuentos, "Mejor precio", cuotas).
class Pildora extends StatelessWidget {
  const Pildora({
    super.key,
    required this.texto,
    required this.color,
    this.icono,
    this.relleno = true,
    this.chica = false,
  });

  final String texto;
  final Color color;
  final IconData? icono;
  final bool relleno;
  final bool chica;

  @override
  Widget build(BuildContext context) {
    final fg = relleno ? Colors.white : color;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: chica ? 6 : 8, vertical: chica ? 2 : 3),
      decoration: BoxDecoration(
        color: relleno ? color : color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icono != null) ...[Icon(icono, size: chica ? 11 : 13, color: fg), const SizedBox(width: 3)],
          Flexible(
            child: Text(
              texto,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontSize: chica ? 10.5 : 11.5,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class BadgeDescuento extends StatelessWidget {
  const BadgeDescuento(this.porcentaje, {super.key, this.chica = false});
  final int porcentaje;
  final bool chica;

  @override
  Widget build(BuildContext context) => Pildora(texto: '-$porcentaje%', color: RadarColors.rojo, chica: chica);
}

class BadgeMejorPrecio extends StatelessWidget {
  const BadgeMejorPrecio({super.key, this.chica = false});
  final bool chica;

  @override
  Widget build(BuildContext context) =>
      Pildora(texto: 'Mejor precio', color: RadarColors.verde, icono: Icons.verified_rounded, chica: chica);
}

class BadgeCuotas extends StatelessWidget {
  const BadgeCuotas(this.cuotas, {super.key, this.chica = false});
  final int cuotas;
  final bool chica;

  @override
  Widget build(BuildContext context) => Pildora(
    texto: '$cuotas cuotas sin interés',
    color: Theme.of(context).colorScheme.primary,
    icono: Icons.credit_card_rounded,
    relleno: false,
    chica: chica,
  );
}

/// Medios de pago en chips chicos.
class ChipsMedios extends StatelessWidget {
  const ChipsMedios(this.medios, {super.key, this.maximo = 5});

  final List<String> medios;
  final int maximo;

  @override
  Widget build(BuildContext context) {
    if (medios.isEmpty) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    final visibles = medios.take(maximo).toList();
    final resto = medios.length - visibles.length;
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        for (final m in visibles)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: cs.onSurface.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              m,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: cs.onSurface.withValues(alpha: 0.75),
              ),
            ),
          ),
        if (resto > 0)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
            child: Text('+$resto', style: TextStyle(fontSize: 10.5, color: cs.onSurface.withValues(alpha: 0.5))),
          ),
      ],
    );
  }
}
