import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/theme.dart';
import '../../../shared/components.dart';
import '../domain/cfdi.dart';
import '../domain/environment.dart';
import 'cfdi_model.dart';
import 'withholding_panel.dart';

class CfdiPage extends StatefulWidget {
  const CfdiPage({
    super.key,
    this.createModel,
    this.environment = CfdiEnvironment.production,
  });
  final CfdiEnvironment environment;
  final CfdiModel Function()? createModel;
  @override
  State<CfdiPage> createState() => _CfdiPageState();
}

class _CfdiPageState extends State<CfdiPage> {
  late final vm =
      widget.createModel?.call() ?? CfdiModel(environment: widget.environment);
  late final retained = WithholdingModel(
    vm.environment == CfdiEnvironment.sandbox,
  );
  bool withholding = false;
  @override
  void dispose() {
    retained.dispose();
    vm.dispose();
    super.dispose();
  }

  final feedbackKey = GlobalKey();

  Future<void> consult() async {
    final sandbox = vm.environment == CfdiEnvironment.sandbox;
    if (vm.example == null) {
      final approved = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(
            sandbox
                ? '¿Es un comprobante de pruebas de SW?'
                : '¿Consultar este CFDI en el SAT?',
          ),
          content: Text(
            sandbox
                ? 'Se enviarán los dos RFC, el total, el folio y el sufijo del sello a SW Sapien. No envíes facturas reales al sandbox.'
                : 'El SAT recibirá los RFC del emisor y receptor, el total, el UUID y los últimos ocho caracteres del sello. El archivo completo permanece en tu dispositivo.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Volver'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(
                sandbox ? 'Enviar a SW Sapien' : 'Enviar consulta al SAT',
              ),
            ),
          ],
        ),
      );
      if (!mounted || approved != true) return;
    }
    await vm.consult();
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = feedbackKey.currentContext;
      if (!mounted || target == null) return;
      Scrollable.ensureVisible(
        target,
        alignment: 1,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 220),
      );
    });
  }

  Future<void> openPortal() async {
    try {
      if (await launchUrl(
        Uri.https('verificacfdi.facturaelectronica.sat.gob.mx', '/'),
        mode: LaunchMode.externalApplication,
      )) {
        return;
      }
    } catch (_) {
      /* Show the same recovery instructions below. */
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Abre verificacfdi.facturaelectronica.sat.gob.mx en tu navegador.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([vm, retained]),
    builder: (context, _) {
      final c = context.colors;
      final t = context.type;
      final invoice = vm.invoice;
      final result = vm.receipt;
      final sandbox = vm.environment == CfdiEnvironment.sandbox;
      final replay = vm.replay;
      final portal = kIsWeb && !sandbox;
      final locked = vm.consulting || vm.picking || retained.busy;
      return PageBody([
        Text('Consultar CFDI', style: t.headlineMedium),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          children: [
            ChoiceChip(
              label: const Text('Facturas'),
              selected: !withholding,
              onSelected: locked
                  ? null
                  : (_) => setState(() => withholding = false),
            ),
            ChoiceChip(
              label: const Text('Retenciones'),
              selected: withholding,
              onSelected: locked
                  ? null
                  : (_) {
                      if (vm.watching) {
                        vm.watch(false);
                      }
                      setState(() => withholding = true);
                    },
            ),
          ],
        ),
        if (withholding) ...[
          const SizedBox(height: 12),
          WithholdingPanel(retained),
        ] else ...[
          const SizedBox(height: 8),
          Text(
            sandbox
                ? (replay
                      ? 'Sandbox local · Reproduce respuestas de SW Sapien guardadas sin enviar datos.'
                      : 'Sandbox · SW Sapien. Elige un ejemplo o un comprobante emitido en su ambiente de pruebas. No uses facturas reales.')
                : 'Producción · SAT. Consulta si una factura está vigente o cancelada sin usar tu e.firma.',
            style: t.bodyLarge!.copyWith(color: c.onSurfaceVariant),
          ),
          const SizedBox(height: 24),
          if (sandbox) ...[
            if (!kIsWeb) ...[
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('SW en línea')),
                  ButtonSegment(value: true, label: Text('Sin conexión')),
                ],
                selected: {replay},
                onSelectionChanged: locked
                    ? null
                    : (v) => vm.toggleReplay(v.single),
              ),
              const SizedBox(height: 14),
            ],
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                for (final item in SandboxExample.values)
                  ChoiceChip(
                    label: Text(item.label),
                    selected: vm.example == item,
                    onSelected: locked ? null : (_) => vm.useExample(item),
                  ),
              ],
            ),
            const SizedBox(height: 16),
          ],
          if (!replay || invoice != null)
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      IconTile(Icons.receipt_long_outlined, c.primary),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              invoice == null
                                  ? 'Selecciona tu factura'
                                  : 'Datos del comprobante',
                              style: t.titleMedium,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              invoice == null
                                  ? 'CFDI 4.0 o 3.3 · XML de hasta 5 MB o QR en PNG o JPEG de hasta 8 MB'
                                  : vm.example != null
                                  ? 'Ejemplo público de SW Sapien'
                                  : vm.fromQr
                                  ? 'Leídos del QR en este dispositivo'
                                  : 'Leídos del XML en este dispositivo',
                              style: t.bodyMedium!.copyWith(
                                color: c.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  if (invoice == null) ...[
                    FilledButton.icon(
                      onPressed: locked ? null : vm.select,
                      icon: const Icon(Icons.upload_file_outlined),
                      label: Text(vm.picking ? 'Leyendo…' : 'Seleccionar XML'),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: locked ? null : vm.selectQr,
                      icon: const Icon(Icons.qr_code_scanner),
                      label: const Text('Leer QR de factura'),
                    ),
                    const SizedBox(height: 14),
                    const Hint(
                      'El archivo se lee en este dispositivo. Seleccionarlo no inicia una consulta.',
                      icon: Icons.lock_outline,
                    ),
                  ] else ...[
                    _Fields([
                      ('RFC del emisor', invoice.issuer),
                      ('RFC del receptor', invoice.recipient),
                      ('Total', invoice.total),
                      ('Últimos 8 caracteres del sello', invoice.sealEnd),
                      ('Folio fiscal (UUID)', invoice.uuid),
                    ]),
                    if (vm.differences case final fields?)
                      Hint(
                        fields.isEmpty
                            ? 'Coinciden los cinco datos del QR y el XML. Esta comparación no verifica el sello completo.'
                            : 'Diferencias en ${fields.join(", ")}. Revisa los archivos antes de consultar.',
                        error: fields.isNotEmpty,
                      ),
                    Wrap(
                      spacing: 12,
                      children: [
                        if (!replay && vm.example == null)
                          TextButton.icon(
                            onPressed: locked ? null : vm.compare,
                            icon: const Icon(Icons.compare_arrows),
                            label: Text(
                              vm.fromQr
                                  ? 'Comparar con XML'
                                  : 'Comparar con QR',
                            ),
                          ),
                        if (!replay)
                          TextButton.icon(
                            onPressed: locked
                                ? null
                                : vm.fromQr
                                ? vm.selectQr
                                : vm.select,
                            icon: const Icon(Icons.swap_horiz),
                            label: Text(
                              vm.fromQr ? 'Cambiar QR' : 'Cambiar XML',
                            ),
                          ),
                        TextButton(
                          onPressed: locked ? null : vm.clear,
                          child: const Text('Quitar'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Hint(
                      replay
                          ? 'Respuesta guardada de SW Sapien. No se enviarán datos.'
                          : sandbox
                          ? 'Se enviarán solo estos cinco datos a SW Sapien. La respuesta de pruebas no tiene validez fiscal.'
                          : portal
                          ? 'El navegador requiere abrir el verificador del SAT. Copia los datos para completar la consulta allí. El enlace se abre sin datos.'
                          : 'Al consultar se envían al SAT solo los cinco datos mostrados. El archivo completo permanece en tu dispositivo.',
                      icon: Icons.privacy_tip_outlined,
                    ),
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      onPressed: locked || vm.conflict
                          ? null
                          : portal
                          ? openPortal
                          : consult,
                      icon: Icon(portal ? Icons.open_in_new : Icons.search),
                      label: Text(
                        portal
                            ? 'Abrir verificador del SAT'
                            : vm.consulting
                            ? 'Consultando…'
                            : vm.error != null
                            ? 'Reintentar'
                            : result != null
                            ? (replay
                                  ? 'Repetir ejemplo'
                                  : 'Consultar de nuevo')
                            : replay
                            ? 'Ver respuesta guardada'
                            : sandbox
                            ? 'Consultar en SW Sapien'
                            : 'Consultar al SAT',
                      ),
                    ),
                  ],
                  if (locked) ...[
                    const SizedBox(height: 12),
                    const LinearProgressIndicator(),
                  ],
                ],
              ),
            ),
          if (vm.error != null) ...[
            const SizedBox(height: 16),
            Hint(
              vm.error!,
              key: result == null ? feedbackKey : null,
              error: true,
            ),
          ],
          if (result != null) ...[
            const SizedBox(height: 16),
            Semantics(
              key: feedbackKey,
              liveRegion: true,
              child: Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      replay
                          ? 'Respuesta guardada · SW Sapien'
                          : sandbox
                          ? 'Respuesta de SW Sapien · Sandbox'
                          : 'Respuesta del SAT',
                      style: t.labelLarge,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      result.status.label,
                      style: t.headlineSmall!.copyWith(
                        color: result.status == InvoiceStatus.cancelled
                            ? c.error
                            : c.primary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (vm.checkedAt != null && !replay)
                      Text(
                        'Última consulta correcta · ${vm.checkedAt.toString().substring(0, 16)}',
                      ),
                    if (!kIsWeb &&
                        !replay &&
                        result.status != InvoiceStatus.cancelled)
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Revisar cada 24 horas'),
                        subtitle: Text(
                          'Reenvía los cinco campos a ${sandbox ? "SW Sapien" : "SAT"} hasta tres veces mientras esta vista permanezca abierta. Se detiene al cancelar o si falla la consulta.',
                        ),
                        value: vm.watching,
                        onChanged: locked ? null : vm.watch,
                      ),
                    if (result.status == InvoiceStatus.missing)
                      const Text(
                        'El servicio no encontró un comprobante con estos datos (602). Revisa el comprobante antes de consultar de nuevo.',
                      )
                    else
                      _Fields([
                        if (result.cancellable.isNotEmpty)
                          ('¿Se puede cancelar?', result.cancellable),
                        if (result.cancellation.isNotEmpty)
                          ('Estado de cancelación', result.cancellation),
                        if (result.efos.isNotEmpty)
                          ('Validación EFOS · código', result.efos),
                      ]),
                  ],
                ),
              ),
            ),
          ],
        ],
      ], maxWidth: 820);
    },
  );
}

class _Fields extends StatelessWidget {
  const _Fields(this.values);
  final List<(String, String)> values;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, size) {
      final width = size.maxWidth;
      return Wrap(
        spacing: 16,
        runSpacing: 14,
        children: [
          for (final (label, value) in values)
            SizedBox(
              width: width < 530 || value.length > 30
                  ? width
                  : (width - 16) / 2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: context.type.labelMedium!.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                  SelectableText(value, style: context.type.titleMedium),
                ],
              ),
            ),
        ],
      );
    },
  );
}
