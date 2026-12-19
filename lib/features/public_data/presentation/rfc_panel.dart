import 'package:material_ui/material_ui.dart';

import '../../../core/validators/rfc_calculator.dart';
import '../../../shared/components.dart';
import '../../../shared/capture_guard.dart';

class RfcPanel extends StatefulWidget {
  const RfcPanel({super.key});
  @override
  State<RfcPanel> createState() => _RfcPanelState();
}

class _RfcPanelState extends State<RfcPanel> {
  final fields = List.generate(5, (_) => TextEditingController());
  String? message;
  bool error = false;
  @override
  void dispose() {
    for (final f in fields) {
      f.dispose();
    }
    super.dispose();
  }

  void run(bool digit) {
    try {
      final code = fields.last.text.trim().toUpperCase();
      final result = digit
          ? (rfcChecksum(code)
                ? 'Formato y dígito correctos'
                : 'Revisa el formato, la fecha y el dígito verificador.')
          : estimateRfc(
              fields[0].text,
              fields[1].text,
              fields[2].text,
              fields[3].text,
            );
      setState(() {
        error = digit && !rfcChecksum(code);
        message = result;
      });
    } on FormatException catch (e) {
      setState(() {
        message = e.message;
        error = true;
      });
    }
  }

  Widget field(int i, String label) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextField(
      controller: fields[i],
      autocorrect: false,
      enableSuggestions: false,
      onChanged: (_) {
        CaptureScope.edit(context, fields[i]);
        setState(() => message = null);
      },
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
    ),
  );
  @override
  Widget build(BuildContext context) => ExpansionTile(
    tilePadding: EdgeInsets.zero,
    title: const Text('Calcular o revisar un RFC'),
    subtitle: const Text(
      'Cálculo local orientativo. La inscripción se confirma en el SAT.',
    ),
    children: [
      field(0, 'Nombre(s)'),
      field(1, 'Primer apellido'),
      field(2, 'Segundo apellido'),
      field(3, 'Nacimiento · DD/MM/AAAA'),
      OutlinedButton(
        onPressed: () => run(false),
        child: const Text('Estimar RFC de persona física'),
      ),
      const Divider(height: 26),
      field(4, 'RFC de persona física o moral'),
      OutlinedButton(
        onPressed: () => run(true),
        child: const Text('Revisar dígito verificador'),
      ),
      if (message != null)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: error ? Hint(message!, error: true) : SelectableText(message!),
        ),
    ],
  );
}
