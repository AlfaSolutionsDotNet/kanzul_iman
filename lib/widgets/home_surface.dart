import 'package:material_ui/material_ui.dart';

class HomeSurface extends StatelessWidget {
  const HomeSurface({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    const radius = BorderRadius.all(Radius.circular(19));
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: dark ? Colors.black38 : colors.onSurface.withAlpha(20),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: colors.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: colors.secondary.withAlpha(dark ? 110 : 32)),
        ),
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
    );
  }
}
