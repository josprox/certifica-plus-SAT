import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../shared/components.dart';
import '../../../shared/capture_guard.dart';
import '../../audit/presentation/audit_panel.dart';
import '../../audit/presentation/draft_panel.dart';
import '../../trade/presentation/trade_panel.dart';
import '../../cfdi/presentation/cancellation_panel.dart';
import '../data/resources.dart';
import '../domain/simulation.dart';
import '../domain/sua.dart';
import 'data_model.dart';
import 'download_request_panel.dart';
import 'diot_editor.dart';
import '../domain/batch.dart';
import 'package_panel.dart';
import 'rfc_panel.dart';
import 'csf_panel.dart';

class DataPage extends StatefulWidget {
  const DataPage({super.key, required this.sandbox, this.capture});
  final CaptureGuard? capture;
  final bool sandbox;
  @override
  State<DataPage> createState() => _DataPageState();
}

class _DataPageState extends State<DataPage> {
  late final vm = DataModel(widget.sandbox);
  final input = TextEditingController();
  late final guard = widget.capture ?? CaptureGuard();
  @override
  void dispose() {
    input.dispose();
    vm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: vm,
    builder: (context, _) {
      final c = context.colors;
      final t = context.type;
      return CaptureScope(
        guard: guard,
        child: PageBody(
          [
            Text('Datos fiscales', style: t.headlineMedium),
            const SizedBox(height: 8),
            Text(
              widget.sandbox
                  ? 'Sandbox · Simulaciones locales sin envíos al SAT.'
                  : 'Datos públicos del SAT y herramientas locales. No necesitas iniciar sesión.',
              style: t.bodyLarge!.copyWith(color: c.onSurfaceVariant),
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final item in DataTool.values)
                  ChoiceChip(
                    label: Text(item.label),
                    selected: item == vm.tool,
                    onSelected: vm.busy
                        ? null
                        : (_) async {
                            if (item == vm.tool) return;
                            if (guard.dirty && !await guard.confirm(context)) {
                              return;
                            }
                            if (!mounted || vm.busy) return;
                            guard.clear();
                            input.clear();
                            vm.select(item);
                          },
                  ),
              ],
            ),
            const SizedBox(height: 18),
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ...switch (vm.tool) {
                    DataTool.lists => lists(),
                    DataTool.cancellation => [
                      CancellationPanel(
                        widget.sandbox,
                        key: ValueKey(widget.sandbox),
                      ),
                    ],
                    DataTool.trade => [
                      TradePanel(widget.sandbox, key: ValueKey(widget.sandbox)),
                    ],
                    DataTool.sua => sua(),
                    DataTool.csf => [
                      CsfPanel(widget.sandbox, key: ValueKey(widget.sandbox)),
                    ],
                    DataTool.draft => [
                      DraftPanel(widget.sandbox, key: ValueKey(widget.sandbox)),
                    ],
                    DataTool.audit => [
                      AuditPanel(widget.sandbox, key: ValueKey(widget.sandbox)),
                    ],
                    DataTool.resources => resources(),
                    DataTool.rfc || DataTool.diot => batch(),
                    DataTool.certificates => certificates(),
                    DataTool.download => demo(),
                  },
                  if (vm.busy) ...[
                    const SizedBox(height: 14),
                    const LinearProgressIndicator(),
                  ],
                  if (vm.error != null) ...[
                    const SizedBox(height: 14),
                    Hint(vm.error!, error: true),
                  ],
                  if (vm.output case final String value) ...[
                    const SizedBox(height: 18),
                    Text(
                      'Vista previa · ${value.split("\n").length} registros',
                      style: t.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    SelectableText(
                      value.split('\n').take(6).join('\n'),
                      maxLines: 12,
                    ),
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      onPressed: vm.busy ? null : vm.export,
                      icon: const Icon(Icons.download_outlined),
                      label: const Text('Guardar TXT completo'),
                    ),
                  ],
                ],
              ),
            ),
          ],
          key: ValueKey(vm.tool),
          maxWidth: 940,
        ),
      );
    },
  );

  Widget picker(bool lists) => DropdownButtonFormField<SatResource>(
    key: ValueKey(vm.tool),
    initialValue: vm.source,
    isExpanded: true,
    decoration: InputDecoration(
      labelText: lists ? 'Listado público' : 'Recurso técnico',
    ),
    items: [
      for (final item in SatResource.values.where((e) => e.isList == lists))
        DropdownMenuItem(
          value: item,
          child: Text(item.label, overflow: TextOverflow.ellipsis),
        ),
    ],
    onChanged: vm.busy
        ? null
        : (value) {
            if (value != null) vm.chooseSource(value);
          },
  );
  Widget editor(String hint) => TextField(
    controller: input,
    minLines: 3,
    maxLines: 7,
    enabled: !vm.busy,
    autocorrect: false,
    enableSuggestions: false,
    onChanged: (_) {
      guard.update(input, input.text.isNotEmpty);
      if (vm.weekly) vm.setWeekly(null);
      if (vm.summary != null || vm.output != null || vm.error != null) {
        vm.resetOutput();
      }
    },
    decoration: InputDecoration(
      hintText: hint,
      border: const OutlineInputBorder(),
    ),
  );

  List<Widget> lists() => [
    if (!widget.sandbox) picker(true),
    const SizedBox(height: 12),
    Wrap(
      spacing: 12,
      runSpacing: 8,
      children: [
        FilledButton.icon(
          onPressed: vm.busy ? null : () => vm.load(),
          icon: const Icon(Icons.cloud_download_outlined),
          label: Text(
            widget.sandbox
                ? 'Cargar ejemplo'
                : kIsWeb
                ? 'Descargar CSV'
                : 'Cargar del SAT',
          ),
        ),
        OutlinedButton(
          onPressed: vm.busy ? null : () => vm.load(local: true),
          child: const Text('Importar CSV'),
        ),
      ],
    ),
    const SizedBox(height: 14),
    if (vm.index case final index?) ...[
      Text(
        '${vm.origin} · ${index.entries.length} RFC distintos${index.date == null ? "" : " · ${index.date}"}',
      ),
      if (index.skipped > 0)
        Hint(
          'Se omitieron ${index.skipped} registros incompletos. Revisa el archivo de origen.',
          error: true,
        ),
      const SizedBox(height: 12),
    ],
    if (vm.index != null || widget.sandbox || !kIsWeb)
      editor(widget.sandbox ? 'AAA010101AAA' : 'Un RFC por línea, hasta 5,000'),
    if (vm.index != null) ...[
      const SizedBox(height: 12),
      FilledButton(
        onPressed: vm.busy ? null : () => vm.execute(input.text),
        child: const Text('Cruzar RFC localmente'),
      ),
      const SizedBox(height: 12),
    ],
    if (!kIsWeb || widget.sandbox) ...[
      const SizedBox(height: 10),
      OutlinedButton.icon(
        onPressed: vm.busy ? null : () => vm.scan(input.text),
        icon: const Icon(Icons.manage_search_outlined),
        label: Text(
          widget.sandbox
              ? 'Simular cruce de 16 listados'
              : 'Descargar y cruzar 16 listados',
        ),
      ),
      if (vm.progress != null) ...[
        Text(vm.progress!),
        TextButton(
          onPressed: vm.cancelScan,
          child: const Text('Detener al terminar el archivo'),
        ),
      ] else if (!widget.sandbox &&
          vm.output != null &&
          vm.output!.startsWith('Cruce local'))
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: vm.weekly,
          onChanged: vm.busy
              ? null
              : (v) => vm.setWeekly(v ? input.text : null),
          title: const Text('Repetir cada semana'),
          subtitle: const Text(
            'Solo mientras esta vista siga abierta. Se volverán a descargar los 16 archivos.',
          ),
        ),
      const SizedBox(height: 10),
    ],
    Hint(
      widget.sandbox
          ? 'Carga el ejemplo y busca AAA010101AAA. Los resultados son ficticios.'
          : 'Se descarga el listado completo. Los RFC escritos se buscan en este dispositivo. Una coincidencia debe interpretarse según la situación publicada. En web, importa el CSV después de descargarlo.',
    ),
  ];

  List<Widget> resources() => [
    picker(false),
    const SizedBox(height: 16),
    SelectableText(vm.source.filename, style: context.type.titleMedium),
    const SizedBox(height: 12),
    const Hint(
      'Archivos de referencia para desarrollo. Descargar un esquema no valida una factura. Algunos esquemas tienen dependencias.',
    ),
    const SizedBox(height: 12),
    if (widget.sandbox)
      const Text('Para descargar archivos públicos cambia a Producción.')
    else
      FilledButton.icon(
        onPressed: vm.busy ? null : () => vm.load(),
        icon: const Icon(Icons.download),
        label: const Text('Descargar del SAT'),
      ),
  ];

  List<Widget> sua() => [
    Text('Archivos para SUA', style: context.type.titleLarge),
    const SizedBox(height: 12),
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final item in SuaFile.values)
          ChoiceChip(
            label: Text(item.label),
            selected: item == vm.format,
            onSelected: vm.busy
                ? null
                : (_) {
                    if (vm.format == item) return;
                    input.clear();
                    vm.format = item;
                    vm.resetOutput();
                  },
          ),
      ],
    ),
    const SizedBox(height: 12),
    Text(
      'Una fila por movimiento. Separa los campos con tabulaciones o | y conserva los vacíos. Usa punto decimal.\n\n${vm.format.guide}',
    ),
    const SizedBox(height: 10),
    Text(
      vm.format == SuaFile.movements
          ? '02 baja · 07 salario · 08 reingreso · 09 aportación · 11 ausencia · 12 incapacidad'
          : 'Movimientos 15 a 20. Descuento 1 porcentaje, 2 cuota fija, 3 factor.',
    ),
    const SizedBox(height: 12),
    editor(vm.format.guide),
    if (widget.sandbox)
      TextButton(
        onPressed: vm.busy
            ? null
            : () {
                input.text = vm.format.sample;
                vm.resetOutput();
              },
        child: const Text('Probar movimiento ficticio'),
      ),
    const SizedBox(height: 12),
    FilledButton(
      onPressed: vm.busy ? null : () => vm.execute(input.text),
      child: Text('Preparar ${vm.format.file}.txt'),
    ),
    const SizedBox(height: 10),
    Hint(
      'Revisión preliminar de ${vm.format.width} caracteres por fila. Confirma los identificadores y la importación en SUA. No valida dígitos del crédito ni envía movimientos.',
    ),
  ];

  Future<void> guide([String? imported]) async {
    try {
      final rows = diotRows(
        imported ?? input.text,
        domestic: imported == null && vm.domestic,
      );
      final result = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (_) => DiotEditor(rows),
      );
      if (!mounted || result == null) return;
      vm.domestic = false;
      input.text = result;
      guard.update(input, result.isNotEmpty);
      vm.resetOutput();
    } on FormatException catch (e) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  List<Widget> batch() {
    final diot = vm.tool == DataTool.diot;
    return [
      Text(
        diot ? 'Preparar TXT de DIOT' : 'Preparar TXT para ValidaRFC',
        style: context.type.titleLarge,
      ),
      const SizedBox(height: 12),
      if (!diot) const RfcPanel(),
      if (diot) ...[
        const Text(
          'Para proveedores nacionales, importa CFDI 4.0 recibidos de un solo mes. Se suman bases de IVA al 16 %, 0 %, exentas y retenciones. Confirma pagos, vigencia, ajustes, acreditamiento, operación y manifiesto antes de exportar.',
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: vm.busy ? null : vm.importDiot,
          icon: const Icon(Icons.file_open_outlined),
          label: const Text('Sumar PUE y REP desde XML o ZIP'),
        ),
        if (vm.summary case final s?) ...[
          Text('${s.receiver} · ${s.month} · ${s.providers} proveedores'),
          Text(
            '${s.pue} PUE por emisión · ${s.rep} REP por fecha de pago · ${s.ppd} PPD sin sumar',
          ),
          TextButton(
            onPressed: vm.busy || input.text.isNotEmpty
                ? null
                : () => guide(s.rows),
            child: Text(
              input.text.isEmpty
                  ? 'Revisar proveedores importados'
                  : 'Vacía la captura para usar las bases',
            ),
          ),
        ],
        OutlinedButton.icon(
          onPressed: vm.busy ? null : () => guide(),
          icon: const Icon(Icons.edit_outlined),
          label: const Text('Captura guiada por proveedor'),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Captura nacional simplificada'),
          subtitle: const Text(
            'Convierte 10 columnas en el formato de 54 campos.',
          ),
          value: vm.domestic,
          onChanged: vm.busy
              ? null
              : (v) {
                  vm.domestic = v;
                  vm.resetOutput();
                },
        ),
        const SizedBox(height: 10),
      ],
      Text(
        diot
            ? vm.domestic
                  ? 'Pega una fila por proveedor nacional con tabulaciones o |. En orden, indica operación, RFC, base al 16 %, descuentos al 16 %, IVA acreditable, IVA no acreditable, exentos, base al 0 %, no objeto nacional y manifiesto (01 o 02). Conserva vacíos los importes que no apliquen.'
                  : 'Pega 54 columnas por proveedor, sin encabezados. Separa los campos con tabulaciones o |. Conserva los campos vacíos.'
            : 'Pega hasta 5,000 filas sin numerar. Usa solo RFC o tres columnas separadas por tabulaciones o |.',
      ),
      const SizedBox(height: 12),
      editor(
        diot
            ? vm.domestic
                  ? 'Operación | RFC | Base 16 % | … | Manifiesto'
                  : 'Tipo | Operación | RFC | … | Manifiesto'
            : 'RFC | Nombre o razón social | Código postal',
      ),
      if (widget.sandbox)
        TextButton(
          onPressed: vm.busy
              ? null
              : () async {
                  if (input.text.isNotEmpty && !await guard.confirm(context)) {
                    return;
                  }
                  if (!mounted) return;
                  guard.update(input, true);
                  input.text = diot
                      ? vm.domestic
                            ? '02|AAA010101AAA|25000||4000|||||01'
                            : ([
                                      '04',
                                      '02',
                                      'AAA010101AAA',
                                      ...List.filled(50, ''),
                                      '01',
                                    ]
                                    ..[11] = '25000'
                                    ..[21] = '4000')
                                  .join('|')
                      : 'AAA010101AAA|EMPRESA DEMO|01000';
                  vm.resetOutput();
                },
          child: const Text('Usar ejemplo ficticio'),
        ),
      const SizedBox(height: 12),
      FilledButton(
        onPressed: vm.busy ? null : () => vm.execute(input.text),
        child: const Text('Revisar estructura'),
      ),
      const SizedBox(height: 14),
      Hint(
        diot
            ? 'Revisión preliminar. No calcula impuestos ni comprueba todas las reglas fiscales. Verifica el TXT en la plataforma DIOT antes de presentar.'
            : 'Se comprueba el formato y se numeran los registros. La inscripción y los datos del contribuyente se verifican en el portal oficial.',
      ),
    ];
  }

  List<Widget> certificates() {
    final entries = vm.certs.entries.toList()
      ..sort((a, b) => a.value.end.compareTo(b.value.end));
    return [
      Text('Vencimientos', style: context.type.titleLarge),
      const SizedBox(height: 10),
      const Text(
        'Importa certificados públicos .cer para ordenarlos por fecha. La lista se borra al salir de Datos. No se comprueba la revocación.',
      ),
      const SizedBox(height: 14),
      FilledButton.icon(
        onPressed: vm.busy ? null : vm.addCertificate,
        icon: const Icon(Icons.add),
        label: const Text('Agregar certificado'),
      ),
      if (!widget.sandbox) ...[
        const SizedBox(height: 20),
        TextField(
          controller: input,
          enabled: !vm.busy,
          maxLength: 20,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Número de serie del SAT',
            helperText: 'Solo se envía el número al repositorio del SAT.',
            helperMaxLines: 2,
            border: OutlineInputBorder(),
          ),
        ),
        OutlinedButton.icon(
          onPressed: vm.busy ? null : () => vm.retrieve(input.text.trim()),
          icon: const Icon(Icons.cloud_download_outlined),
          label: Text(
            kIsWeb ? 'Descargar .cer del SAT' : 'Consultar certificado público',
          ),
        ),
      ],
      if (!widget.sandbox) ...[
        const SizedBox(height: 12),
        const Text(
          'Para buscar por RFC o número de serie, abre el portal del SAT y resuelve el código de la imagen. La app no transfiere tu captura al abrirlo.',
        ),
        TextButton.icon(
          onPressed: vm.busy ? null : vm.openRecovery,
          icon: const Icon(Icons.open_in_new),
          label: const Text('Recuperar certificados en el SAT'),
        ),
      ],
      for (final entry in entries)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: IconButton(
            tooltip: 'Guardar .cer',
            onPressed: vm.busy ? null : () => vm.saveCertificate(entry.value),
            icon: const Icon(Icons.download),
          ),
          title: Text(
            entry.value.rfc.isEmpty ? entry.value.name : entry.value.rfc,
          ),

          subtitle: Text(
            '${entry.value.number}\n${entry.value.valid ? "En periodo de vigencia" : "Fuera de vigencia"} · ${entry.value.end.toLocal().toString().split(" ").first}',
          ),
          trailing: IconButton(
            tooltip: 'Quitar certificado',
            onPressed: () {
              vm.certs.remove(entry.key);
              vm.update();
            },
            icon: const Icon(Icons.close),
          ),
        ),
    ];
  }

  List<Widget> demo() {
    final state = vm.demo.stage;
    return [
      DownloadRequestPanel(widget.sandbox, vm.receipt),
      PackagePanel(vm),
      const Divider(height: 36),
      Text('Descarga masiva', style: context.type.titleLarge),
      const SizedBox(height: 14),
      if (!widget.sandbox)
        const Hint(
          'El servicio real requiere e.firma. No se solicitan credenciales. Activa Sandbox arriba para ensayar la descarga local.',
        )
      else ...[
        const Hint(
          'Simulación local. Genera dos XML parciales ficticios en un ZIP sin validez fiscal. No se conecta al SAT.',
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Retenciones'),
          subtitle: Text(
            vm.demo.withholding ? 'XML de retenciones' : 'XML de CFDI',
          ),
          value: vm.demo.withholding,
          onChanged: state != DownloadStage.ready || vm.busy
              ? null
              : (v) {
                  vm.demo.withholding = v;
                  vm.update();
                },
        ),
        LinearProgressIndicator(value: state.index / 4),
        const SizedBox(height: 14),
        Text(
          [
            'Prepara la solicitud',
            'Solicitud registrada',
            'Procesando paquete',
            'Paquete disponible',
            'Paquete generado',
          ][state.index],
          style: context.type.titleMedium,
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: vm.busy ? null : vm.nextDownload,
          child: Text(
            [
              'Solicitar ejemplo',
              'Consultar avance',
              'Verificar paquete',
              'Guardar ZIP de prueba',
              'Nueva simulación',
            ][state.index],
          ),
        ),
      ],
    ];
  }
}
