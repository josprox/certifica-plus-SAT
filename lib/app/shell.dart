import 'package:material_ui/material_ui.dart';

import '../features/home/home_page.dart';
import '../features/verify/verification_page.dart';
import '../features/help/help_page.dart';
import 'theme.dart';
import 'navigation.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.onTheme});
  final ValueChanged<bool> onTheme;
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int index = 0;
  bool collapsed = false;
  // Cada módulo aporta su destino y su vista. La navegación se adapta al ancho.
  late final destinations = <Destination>[
    Destination(
      'Inicio',
      Icons.home_outlined,
      Icons.home_rounded,
      () => HomePage(onCatalog: () => select(1)),
    ),
    Destination(
      'Trámites',
      Icons.grid_view_outlined,
      Icons.grid_view_rounded,
      () => const CatalogPage(),
    ),
    Destination(
      'Verificar',
      Icons.fact_check_outlined,
      Icons.fact_check_rounded,
      () => const VerificationPage(),
    ),
    Destination(
      'Ayuda',
      Icons.help_outline,
      Icons.help_rounded,
      () => const HelpPage(),
    ),
  ];
  void select(int value) => setState(() => index = value);
  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final rail = width >= Layout.rail;
    final expandable = width >= Layout.expanded;
    final c = context.colors;
    final theme = IconButton(
      tooltip: context.dark ? 'Tema claro' : 'Tema oscuro',
      onPressed: () => widget.onTheme(!context.dark),
      icon: Icon(
        context.dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
      ),
    );
    final nav = AppNavigation(
      items: destinations,
      index: index,
      select: select,
      rail: rail,
      expandable: expandable,
      expanded: expandable && !collapsed,
      toggle: () => setState(() => collapsed = !collapsed),
    );
    return Scaffold(
      backgroundColor: c.surface,
      bottomNavigationBar: rail ? null : SafeArea(top: false, child: nav),
      body: SafeArea(
        bottom: rail,
        child: Row(
          children: [
            if (rail) nav,
            Expanded(
              child: Padding(
                padding: rail
                    ? const EdgeInsets.fromLTRB(0, 12, 12, 12)
                    : EdgeInsets.zero,
                child: Material(
                  color: c.surfaceContainerLowest,
                  clipBehavior: Clip.antiAlias,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(rail ? 22 : 0),
                    side: rail
                        ? BorderSide(color: c.outlineVariant)
                        : BorderSide.none,
                  ),
                  child: Column(
                    children: [
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          rail ? 26 : 18,
                          rail ? 12 : 6,
                          rail ? 20 : 10,
                          4,
                        ),
                        child: Row(
                          children: [
                            if (!rail)
                              const Expanded(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Brand(),
                                ),
                              )
                            else ...[
                              Icon(
                                Icons.shield_outlined,
                                size: 18,
                                color: c.primary,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Espacio local',
                                style: context.type.labelLarge!.copyWith(
                                  color: c.onSurfaceVariant,
                                ),
                              ),
                            ],
                            if (rail) const Spacer(),
                            if (width > 500)
                              Text(
                                'Versión de prueba',
                                style: context.type.labelMedium!.copyWith(
                                  color: c.onSurfaceVariant,
                                ),
                              ),
                            const SizedBox(width: 10),
                            theme,
                          ],
                        ),
                      ),
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 180),
                          child: KeyedSubtree(
                            key: ValueKey(index),
                            child: destinations[index].page(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
