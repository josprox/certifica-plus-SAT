import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../shared/capture_guard.dart';
import '../../../shared/components.dart';
import '../domain/guided_invoice.dart';

class GuidedForm extends StatefulWidget {
  const GuidedForm({
    super.key,
    required this.busy,
    required this.changed,
    required this.create,
  });
  final bool busy;
  final VoidCallback changed;
  final ValueChanged<String> create;
  @override
  State<GuidedForm> createState() => _GuidedFormState();
}

class _GuidedFormState extends State<GuidedForm> {
  final values = <String, String>{};
  final lines = <int, Vat?>{0: null};
  final selections = <int, Set<Withholding>>{};
  int next = 1;
  String? method, error;
  PreparedInvoice? prepared;
  String getValue(String key) => values[key]?.trim() ?? '';
  void changed() {
    widget.changed();
    final guard = context.getInheritedWidgetOfExactType<CaptureScope>()?.guard;
    guard?.update(
      this,
      values.values.any((s) => s.isNotEmpty) ||
          method != null ||
          lines.values.any((v) => v != null),
    );
    setState(() {
      prepared = null;
      error = null;
    });
  }

  InvoiceLine line(int id) => InvoiceLine(
    getValue('${id}producto'),
    getValue('${id}unidad').toUpperCase(),
    getValue('${id}descripcion'),
    getValue('${id}cantidad'),
    getValue('${id}precio'),
    lines[id],
    withhold: selections[id] ?? const {},
    discount: getValue('${id}descuento'),
  );
  Widget preview(int id) {
    final item = line(id);
    if (item.quantity.isEmpty || item.price.isEmpty || item.vat == null) {
      return const SizedBox.shrink();
    }
    try {
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Text(item.preview, style: context.type.titleSmall),
      );
    } on FormatException catch (e) {
      return Hint(e.message, error: true);
    }
  }

  void submit() {
    Party party(String prefix) => (
      rfc: getValue('${prefix}RFC').toUpperCase(),
      name: getValue('${prefix}Nombre'),
      regime: getValue('${prefix}Regimen'),
      postal: getValue('${prefix}CP'),
    );
    try {
      final data = guidedInvoice(
        issuer: party('e'),
        recipient: party('r'),
        usage: getValue('uso').toUpperCase(),
        method: method ?? '',
        payment: getValue('forma'),
        items: [for (final id in lines.keys) line(id)],
        date: DateTime.now(),
      );
      setState(() {
        prepared = data;
        error = null;
      });
      widget.create(data.json);
    } on FormatException catch (e) {
      setState(() => error = e.message);
    }
  }

  Widget field(String key, String label, {String? hint, bool number = false}) =>
      TextFormField(
        key: ValueKey(key),
        initialValue: values[key],
        enabled: !widget.busy,
        autocorrect: false,
        enableSuggestions: false,
        keyboardType: number
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.text,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          border: const OutlineInputBorder(),
        ),
        onChanged: (value) {
          values[key] = value;
          changed();
        },
      );
  Widget pair(Widget left, Widget right) => LayoutBuilder(
    builder: (_, c) => c.maxWidth >= 530
        ? Row(
            children: [
              Expanded(child: left),
              const SizedBox(width: 12),
              Expanded(child: right),
            ],
          )
        : Column(children: [left, const SizedBox(height: 12), right]),
  );
  List<Widget> person(String id, String label) => [
    Text(label, style: context.type.titleMedium),
    const SizedBox(height: 12),
    pair(
      field('${id}RFC', 'RFC'),
      field('${id}Nombre', 'Nombre o razón social'),
    ),
    const SizedBox(height: 12),
    pair(
      field('${id}Regimen', 'Clave de régimen', number: true),
      field(
        '${id}CP',
        id == 'e' ? 'CP de expedición' : 'CP fiscal',
        number: true,
      ),
    ),
    const SizedBox(height: 18),
  ];
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text(
        'Ingreso nacional en pesos. Selecciona las retenciones solo si corresponden a tu operación. Usa punto decimal y hasta seis decimales en cantidad y precio. El descuento se aplica al concepto completo antes del IVA.',
      ),
      const SizedBox(height: 16),
      ...person('e', 'Emisor'),
      ...person('r', 'Receptor'),
      pair(
        field('uso', 'Uso del CFDI', hint: 'Ej. G03'),
        DropdownButtonFormField<String>(
          decoration: const InputDecoration(
            labelText: 'Método de pago',
            border: OutlineInputBorder(),
          ),
          items: const [
            DropdownMenuItem(value: 'PUE', child: Text('PUE · Una exhibición')),
            DropdownMenuItem(
              value: 'PPD',
              child: Text('PPD · Diferido o parcial'),
            ),
          ],
          isExpanded: true,
          onChanged: widget.busy
              ? null
              : (v) {
                  method = v;
                  changed();
                },
        ),
      ),
      if (method == 'PUE') ...[
        const SizedBox(height: 12),
        field('forma', 'Clave de forma de pago', hint: 'Ej. 03', number: true),
      ],
      for (final (i, id) in lines.keys.indexed)
        KeyedSubtree(
          key: ValueKey(id),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Divider(height: 30),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Concepto ${i + 1}',
                      style: context.type.titleMedium,
                    ),
                  ),
                  if (lines.length > 1)
                    IconButton(
                      tooltip: 'Quitar concepto ${i + 1}',
                      onPressed: widget.busy
                          ? null
                          : () {
                              lines.remove(id);
                              selections.remove(id);
                              values.removeWhere(
                                (k, v) => RegExp('^$id[a-z]').hasMatch(k),
                              );
                              changed();
                            },
                      icon: const Icon(Icons.delete_outline),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              field('${id}descripcion', 'Descripción'),
              const SizedBox(height: 12),
              pair(
                field(
                  '${id}producto',
                  'Clave de producto o servicio',
                  number: true,
                ),
                field('${id}unidad', 'Clave de unidad', hint: 'Ej. E48'),
              ),
              const SizedBox(height: 12),
              pair(
                field('${id}cantidad', 'Cantidad', number: true),
                field('${id}precio', 'Precio unitario sin IVA', number: true),
              ),
              const SizedBox(height: 12),
              field(
                '${id}descuento',
                'Descuento en pesos (opcional)',
                hint: 'Ej. 12.50',
                number: true,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<Vat>(
                initialValue: lines[id],
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Tratamiento de IVA',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final v in Vat.values)
                    DropdownMenuItem(value: v, child: Text(v.label)),
                ],
                onChanged: widget.busy
                    ? null
                    : (v) {
                        if (v == Vat.onlyIsr || v == Vat.outside) {
                          selections.remove(id);
                        }
                        if (v != Vat.standard) {
                          selections[id]?.remove(Withholding.iva);
                        }
                        lines[id] = v;
                        changed();
                      },
              ),
              if ({Vat.standard, Vat.exempt, Vat.zero}.contains(lines[id]))
                for (final w in Withholding.values)
                  if (w == Withholding.isr || lines[id] == Vat.standard)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(w.label),
                      value: selections[id]?.contains(w) ?? false,
                      onChanged: widget.busy
                          ? null
                          : (enabled) {
                              final current = selections.putIfAbsent(
                                id,
                                () => <Withholding>{},
                              );
                              if (enabled == true) {
                                current.add(w);
                              } else {
                                current.remove(w);
                              }
                              changed();
                            },
                    ),
              preview(id),
            ],
          ),
        ),
      TextButton.icon(
        onPressed: widget.busy
            ? null
            : () {
                lines[next++] = null;
                changed();
              },
        icon: const Icon(Icons.add),
        label: const Text('Agregar concepto'),
      ),
      if (error != null) Hint(error!, error: true),
      if (prepared case final p?)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Text(
            'Subtotal \$${p.subtotal}  ·  Descuento \$${p.discount}  ·  IVA \$${p.taxes}  ·  Retenciones \$${p.retained}  ·  Total \$${p.total} MXN',
            style: context.type.titleMedium,
          ),
        ),
      FilledButton(
        onPressed: widget.busy ? null : submit,
        child: const Text('Calcular y preparar borrador'),
      ),
    ],
  );
}
