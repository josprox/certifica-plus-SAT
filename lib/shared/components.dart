import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';

class Panel extends StatelessWidget {
  final Widget child;
  final double padding;
  const Panel({required this.child, this.padding = 20, super.key});
  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.all(padding),
    decoration: BoxDecoration(
      color: context.colors.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: context.colors.outlineVariant),
    ),
    child: Material(type: MaterialType.transparency, child: child),
  );
}

class IconTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  const IconTile(this.icon, this.color, {this.size = 46, super.key});
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(size * .32),
      color: color.withValues(alpha: context.dark ? .22 : .1),
    ),
    child: Icon(
      icon,
      color: context.dark ? Color.lerp(color, Colors.white, .46) : color,
      size: size * .54,
    ),
  );
}

class Hint extends StatelessWidget {
  final String text;
  final bool error;
  final IconData icon;
  const Hint(
    this.text, {
    this.error = false,
    this.icon = Icons.info_outline_rounded,
    super.key,
  });
  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: error ? c.errorContainer : c.surfaceContainerLow,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              error ? Icons.error_outline : icon,
              size: 20,
              color: error ? c.onErrorContainer : c.primary,
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Text(
                text,
                style: context.type.bodyMedium!.copyWith(
                  height: 1.5,
                  color: error ? c.onErrorContainer : c.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PageBody extends StatelessWidget {
  final List<Widget> children;
  final double maxWidth;
  const PageBody(this.children, {this.maxWidth = 1200, super.key});
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, size) => SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(
        Layout.inset(size.maxWidth),
        22,
        Layout.inset(size.maxWidth),
        32,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    ),
  );
}
