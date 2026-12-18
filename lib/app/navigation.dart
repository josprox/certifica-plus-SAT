import 'package:material_ui/material_ui.dart';

import 'theme.dart';

class Destination {
  final String title;
  final IconData icon, selected;
  final Widget Function() page;
  const Destination(this.title, this.icon, this.selected, this.page);
}

class Brand extends StatelessWidget {
  const Brand({super.key});
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xff7953de), Color(0xff5225af)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Icon(
          Icons.verified_user_outlined,
          color: Colors.white,
          size: 23,
        ),
      ),
      const SizedBox(width: 10),
      Text('Certifica', style: context.type.titleLarge),
    ],
  );
}

class AppNavigation extends StatelessWidget {
  const AppNavigation({
    super.key,
    required this.items,
    required this.index,
    required this.select,
    required this.rail,
    required this.expandable,
    required this.expanded,
    required this.toggle,
  });
  final List<Destination> items;
  final int index;
  final ValueChanged<int> select;
  final bool rail, expandable, expanded;
  final VoidCallback toggle;
  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    if (!rail) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540),
            child: NavigationBarTheme(
              data: NavigationBarThemeData(
                labelTextStyle: WidgetStatePropertyAll(
                  context.type.labelMedium!.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(26),
                child: NavigationBar(
                  height: 72,
                  elevation: 0,
                  backgroundColor: c.surfaceContainerLowest,
                  indicatorColor: c.primaryContainer,
                  selectedIndex: index,
                  onDestinationSelected: select,
                  destinations: [
                    for (final item in items)
                      NavigationDestination(
                        icon: Icon(item.icon),
                        selectedIcon: Icon(
                          item.selected,
                          color: c.onPrimaryContainer,
                        ),
                        label: item.title,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    final button = IconButton(
      tooltip: expanded ? 'Contraer menú' : 'Expandir menú',
      onPressed: toggle,
      icon: Icon(expanded ? Icons.menu_open_rounded : Icons.menu_rounded),
    );
    return SizedBox(
      width: expanded ? 236 : 78,
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              expanded ? 20 : 0,
              20,
              expanded ? 10 : 0,
              26,
            ),
            child: expanded
                ? Row(
                    children: [
                      const Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Brand(),
                        ),
                      ),
                      button,
                    ],
                  )
                : expandable
                ? button
                : Icon(
                    Icons.verified_user_outlined,
                    color: c.primary,
                    size: 30,
                  ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              children: [
                if (expanded)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 0, 12),
                    child: Text(
                      'MENÚ',
                      style: context.type.labelSmall!.copyWith(
                        letterSpacing: 1.8,
                        color: c.onSurfaceVariant,
                      ),
                    ),
                  ),
                for (final (i, item) in items.indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Semantics(
                      selected: index == i,
                      button: true,
                      child: Tooltip(
                        message: expanded ? '' : item.title,
                        child: Material(
                          color: i == index
                              ? c.primaryContainer.withValues(alpha: .63)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(14),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => select(i),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 15),
                              child: Row(
                                children: [
                                  Container(
                                    width: 4,
                                    height: 22,
                                    margin: const EdgeInsets.only(right: 13),
                                    decoration: BoxDecoration(
                                      color: i == index ? c.primary : null,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
                                  Icon(
                                    i == index ? item.selected : item.icon,
                                    color: i == index
                                        ? c.primary
                                        : c.onSurfaceVariant,
                                  ),
                                  if (expanded) ...[
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Text(
                                        item.title,
                                        style: context.type.titleSmall!
                                            .copyWith(
                                              fontWeight: i == index
                                                  ? FontWeight.w700
                                                  : FontWeight.w500,
                                              color: i == index
                                                  ? c.primary
                                                  : c.onSurfaceVariant,
                                            ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (expanded && MediaQuery.sizeOf(context).height > 500)
            Padding(
              padding: const EdgeInsets.all(22),
              child: Row(
                children: [
                  Icon(Icons.lock_outline_rounded, size: 20, color: c.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Archivos en tu dispositivo',
                      style: context.type.labelMedium!.copyWith(
                        color: c.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
