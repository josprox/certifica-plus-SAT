import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/theme.dart';
import '../../../shared/components.dart';
import '../../../shared/qr_image.dart';
import '../../../shared/task_model.dart';
import '../data/invoice_xml.dart';
import '../data/withholding.dart';

class WithholdingModel extends TaskModel {
  WithholdingModel(this.sandbox);
  final bool sandbox;
  Withholding? xml, qr;
  List<String>? get differences =>
      xml == null || qr == null ? null : xml!.compare(qr!);
  bool get canOpen =>
      !sandbox &&
      !busy &&
      (xml != null || qr != null) &&
      !(differences?.isNotEmpty ?? false) &&
      !(xml?.differentStamp ?? false);

  Future<void> select(bool image, {Uint8List? bytes}) => perform(() async {
    if (bytes == null) {
      final file = await FilePicker.pickFile(
        dialogTitle: image
            ? 'Imagen del QR de retenciones'
            : 'XML de retenciones',
      );
      if (file == null || !active) {
        return;
      }
      if (image) {
        qr = null;
      } else {
        xml = null;
      }
      if ((await file.length() ?? 0) >
          (image ? qrImageLimit : maxInvoiceBytes)) {
        throw FormatException(
          image ? 'La imagen supera 8 MB.' : 'El XML supera 5 MB.',
        );
      }
      bytes = await file.readAsBytes();
    }
    if (image) {
      qr = null;
      final text = await readQrImage(bytes!);
      try {
        qr = readWithholdingLink(text);
      } on FormatException {
        throw const FormatException(
          'Elige un QR del verificador de retenciones del SAT. Para una factura, usa Facturas.',
        );
      }
    } else {
      xml = null;
      xml = await compute(readWithholdingXml, bytes!);
    }
  });
  void remove(bool image) {
    if (busy) {
      return;
    }
    if (image) {
      qr = null;
    } else {
      xml = null;
    }
    error = null;
    update();
  }

  Future<void> open() async {
    if (!canOpen) {
      return;
    }
    await perform(() async {
      if (!await launchUrl(
        withholdingPortal,
        mode: LaunchMode.externalApplication,
      )) {
        throw const FormatException('No se pudo abrir el portal del SAT.');
      }
    });
  }
}

class WithholdingPanel extends StatelessWidget {
  const WithholdingPanel(this.vm, {super.key});
  final WithholdingModel vm;
  Widget picker(bool image) {
    final loaded = (image ? vm.qr : vm.xml) != null;
    final label = image ? 'QR de retenciones' : 'XML de retenciones';
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            icon: Icon(
              image ? Icons.qr_code_scanner : Icons.file_open_outlined,
            ),
            onPressed: vm.busy ? null : () => vm.select(image),
            label: Text(loaded ? 'Cambiar $label' : label),
          ),
        ),
        if (loaded)
          IconButton(
            onPressed: vm.busy ? null : () => vm.remove(image),
            tooltip: 'Quitar $label',
            icon: const Icon(Icons.close),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = vm.xml ?? vm.qr;
    final diffs = vm.differences;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Retenciones e información de pagos',
            style: context.type.titleMedium,
          ),
          const SizedBox(height: 8),
          const Text(
            'Elige XML 1.0 o 2.0 de hasta 5 MB, o el QR en PNG o JPEG de hasta 8 MB. Al cargar ambos se comparan en este dispositivo.',
          ),
          const SizedBox(height: 12),
          picker(false),
          picker(true),
          if (vm.busy) const LinearProgressIndicator(),
          if (vm.error != null) Hint(vm.error!, error: true),
          if (data != null) ...[
            const SizedBox(height: 12),
            Text(
              data.version == null
                  ? 'Datos del QR'
                  : 'Datos del XML ${data.version}',
              style: context.type.titleMedium,
            ),
            SelectionArea(
              child: Text(
                [
                  'Folio fiscal · ${data.uuid}',
                  'RFC del emisor · ${data.issuer}',
                  if (data.recipient != null)
                    'RFC del receptor · ${data.recipient}'
                  else
                    'Receptor extranjero sin RFC nacional',
                  if (data.foreignId != null)
                    'Registro extranjero · ${data.foreignId}',
                  'Monto de la operación · ${data.total}',
                  if (data.sealEnd != null)
                    'Sufijo del sello · ${data.sealEnd}',
                ].join('\n'),
              ),
            ),
            if (data.differentStamp)
              const Hint(
                'El sello del timbre difiere del sello del emisor.',
                error: true,
              ),
            if (data.sealEnd == null)
              const Hint(
                'Falta el sello del emisor. No se puede comprobar la coincidencia completa.',
                error: true,
              ),
            if (diffs != null)
              Hint(
                diffs.isEmpty
                    ? 'Coinciden los datos del XML y el QR de retenciones.'
                    : 'Revisa el cruce de retenciones · ${diffs.join(", ")}.',
                error: diffs.isNotEmpty,
              ),
            const SizedBox(height: 10),
            if (vm.sandbox)
              const Hint('Sandbox · Revisión local sin conexión al SAT.')
            else ...[
              const Hint(
                'El portal se abre sin enviar datos. Captura el folio y los RFC disponibles y resuelve el código de la imagen. La revisión local no acredita el estado fiscal.',
              ),
              FilledButton.icon(
                onPressed: vm.canOpen ? vm.open : null,
                icon: const Icon(Icons.open_in_new),
                label: const Text('Abrir verificador de retenciones'),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
