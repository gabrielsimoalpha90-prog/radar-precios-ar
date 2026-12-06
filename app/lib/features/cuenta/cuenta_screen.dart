import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../tiendas/tiendas_screen.dart';

import '../../core/env.dart';
import '../../core/formato.dart';
import '../../core/theme.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../../state/providers.dart';
import '../../widgets/comunes.dart';
import '../alertas/alertas_screen.dart';
import '../producto/historial_chart.dart' show nombreProvincia;

class CuentaScreen extends ConsumerStatefulWidget {
  const CuentaScreen({super.key});

  @override
  ConsumerState<CuentaScreen> createState() => _CuentaScreenState();
}

class _CuentaScreenState extends ConsumerState<CuentaScreen> {
  @override
  Widget build(BuildContext context) {
    final api = ref.watch(apiProvider);
    final ajustes = ref.watch(ajustesProvider);
    final push = ref.watch(pushProvider);
    final usuario = api.usuario;
    final conEmail = usuario != null && (usuario.email ?? '').isNotEmpty;
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Cuenta')),
      body: ListView(
        padding: EdgeInsets.only(bottom: 32 + MediaQuery.paddingOf(context).bottom),
        children: [
          Card(
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const CircleAvatar(
                        backgroundColor: RadarColors.navy,
                        foregroundColor: RadarColors.lime,
                        child: Icon(Icons.person_outline),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              conEmail ? usuario.email! : 'Sin cuenta',
                              style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            Text(
                              conEmail
                                  ? 'Tus favoritos, listas y alertas se guardan también en la nube.'
                                  : 'No hace falta cuenta: todo queda guardado en este teléfono.',
                              style: t.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (!api.configurado)
                    const Text('Esta compilación no tiene servidor configurado.')
                  else if (conEmail)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.logout),
                      label: const Text('Cerrar sesión'),
                      onPressed: () async {
                        await api.cerrarSesion();
                        setState(() {});
                      },
                    )
                  else
                    FilledButton.tonalIcon(
                      icon: const Icon(Icons.mail_outline),
                      label: const Text('Guardar en la nube con mi email'),
                      onPressed: () async {
                        await _iniciarSesion(context, api);
                        if (mounted) setState(() {});
                      },
                    ),
                ],
              ),
            ),
          ),
          const TituloSeccion('Preferencias'),
          const Padding(padding: EdgeInsets.fromLTRB(16, 0, 16, 8), child: BarraUbicacion(mostrarRadio: false)),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: Text('Radio de búsqueda', style: t.labelLarge),
          ),
          const SelectorRadio(),
          SwitchListTile(
            value: ajustes.incluirCondicionales,
            onChanged: (v) => ref.read(ajustesProvider.notifier).cambiarCondicionales(v),
            title: const Text('Incluir promos con medio de pago'),
            subtitle: const Text('Descuentos con tarjetas, billeteras o programas de cada comercio'),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Row(
              children: [
                const Icon(Icons.brightness_6_outlined),
                const SizedBox(width: 16),
                Text('Tema', style: t.bodyLarge),
                const SizedBox(width: 12),
                Expanded(
                  child: SegmentedButton<ThemeMode>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: ThemeMode.system, label: Text('Auto')),
                      ButtonSegment(value: ThemeMode.light, label: Text('Claro')),
                      ButtonSegment(value: ThemeMode.dark, label: Text('Oscuro')),
                    ],
                    selected: {ajustes.tema},
                    onSelectionChanged: (s) => ref.read(ajustesProvider.notifier).cambiarTema(s.first),
                  ),
                ),
              ],
            ),
          ),
          ListTile(
            leading: const Icon(Icons.notifications_active_outlined),
            title: const Text('Mis alertas de precio'),
            subtitle: Text(
              push.disponible ? 'Te avisamos al teléfono cuando se cumplan' : 'Se revisan cada vez que abrís la app',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AlertasScreen())),
          ),
          if (push.disponible)
            ListTile(
              leading: const Icon(Icons.notifications_outlined),
              title: const Text('Activar notificaciones'),
              onTap: () async {
                final ok = await ref.read(pushProvider).activar();
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(ok ? 'Notificaciones activadas.' : 'No se pudieron activar las notificaciones.'),
                  ),
                );
              },
            ),
          const TituloSeccion('Datos'),
          ListTile(
            leading: const Icon(Icons.storefront_outlined),
            title: const Text('Tiendas online'),
            subtitle: const Text('Cuáles consultamos y cuáles no se pueden sumar'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const TiendasScreen())),
          ),
          ListTile(
            leading: const Icon(Icons.verified_outlined),
            title: const Text('Fuentes y última actualización'),
            subtitle: const Text('De dónde salen los precios'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const FuentesScreen())),
          ),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('Acerca de Radar de Precios'),
            subtitle: Text('Versión ${Env.appVersion}'),
            onTap: () => showAboutDialog(
              context: context,
              applicationName: 'Radar de Precios AR',
              applicationVersion: Env.appVersion,
              applicationLegalese:
                  'Encontrá. Compará. Ahorrá.\n\n'
                  'Los precios provienen del Sistema Electrónico de Publicidad de Precios Argentinos (SEPA), '
                  'publicados por la Secretaría de Comercio con licencia CC BY 4.0. Los informa cada comercio y '
                  'pueden diferir del precio en góndola. Mapas © colaboradores de OpenStreetMap. '
                  'Fotos de productos: Open Food Facts (CC BY-SA) y las tiendas donde se encontró cada producto. '
                  'Precios online: búsquedas públicas de cada tienda. Letra Inter (SIL Open Font License).',
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _iniciarSesion(BuildContext context, ApiRadar api) async {
    final email = TextEditingController();
    final codigo = TextEditingController();
    var enviado = false;
    var trabajando = false;
    String? error;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => StatefulBuilder(
        builder: (context, set) => Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Guardar en la nube',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Text(
                enviado
                    ? 'Te mandamos un email. Escribí el código que figura ahí, o abrí el enlace desde este teléfono.'
                    : 'Te enviamos un código por email. No usamos contraseñas.',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: email,
                enabled: !enviado,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(labelText: 'Email'),
              ),
              if (enviado) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: codigo,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Código'),
                ),
              ],
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: trabajando
                      ? null
                      : () async {
                          set(() {
                            trabajando = true;
                            error = null;
                          });
                          try {
                            if (!enviado) {
                              if (!email.text.contains('@')) throw const FormatException('Email inválido');
                              await api.enviarCodigoEmail(email.text);
                              set(() => enviado = true);
                            } else {
                              await api.verificarCodigoEmail(email.text, codigo.text);
                              if (context.mounted) Navigator.pop(context);
                            }
                          } on FormatException {
                            set(() => error = 'Revisá el email.');
                          } catch (e) {
                            set(() => error = mensajeError(e));
                          } finally {
                            set(() => trabajando = false);
                          }
                        },
                  child: Text(enviado ? 'Confirmar código' : 'Enviar código'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// De dónde salen los datos, con su estado y fecha.
class FuentesScreen extends ConsumerWidget {
  const FuentesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final estado = ref.watch(estadoDatosProvider);
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Fuentes de datos')),
      body: estado.when(
        loading: () => const CargandoLista(),
        error: (e, _) => EstadoError(error: e, onReintentar: () => ref.invalidate(estadoDatosProvider)),
        data: (e) => RefreshIndicator(
          onRefresh: () async => ref.invalidate(estadoDatosProvider),
          child: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      e.hayDatos ? 'Datos del ${Formato.fecha(e.fechaDatos)}' : 'Todavía no hay datos cargados',
                      style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    if (e.ultimaActualizacion != null)
                      Text('Última carga: ${Formato.fechaHora(e.ultimaActualizacion)}'),
                    const SizedBox(height: 8),
                    Text(
                      '${Formato.numero(e.productos)} productos con precio · ${Formato.numero(e.comercios)} cadenas',
                    ),
                    Text('${Formato.numero(e.sucursales)} sucursales en todo el país'),
                    if (e.provinciasDetalle.isNotEmpty)
                      Text(
                        '${Formato.numero(e.sucursalesDetalle)} con precio propio en '
                        '${e.provinciasDetalle.map(nombreProvincia).join(', ')}; en el resto se muestra la referencia de cada cadena.',
                      ),
                  ],
                ),
              ),
              for (final f in e.fuentes) _FilaFuente(f: f),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilaFuente extends StatelessWidget {
  const _FilaFuente({required this.f});

  final FuenteDatos f;

  @override
  Widget build(BuildContext context) {
    final color = f.activa ? RadarColors.ahorro : RadarColors.advertencia;
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: ListTile(
        isThreeLine: true,
        leading: Icon(f.activa ? Icons.check_circle : Icons.pending_outlined, color: color),
        title: Text(f.nombre, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(
          [
            f.estadoTexto,
            if (f.fechaDatos != null) 'Datos del ${Formato.fecha(f.fechaDatos)}',
            if (f.registros != null) '${Formato.numero(f.registros)} registros',
            if (f.licencia != null) 'Licencia: ${f.licencia}',
            if (f.descripcion != null) f.descripcion!,
          ].join(' · '),
        ),
        onTap: f.url == null ? null : () => launchUrl(Uri.parse(f.url!), mode: LaunchMode.externalApplication),
      ),
    );
  }
}
