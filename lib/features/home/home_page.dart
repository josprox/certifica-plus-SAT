import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../shared/components.dart';
import '../certifica/presentation/catalog.dart';
import 'hero.dart';

class HomePage extends StatelessWidget {
  final VoidCallback onCatalog;
  final ValueChanged<Procedure> onOpen;
  const HomePage({super.key, required this.onCatalog, required this.onOpen});
  @override
  Widget build(BuildContext context) => PageBody([
    Text('Inicio', style: context.type.headlineMedium),
    const SizedBox(height: 16),
    RenewalBanner(onTap: () => onOpen(renewal)),
    const SizedBox(height: 24),
    Row(
      children: [
        Expanded(child: Text('Trámites', style: context.type.titleLarge)),
        TextButton.icon(
          onPressed: onCatalog,
          iconAlignment: IconAlignment.end,
          label: const Text('Ver todos'),
          icon: const Icon(Icons.arrow_forward_rounded, size: 18),
        ),
      ],
    ),
    const SizedBox(height: 10),
    ProcedureList(procedures.where((p) => p != renewal).toList(), onOpen),
    const SizedBox(height: 20),
    const Hint(
      'Aplicación independiente. Los archivos se preparan en tu dispositivo. La aceptación del trámite y la emisión o revocación del certificado corresponden al SAT.',
      icon: Icons.shield_outlined,
    ),
  ]);
}

class CatalogPage extends StatefulWidget {
  final ValueChanged<Procedure> onOpen;
  const CatalogPage({super.key, required this.onOpen});
  @override
  State<CatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends State<CatalogPage> {
  final query = TextEditingController();
  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  String normalize(String s) => s
      .toLowerCase()
      .replaceAll('á', 'a')
      .replaceAll('é', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ú', 'u')
      .replaceAll('.', '')
      .trim();
  @override
  Widget build(BuildContext context) {
    final results = procedures
        .where(
          (p) =>
              normalize('${p.title} ${p.description} ${p.output}')
                  .contains(normalize(query.text)),
        )
        .toList();
    return PageBody([
      Text('Todos los trámites', style: context.type.headlineMedium),
      const SizedBox(height: 20),
      TextField(
        controller: query,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          prefixIcon: const Icon(Icons.search_rounded),
          hintText: 'Buscar por trámite o extensión',
          suffixIcon: query.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Limpiar búsqueda',
                  onPressed: () => setState(query.clear),
                  icon: const Icon(Icons.close),
                ),
        ),
      ),
      const SizedBox(height: 22),
      if (results.isEmpty)
        const Hint(
          'No hay coincidencias. Prueba con «sellos», «.ren» o «SAT ID».',
        )
      else
        ProcedureList(results, widget.onOpen),
    ]);
  }
}

class ProcedureList extends StatelessWidget {
  final List<Procedure> entries;
  final ValueChanged<Procedure> onOpen;
  const ProcedureList(this.entries, this.onOpen, {super.key});
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final cols = box.maxWidth >= 940
          ? 3
          : box.maxWidth >= 620
          ? 2
          : 1;
      final vertical = cols == 3;
      final c = context.colors;
      return Column(
        children: [
          for (int start = 0; start < entries.length; start += cols)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (int i = start; i < start + cols; i++) ...[
                      if (i > start) const SizedBox(width: 12),
                      Expanded(
                        child: i >= entries.length
                            ? const SizedBox.shrink()
                            : Builder(
                                builder: (_) {
                                  final p = entries[i];
                                  final icon = IconTile(p.icon, p.color);
                                  final next = Icon(
                                    p.external
                                        ? Icons.north_east_rounded
                                        : Icons.arrow_forward_rounded,
                                    size: 19,
                                    color: c.onSurfaceVariant,
                                  );
                                  final label = Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        p.title,
                                        style: context.type.titleMedium,
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        p.description,
                                        style: context.type.bodySmall!.copyWith(
                                          fontSize: 13,
                                          color: c.onSurfaceVariant,
                                          height: 1.45,
                                        ),
                                      ),
                                    ],
                                  );
                                  return Material(
                                    color: c.surfaceContainerLow,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(18),
                                      side: BorderSide(
                                        color: c.outlineVariant.withValues(
                                          alpha: .7,
                                        ),
                                      ),
                                    ),
                                    clipBehavior: Clip.antiAlias,
                                    child: InkWell(
                                      onTap: () => onOpen(p),
                                      child: Padding(
                                        padding: EdgeInsets.all(
                                          vertical ? 20 : 16,
                                        ),
                                        child: vertical
                                            ? Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Row(
                                                    mainAxisAlignment:
                                                        MainAxisAlignment
                                                            .spaceBetween,
                                                    children: [icon, next],
                                                  ),
                                                  const SizedBox(height: 16),
                                                  label,
                                                ],
                                              )
                                            : Row(
                                                children: [
                                                  icon,
                                                  const SizedBox(width: 14),
                                                  Expanded(child: label),
                                                  const SizedBox(width: 6),
                                                  next,
                                                ],
                                              ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
}
