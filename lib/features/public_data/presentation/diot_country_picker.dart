import 'package:material_ui/material_ui.dart';

import '../domain/diot_countries.dart';

class DiotCountryPicker extends StatefulWidget {
  const DiotCountryPicker({super.key});
  @override
  State<DiotCountryPicker> createState() => _DiotCountryPickerState();
}

class _DiotCountryPickerState extends State<DiotCountryPicker> {
  String query = '';
  static String normalize(String text) => text
      .trim()
      .toLowerCase()
      .replaceAll('á', 'a')
      .replaceAll('é', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ú', 'u')
      .replaceAll('ñ', 'n')
      .replaceAll('ü', 'u');
  static final sorted = diotCountries.entries.toList()
    ..sort((a, b) => normalize(a.value).compareTo(normalize(b.value)));
  @override
  Widget build(BuildContext context) {
    final matches = sorted
        .where((e) => normalize('${e.key} ${e.value}').contains(query))
        .toList();
    return Dialog(
      insetPadding: const EdgeInsets.all(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 510, maxHeight: 560),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              TextField(
                autofocus: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: const InputDecoration(
                  labelText: 'País o clave',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (s) => setState(() => query = normalize(s)),
              ),
              Expanded(
                child: matches.isEmpty
                    ? const Center(child: Text('Sin coincidencias'))
                    : ListView.builder(
                        key: ValueKey(query),
                        itemCount: matches.length,
                        itemBuilder: (context, i) {
                          final e = matches[i];
                          return ListTile(
                            title: Text(e.value),
                            leading: Text(e.key),
                            onTap: () => Navigator.pop(context, e.key),
                          );
                        },
                      ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancelar'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
