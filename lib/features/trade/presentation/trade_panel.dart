import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/theme.dart';
import '../../../shared/components.dart';
import '../../../shared/task_model.dart';
import '../../certifica/data/files.dart' as files;
import '../data/contract_client.dart';
import '../domain/vucem.dart';

class TradeModel extends TaskModel {
  TradeModel(this.sandbox);
  final bool sandbox;
  TradeService selected = TradeService.document;
  TradeContract? contract;
  TradeReport? report;
  String? source;
  void choose(TradeService s) {
    if (busy) return;
    selected = s;
    source = null;
    contract = null;
    report = null;
    error = null;
    update();
  }

  Future<Uint8List?> pick(bool wsdl) async {
    final file = await FilePicker.pickFile(
      dialogTitle: wsdl ? 'Contrato WSDL de VUCEM' : 'Respuesta SOAP guardada',
    );
    if (file == null || !active) return null;
    if ((await file.length() ?? 0) > (wsdl ? 2097152 : 5242880)) {
      throw const FormatException('Máximo 2 MB por WSDL y 5 MB por respuesta.');
    }
    return file.readAsBytes();
  }

  Future<void> load({bool online = false, bool local = false}) => perform(
    () async {
      if (online) {
        if (sandbox) {
          throw const FormatException('La consulta externa está desactivada.');
        }
        if (kIsWeb) {
          if (!await launchUrl(
            selected.wsdl,
            mode: LaunchMode.externalApplication,
          )) {
            throw const FormatException('No se pudo abrir VUCEM.');
          }
          return;
        }
        contract = await const ContractClient().fetch(selected);
        source = 'Contrato público en línea';
      } else {
        final bytes = local
            ? await pick(true)
            : Uint8List.sublistView(
                await rootBundle.load('assets/sat/${selected.name}.wsdl'),
              );
        if (bytes == null) return;
        contract = parseContract((selected, bytes));
        source = local ? 'Contrato importado' : 'Copia de referencia incluida';
      }
      report = null;
    },
  );
  Future<void> read({
    bool demo = false,
    bool fault = false,
    bool updateDemo = false,
  }) => perform(() async {
    report = null;
    Uint8List? xml;
    if (demo && sandbox) {
      final op = contract?.operations.firstOrNull;
      if (op == null && !fault) {
        throw const FormatException('Selecciona un contrato.');
      }
      final body = fault
          ? '<s:Fault><faultcode>s:Server</faultcode><faultstring>Prueba</faultstring></s:Fault>'
          : selected == TradeService.acknowledgments
          ? '<r:${op!.output} xmlns:r="${op.namespace}"><code>0</code><descripcion>Ejemplo local sin validez</descripcion><error>false</error></r:${op.output}>'
          : await rootBundle.loadString(
              'assets/sat/${selected == TradeService.document
                  ? "cove"
                  : selected == TradeService.value && updateDemo
                  ? "update"
                  : selected.name}-demo.xml',
            );
      xml = utf8.encode(
        '<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/"><s:Body>$body</s:Body></s:Envelope>',
      );
    } else {
      xml = await pick(false);
    }
    if (xml != null) report = await compute(readReply, (contract, xml));
  });
  Future<void> save() => perform(
    () => files.save(
      '${sandbox ? "DEMO-" : ""}vucem.txt',
      utf8.encode(
        [selected.title, report!.label, ...report!.fields].join('\r\n'),
      ),
    ),
  );
}

class TradePanel extends StatefulWidget {
  const TradePanel(this.sandbox, {super.key});
  final bool sandbox;
  @override
  State<TradePanel> createState() => _TradePanelState();
}

class _TradePanelState extends State<TradePanel> {
  late final vm = TradeModel(widget.sandbox);
  @override
  void dispose() {
    vm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: vm,
    builder: (_, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Comercio exterior · VUCEM', style: context.type.titleLarge),
        const SizedBox(height: 10),
        const Text(
          'Revisa un contrato público WSDL y lee una respuesta SOAP guardada. Se comprueban el nombre y el espacio de nombres de la respuesta. No se valida su firma ni se envían trámites.',
        ),
        const SizedBox(height: 14),
        DropdownButton<TradeService>(
          value: vm.selected,
          isExpanded: true,
          items: [
            for (final s in TradeService.values)
              DropdownMenuItem(value: s, child: Text(s.title)),
          ],
          onChanged: vm.busy
              ? null
              : (s) {
                  if (s != null) vm.choose(s);
                },
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton(
              onPressed: vm.busy ? null : () => vm.load(),
              child: const Text('Usar contrato incluido'),
            ),
            if (!widget.sandbox)
              OutlinedButton(
                onPressed: vm.busy ? null : () => vm.load(online: true),
                child: Text(
                  kIsWeb ? 'Abrir WSDL en VUCEM' : 'Consultar WSDL público',
                ),
              ),
            OutlinedButton(
              onPressed: vm.busy ? null : () => vm.load(local: true),
              child: const Text('Importar WSDL'),
            ),
          ],
        ),
        if (vm.contract case final c?) ...[
          const SizedBox(height: 12),
          Text(vm.source!, style: context.type.titleMedium),
          for (final op in c.operations)
            SelectableText('${op.name} → ${op.output}'),
          if (vm.selected == TradeService.item ||
              vm.selected == TradeService.declaration)
            const Hint(
              'Referencia histórica de VUCEM de 2013. Un XML más reciente puede tener otra estructura. El resumen omite datos personales y domicilios.',
            ),
          if (vm.selected == TradeService.value)
            const Hint(
              'Estructura de referencia de 2025. Revisa los mensajes en el XML original. El número de operación por sí solo no confirma la aceptación.',
            ),
          if (vm.selected == TradeService.document)
            const Hint(
              'El resumen suma valorTotal por moneda en cada versión. Conserva por separado el COVE y la adenda. Se omiten domicilios y datos de identificación personal.',
            ),
          if (vm.selected == TradeService.acknowledgments)
            const Hint(
              'COVE y E-Document comparten respuesta. Se revisan el código, los errores y la presencia del documento. El XML no permite distinguir la operación original.',
            ),
          if (c.alternateAddress)
            const Hint(
              'Se ignoró la dirección alternativa del WSDL. Solo se consulta el documento público por HTTPS en el puerto 443.',
            ),
        ],
        const Divider(height: 30),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton(
              onPressed: vm.busy ? null : () => vm.read(),
              child: const Text('Leer respuesta XML'),
            ),
            if (widget.sandbox) ...[
              if (vm.contract != null)
                TextButton(
                  onPressed: vm.busy ? null : () => vm.read(demo: true),
                  child: const Text('Simular respuesta'),
                ),
              if (vm.contract != null && vm.selected == TradeService.value)
                TextButton(
                  onPressed: vm.busy
                      ? null
                      : () => vm.read(demo: true, updateDemo: true),
                  child: const Text('Simular actualización'),
                ),
              TextButton(
                onPressed: vm.busy
                    ? null
                    : () => vm.read(demo: true, fault: true),
                child: const Text('Simular error SOAP'),
              ),
            ],
          ],
        ),
        if (vm.busy) const LinearProgressIndicator(),
        if (vm.error != null) Hint(vm.error!, error: true),
        if (vm.report case final r?) ...[
          const SizedBox(height: 12),
          Hint('${r.label} · ${r.fields.length} campos', error: r.fault),
          for (final field in r.fields.take(8)) SelectableText(field),
          if (!r.fault)
            TextButton(
              onPressed: vm.busy ? null : vm.save,
              child: const Text('Guardar campos en TXT'),
            ),
        ],
      ],
    ),
  );
}
