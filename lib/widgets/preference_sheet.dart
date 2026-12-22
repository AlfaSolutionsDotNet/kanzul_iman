import 'package:material_ui/material_ui.dart';

import 'app_dialog.dart';

Future<void> showPreferenceSheet({
  required BuildContext context,
  required IconData icon,
  required String title,
  required WidgetBuilder builder,
  String? closeLabel,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: Colors.transparent,
  builder: (context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    void close() => Navigator.pop(context);
    return FractionallySizedBox(
      heightFactor: .84,
      child: Material(
        color: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
          side: BorderSide(color: colors.secondary.withAlpha(95)),
        ),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          top: false,
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Column(
                children: [
                  Container(
                    width: 34,
                    height: 4,
                    margin: const EdgeInsets.only(top: 9),
                    decoration: BoxDecoration(
                      color: colors.onSurface.withAlpha(62),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 8, 10, 6),
                    child: Row(
                      children: [
                        PreferenceIcon(icon),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(
                              title,
                              style: theme.textTheme.titleLarge,
                            ),
                          ),
                        ),
                        if (closeLabel != null)
                          TextButton(onPressed: close, child: Text(closeLabel))
                        else
                          IconButton(
                            tooltip: 'Close ${title.toLowerCase()}',
                            onPressed: close,
                            icon: const Icon(Icons.close),
                          ),
                      ],
                    ),
                  ),
                  Expanded(child: Builder(builder: builder)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  },
);
