import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../shared/capture_guard.dart';
import '../domain/batch.dart';
import '../domain/diot_countries.dart';
import 'diot_country_picker.dart';

const _types = {'04': 'Nacional', '05': 'Extranjero', '15': 'Global'};
const _operations = {
  '02': 'Enajenación de bienes',
  '03': 'Servicios profesionales',
  '06': 'Uso o goce temporal',
  '07': 'Importación de bienes o servicios',
  '08': 'Transferencia virtual',
  '85': 'Otros',
  '87': 'Operaciones globales',
};
const _zones = [
  'Frontera norte',
  'Frontera sur',
  'Tasa del 16 %',
  'Aduana · tangibles al 16 %',
  'Intangibles y servicios importados al 16 %',
];

class DiotEditor extends StatefulWidget {
  const DiotEditor(this.rows, {super.key});
  final List<List<String>> rows;
  @override
  State<DiotEditor> createState() => _DiotEditorState();
}

class _DiotEditorState extends State<DiotEditor> {
  static List<String> blank() => List.filled(54, '')..[0] = '04';
  late final rows = widget.rows.isEmpty
      ? [blank()]
      : [for (final r in widget.rows) List.of(r)];
  final guard = CaptureGuard();
  int index = 0;
  List<String> get row => rows[index];
  String? error;
  Future<void> cancel() async {
    if (await guard.confirm(context) && mounted) Navigator.pop(context);
  }

  void select(int i) {
    FocusScope.of(context).unfocus();
    setState(() {
      index = i;
      error = null;
    });
  }

  void change(int n, String v) {
    guard.update(this, true);
    setState(() {
      row[n - 1] = v;
      error = null;
    });
  }

