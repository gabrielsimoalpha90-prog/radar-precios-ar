import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/ean.dart';
import '../../core/theme.dart';
import '../../data/api.dart';
import '../../state/providers.dart';
import '../producto/producto_screen.dart';

void abrirEscaner(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const EscanerScreen()));

/// Lee el código de barras (EAN) con la cámara y abre el producto.
class EscanerScreen extends ConsumerStatefulWidget {
  const EscanerScreen({super.key});

  @override
  ConsumerState<EscanerScreen> createState() => _EscanerScreenState();
}

class _EscanerScreenState extends ConsumerState<EscanerScreen> {
  final _camara = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
    formats: const [BarcodeFormat.ean13, BarcodeFormat.ean8, BarcodeFormat.upcA, BarcodeFormat.upcE],
  );
  bool _buscando = false;
  String? _mensaje;

  @override
  void dispose() {
    _camara.dispose();
    super.dispose();
  }

  Future<void> _procesar(String crudo) async {
    if (_buscando) return;
    final codigo = Ean.normalizar(crudo);
    if (!Ean.valido(codigo)) {
      setState(() => _mensaje = 'El código $crudo no parece un EAN válido. Probá de nuevo.');
      return;
    }
    setState(() {
      _buscando = true;
      _mensaje = null;
    });
    try {
      final p = await ref.read(apiProvider).productoPorEan(codigo);
      if (!mounted) return;
      if (p == null) {
        setState(
          () => _mensaje =
              'El código $codigo no figura en los precios oficiales (SEPA). '
              'Puede ser un producto que no venden las cadenas informantes.',
        );
      } else {
        await _camara.stop();
        if (!mounted) return;
        await Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => ProductoScreen(productoId: p.id, inicial: p),
          ),
        );
        return;
      }
    } catch (e) {
      if (mounted) setState(() => _mensaje = mensajeError(e));
    }
    if (mounted) setState(() => _buscando = false);
  }

  Future<void> _manual() async {
    final c = TextEditingController();
    final codigo = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Escribir el código'),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Código de barras (EAN)', hintText: '7790000000000'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(context, c.text), child: const Text('Buscar')),
        ],
      ),
    );
    if (codigo != null && codigo.trim().isNotEmpty) await _procesar(codigo.trim());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Escanear producto'),
        actions: [
          IconButton(
            tooltip: 'Linterna',
            icon: ValueListenableBuilder(
              valueListenable: _camara,
              builder: (_, estado, _) => Icon(estado.torchState == TorchState.on ? Icons.flash_on : Icons.flash_off),
            ),
            onPressed: () => _camara.toggleTorch(),
          ),
          IconButton(tooltip: 'Escribir el código', icon: const Icon(Icons.keyboard), onPressed: _manual),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: _camara,
            onDetect: (captura) {
              final valor = captura.barcodes.map((b) => b.rawValue).whereType<String>().firstOrNull;
              if (valor != null) _procesar(valor);
            },
            errorBuilder: (context, error) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  error.errorCode == MobileScannerErrorCode.permissionDenied
                      ? 'Para escanear, habilitá el permiso de cámara en los ajustes del teléfono.'
                      : 'No se pudo abrir la cámara. Podés escribir el código con el botón del teclado.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            ),
          ),
          IgnorePointer(
            child: Center(
              child: Container(
                width: 280,
                height: 160,
                decoration: BoxDecoration(
                  border: Border.all(color: RadarColors.lime, width: 3),
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 32,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  if (_buscando) ...[
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Text(
                      _mensaje ?? (_buscando ? 'Buscando el producto…' : 'Apuntá al código de barras del envase.'),
                      style: const TextStyle(color: Colors.white),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
