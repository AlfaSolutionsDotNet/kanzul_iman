import 'package:material_ui/material_ui.dart';

class AppDialog extends StatelessWidget {
  const AppDialog({
    required this.icon,
    required this.title,
    required this.content,
    required this.actions,
    super.key,
  });

  final IconData icon;
  final String title;
  final Widget content;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return AlertDialog(
      scrollable: true,
      backgroundColor: colors.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(
          color: colors.secondary.withAlpha(
            theme.brightness == Brightness.dark ? 130 : 38,
          ),
        ),
      ),
      title: Row(
        children: [
          PreferenceIcon(icon),
          const SizedBox(width: 12),
          Expanded(child: Text(title, style: theme.textTheme.titleLarge)),
        ],
      ),
      content: SizedBox(width: 350, child: content),
      actionsPadding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
      actions: actions,
    );
  }
}

class PreferenceIcon extends StatelessWidget {
  const PreferenceIcon(this.icon, {super.key});
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.secondaryContainer,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Icon(icon, size: 22, color: colors.primary),
      ),
    );
  }
}
