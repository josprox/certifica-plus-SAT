import 'package:material_ui/material_ui.dart';

import 'navigation.dart';
import 'theme.dart';
import 'window.dart';
import 'windows_browser.dart';

class HistoryBar extends StatelessWidget {
  final Future<bool> Function() mayClose;
  final VoidCallback? back, forward;
  final ValueChanged<bool> onTheme;
  const HistoryBar({
    required this.mayClose,
    required this.back,
    required this.forward,
    required this.onTheme,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final rail = width >= Layout.rail;
    final c = context.colors;
    final arrows = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Atrás (Alt + ←)',
          onPressed: back,
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        IconButton(
          tooltip: 'Adelante (Alt + →)',
          onPressed: forward,
          icon: const Icon(Icons.arrow_forward_rounded),
        ),
      ],
    );
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const WindowsBrowserButton(),
        if (width > (useCaption ? 800 : 600))
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              'Versión de prueba',
              style: context.type.labelMedium!.copyWith(
                color: c.onSurfaceVariant,
              ),
            ),
          ),
        IconButton(
          tooltip: context.dark ? 'Tema claro' : 'Tema oscuro',
          onPressed: () => onTheme(!context.dark),
          icon: Icon(
            context.dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
          ),
        ),
      ],
    );
    if (useCaption) {
      return caption(
        brand: const Brand(small: true),
        arrows: arrows,
        actions: actions,
        mayClose: mayClose,
      );
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(
        rail ? 20 : 16,
        rail ? 12 : 6,
        rail ? 20 : 8,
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
            ),
          arrows,
          if (rail) ...[
            const SizedBox(width: 12),
            SizedBox(
              height: 20,
              child: VerticalDivider(color: c.outlineVariant),
            ),
            const SizedBox(width: 12),
            Icon(Icons.shield_outlined, size: 18, color: c.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Espacio local',
                overflow: TextOverflow.ellipsis,
                style: context.type.labelLarge!.copyWith(
                  color: c.onSurfaceVariant,
                ),
              ),
            ),
          ],
          actions,
        ],
      ),
    );
  }
}
