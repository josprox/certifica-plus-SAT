import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../shared/components.dart';
import '../domain/simulation.dart';
import 'data_model.dart';
import 'download_batch_panel.dart';

class PackagePanel extends StatelessWidget {
  const PackagePanel(this.vm, {super.key});
  final DataModel vm;
  @override
  Widget build(BuildContext context) {
    final data = vm.packages;
    final ready =
        vm.demo.stage == DownloadStage.available ||
        vm.demo.stage == DownloadStage.saved;
    final results = <String, int>{};
    final review = <String>[];
    for (final id in data.ids) {
      final status = data.outcome(id);
      results.update(status, (n) => n + 1, ifAbsent: () => 1);
      if (review.length < 5 &&
          {
            'Revisar datos',
            'Sin RFC para comparar',
            'Duplicado con diferencias',
          }.contains(status)) {
        final reason = data.differences(id);
        review.add('$id · ${reason.isEmpty ? status : reason}');
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Conciliar paquetes', style: context.type.titleLarge),
        const SizedBox(height: 10),
        const Text(
          'Agrega un ZIP, XML o TXT de CFDI o retenciones. Se comparan UUID, RFC e importe. Para retenciones, el TXT debe incluir MontoOp y MontoRet. Máximo 32 MB por archivo.',
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: vm.busy || vm.batch != null
                  ? null
                  : () => vm.importPackage(),
              icon: const Icon(Icons.file_open_outlined),
              label: const Text('Agregar archivo'),
            ),
            OutlinedButton(
              onPressed: vm.busy || vm.batch != null
                  ? null
                  : () => vm.importResponse(),
              child: const Text('Abrir respuesta del SAT'),
            ),
            if (vm.sandbox && vm.batch == null) ...[
              OutlinedButton(
                onPressed: vm.busy
                    ? null
                    : () => vm.importPackage(sample: true, metadata: true),
                child: const Text('Metadatos de ejemplo'),
              ),
              if (vm.batch == null)
                OutlinedButton(
                  onPressed: vm.busy ? null : () => vm.startBatch(sample: true),
                  child: const Text('Probar dos entregas'),
                ),
              if (ready)
                OutlinedButton(
                  onPressed: vm.busy
                      ? null
                      : () => vm.importPackage(sample: true),
                  child: const Text('Usar paquete generado'),
                ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        const Text(
          'Si ya tienes una respuesta XML de descarga masiva, puedes leer su estado o agregar el ZIP incluido. El análisis es local y no confirma la autenticidad ni el estado actual.',
        ),
        if (vm.batch != null) DownloadBatchPanel(vm),
        if (vm.receipt case final receipt?) ...[
          const SizedBox(height: 12),
          SelectionArea(child: Text(receipt.summary)),
          if (receipt.expected != null)
            FilledButton(
              onPressed: vm.busy || vm.batch != null
                  ? null
                  : () => vm.startBatch(),
              child: Text(
                vm.batch == null
                    ? 'Revisar entregas de esta solicitud'
                    : 'Cierra la revisión anterior para comenzar',
              ),
            ),
          if (receipt.ids.isNotEmpty)
            SizedBox(
              height: 130,
              child: ListView.builder(
                itemCount: receipt.ids.length,
                itemBuilder: (_, i) =>
                    SelectionArea(child: Text(receipt.ids[i])),
              ),
            ),
          if (data.length == 0)
            TextButton(
              onPressed: vm.busy ? null : vm.clearPackages,
              child: const Text('Quitar respuesta'),
            ),
        ],
        if (data.length > 0) ...[
          const SizedBox(height: 16),
          Text(
            '${data.xml.length} XML · ${data.metadata.length} registros de metadatos · ${data.duplicates} duplicados',
            style: context.type.titleMedium,
          ),
          const SizedBox(height: 10),
          for (final item in results.entries)
            Text('${item.key} · ${item.value}'),
          if (review.isNotEmpty)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Diferencias por UUID'),
              subtitle: const Text(
                'Hasta cinco casos. Guarda la conciliación para ver todos.',
              ),
              children: [
                for (final line in review)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: SelectableText(line),
                  ),
              ],
            ),
          if (data.xml.values.any((row) => row.retention) ||
              data.metadata.values.any((row) => row.retention))
            const Hint(
              'Las retenciones se agrupan por el periodo declarado en el XML. Sin RFC del receptor, el cruce queda pendiente. Las diferencias se detallan en la conciliación.',
            ),
          const SizedBox(height: 12),
          const Hint(
            'El estado procede del TXT. No se consultó al SAT ni se verificaron sellos. Se conserva el primer registro de cada origen y se señalan diferencias.',
          ),
          const Text(
            'El resumen de CFDI usa la fecha de emisión y separa emisor, receptor, moneda, tipo y estado del TXT. No calcula impuestos ni presenta declaraciones.',
          ),
          Wrap(
            spacing: 12,
            children: [
              TextButton.icon(
                onPressed: vm.busy ? null : vm.exportPackages,
                icon: const Icon(Icons.download),
                label: const Text('Guardar conciliación'),
              ),
              if (data.xml.isNotEmpty)
                TextButton.icon(
                  onPressed: vm.busy ? null : vm.exportWorksheet,
                  icon: const Icon(Icons.calendar_month_outlined),
                  label: const Text('Resumen mensual y anual'),
                ),
              TextButton(
                onPressed: vm.busy ? null : vm.clearPackages,
                child: const Text('Vaciar registros'),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