  Future<void> remove() async {
    if (await showDialog<bool>(
              context: context,
              builder: (c) => AlertDialog(
                title: Text('¿Quitar el registro ${index + 1}?'),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(c),
                    child: const Text('Conservar'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(c, true),
                    child: const Text('Quitar registro'),
                  ),
                ],
              ),
            ) !=
            true ||
        !mounted) {
      return;
    }
    guard.update(this, true);
    rows.removeAt(index);
    if (rows.isEmpty) {
      Navigator.pop(context, '');
      return;
    }
    select(index >= rows.length ? rows.length - 1 : index);
  }

  void apply() {
    for (final (i, r) in rows.indexed) {
      try {
        validateDiotRow(r.map((v) => v.trim()).toList(), i);
      } on FormatException catch (e) {
        select(i);
        setState(() => error = e.message);
        return;
      }
    }
    Navigator.pop(context, rows.map((r) => r.join('|')).join('\r\n'));
  }

  Widget choice(int n, String label, Map<String, String> options) {
    final value = row[n - 1];
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: DropdownButtonFormField<String>(
        key: ValueKey((n, value, options.containsKey(value))),
        isExpanded: true,
        initialValue: value.isEmpty ? null : value,
        decoration: InputDecoration(
          labelText: '$n · $label',
          border: const OutlineInputBorder(),
        ),
        items: [
          for (final e in options.entries)
            DropdownMenuItem(
              value: e.key,
              child: Text(
                '${e.key} · ${e.value}',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          if (value.isNotEmpty && !options.containsKey(value))
            DropdownMenuItem(
              value: value,
              enabled: false,
              child: Text('$value · Revisar', overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (v) {
          if (v != null) change(n, v);
        },
      ),
    );
  }

  Widget field(int n, String label) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: TextFormField(
      key: ValueKey(n),
      initialValue: row[n - 1],
      autocorrect: false,
      enableSuggestions: false,
      inputFormatters: [
        TextInputFormatter.withFunction(
          (old, next) => next.text.contains(RegExp(r'[|\t\n\r]')) ? old : next,
        ),
      ],
      keyboardType: n >= 8 ? TextInputType.number : TextInputType.text,
      decoration: InputDecoration(
        labelText: '$n · $label',
        border: const OutlineInputBorder(),
      ),
      onChanged: (v) => change(n, v),
    ),
  );
  Widget group(String title, int start, List<String> labels) {
    final filled = row
        .skip(start - 1)
        .take(labels.length)
        .where((v) => v.isNotEmpty)
        .length;
    return ExpansionTile(
      key: ValueKey(start),
      tilePadding: EdgeInsets.zero,
      title: Text(title),
      subtitle: Text('$filled de ${labels.length} importes capturados'),
      initiallyExpanded: filled > 0,
      children: [
        const SizedBox(height: 10),
        for (final (i, label) in labels.indexed) field(start + i, label),
      ],
    );
  }

  Widget amounts(int start, String title, List<String> labels) => ExpansionTile(
    key: ValueKey(start),
    tilePadding: EdgeInsets.zero,
    title: Text(title),
    initiallyExpanded: row
        .skip(start - 1)
        .take(5 * labels.length)
        .any((v) => v.isNotEmpty),
    children: [
      for (final (i, zone) in _zones.indexed)
        group(zone, start + i * labels.length, labels),
    ],
  );
  @override
  Widget build(BuildContext context) {
    final small = MediaQuery.sizeOf(context).width < 600;
    final content = SafeArea(
      child: Padding(
        padding: EdgeInsets.all(small ? 12 : 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Proveedor ${index + 1} de ${rows.length}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'Anterior',
                  onPressed: index == 0 ? null : () => select(index - 1),
                  icon: const Icon(Icons.chevron_left),
                ),
                IconButton(
                  tooltip: 'Siguiente',
                  onPressed: index == rows.length - 1
                      ? null
                      : () => select(index + 1),
                  icon: const Icon(Icons.chevron_right),
                ),
                IconButton(
                  tooltip: 'Añadir proveedor',
                  onPressed: () {
                    rows.add(blank());
                    guard.update(this, true);
                    select(rows.length - 1);
                  },
                  icon: const Icon(Icons.add),
                ),
                IconButton(
                  tooltip: 'Quitar proveedor',
                  onPressed: remove,
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
            const Divider(),
            Expanded(
              child: SingleChildScrollView(
                key: ObjectKey(row),
                primary: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 10),
                    choice(1, 'Tipo de tercero', _types),
                    choice(2, 'Operación', {
                      for (final k
                          in diotOperations[row.first] ?? const <String>{})
                        k: _operations[k]!,
                    }),
                    field(
                      3,
                      row.first == '05'
                          ? 'RFC opcional'
                          : row.first == '15'
                          ? 'RFC global XAXX010101000'
                          : 'RFC',
                    ),
                    if (row.first == '05' ||
                        row.skip(3).take(4).any((v) => v.isNotEmpty)) ...[
                      field(4, 'Identificación fiscal'),
                      field(5, 'Nombre del extranjero'),
                      if (row.first == '05')
                        Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: OutlinedButton.icon(
                            key: const ValueKey(6),
                            onPressed: () async {
                              final result = await showDialog<String>(
                                context: context,
                                builder: (_) => const DiotCountryPicker(),
                              );
                              if (mounted && result != null) change(6, result);
                            },
                            icon: const Icon(Icons.search),
                            label: Text(
                              row[5].isEmpty
                                  ? '6 · Elegir país'
                                  : '6 · ${row[5]} · ${diotCountries[row[5]] ?? "Revisar"}',
                            ),
                          ),
                        )
                      else
                        field(6, 'País · dejar vacío'),
                      if (row[5] == 'ZZZ' || row[6].isNotEmpty)
                        field(7, 'Jurisdicción solo para ZZZ'),
                    ],
                    const Text(
                      '¿Se dio efecto fiscal a los comprobantes de este proveedor?',
                    ),
                    const SizedBox(height: 12),
                    choice(54, 'Manifiesto', const {'01': 'Sí', '02': 'No'}),
                    const Text(
                      'Importes en pesos enteros. Deja en blanco los campos que no correspondan.',
                    ),
                    amounts(8, 'Actos o actividades', [
                      'Pagado',
                      'Devoluciones y descuentos',
                    ]),
                    amounts(18, 'IVA acreditable', [
                      'Actividades gravadas',
                      'Con proporción',
                    ]),
                    amounts(28, 'IVA no acreditable', [
                      'Con proporción',
                      'Sin requisitos',
                      'Actividades exentas',
                      'No objeto',
                    ]),
                    group('Retenciones y otros datos', 48, [
                      'IVA retenido',
                      'Importación exenta',
                      'Exentos',
                      'Tasa del 0 %',
                      'No objeto nacional',
                      'No objeto sin establecimiento',
                    ]),
                  ],
                ),
              ),
            ),
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              children: [
                TextButton(onPressed: cancel, child: const Text('Cancelar')),
                FilledButton(
                  onPressed: apply,
                  child: const Text('Aplicar captura'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) cancel();
      },
      child: small
          ? Dialog.fullscreen(child: content)
          : Dialog(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: 640,
                  maxHeight: 740,
                ),
                child: content,
              ),
            ),
    );
  }
}
