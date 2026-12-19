import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import 'data_model.dart';

class DownloadBatchPanel extends StatelessWidget {
  const DownloadBatchPanel(this.vm, {super.key});
  final DataModel vm;
  Future<void> _close(BuildContext context) async {
    final batch = vm.batch!;
    if (batch.received > 0 &&
        await showDialog<bool>(
              context: context,
              builder: (dialog) => AlertDialog(
                title: const Text('¿Cerrar la revisión?'),
                content: const Text(
                  'Se quitarán las entregas de esta lista. Se conservan los archivos originales y la conciliación anterior.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialog),
                    child: const Text('Volver'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(dialog, true),
                    child: const Text('Cerrar revisión'),
                  ),
                ],
              ),
            ) !=
            true) {
      return;
    }
    if (context.mounted && batch == vm.batch) vm.closeBatch();
  }

  @override
  Widget build(BuildContext context) {
    final batch = vm.batch!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 28),
        Text(
          vm.batchDemo ? 'Revisión de ejemplo' : 'Revisión de entregas',
          style: context.type.titleMedium,
        ),
        const SizedBox(height: 8),
        Text(
          '${batch.received} de ${batch.ids.length} paquetes · ${batch.count} de ${batch.expected} UUID únicos',
        ),
        const SizedBox(height: 8),
        LinearProgressIndicator(value: batch.received / batch.ids.length),
        const SizedBox(height: 8),
        Text(batch.status),
        Text(
          vm.batchDemo
              ? 'Agrega los dos paquetes ficticios para revisar los recuentos.'
              : 'Asocia cada identificador con su ZIP o XML de entrega. La asociación es manual. Que las cantidades coincidan no demuestra que el paquete pertenezca a esta solicitud.',
        ),
        SizedBox(
          height: batch.ids.length == 1 ? 94 : 188,
          child: ListView.builder(
            primary: false,
            itemCount: batch.ids.length,
            itemBuilder: (context, i) {
              final id = batch.ids[i];
              final count = batch.size(id);
              return Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SelectableText(id),
                        Text(
                          count == null
                              ? 'Pendiente · paquete ${i + 1}'
                              : count == 1
                              ? '1 registro'
                              : '$count registros',
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: count == null
                        ? 'Asociar paquete ${i + 1}'
                        : 'Quitar paquete ${i + 1}',
                    onPressed: vm.busy
                        ? null
                        : count == null
                        ? () => vm.attachDelivery(id)
                        : () => vm.detachDelivery(id),
                    icon: Icon(
                      count == null
                          ? Icons.attach_file
                          : Icons.remove_circle_outline,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            FilledButton(
              onPressed: vm.busy || !batch.complete ? null : vm.reconcileBatch,
              child: const Text('Agregar a la conciliación'),
            ),
            OutlinedButton(
              onPressed: vm.busy ? null : vm.saveBatch,
              child: const Text('Guardar control de paquetes'),
            ),
            TextButton(
              onPressed: vm.busy ? null : () => _close(context),
              child: const Text('Cerrar revisión'),
            ),
          ],
        ),
        const Divider(height: 28),
      ],
    );
  }
}
