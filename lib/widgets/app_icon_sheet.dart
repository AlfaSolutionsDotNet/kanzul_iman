import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_language.dart';
import '../services/native_platform.dart';
import 'home_surface.dart';
import 'preference_sheet.dart';

Future<void> showAppIconSheet(BuildContext context) => showPreferenceSheet(
  context: context,
  icon: Icons.apps_outlined,
  title: context.ui('App icon'),
  closeLabel: context.ui('Done'),
  builder: (_) => const _AppIconPicker(),
);

enum _AppIcon {
  classic('Classic'),
  parchment('Parchment'),
  lavender('Lavender'),
  midnight('Midnight');

  const _AppIcon(this.label);

  final String label;

  String get asset => 'assets/images/app_icon_$name.png';
}

class _AppIconPicker extends StatefulWidget {
  const _AppIconPicker();

  @override
  State<_AppIconPicker> createState() => _AppIconPickerState();
}

class _AppIconPickerState extends State<_AppIconPicker> {
  late Future<_AppIcon> current = loadIcon();
  _AppIcon? selected;
  bool saving = false;
  bool saveFailed = false;

  Future<_AppIcon> loadIcon() async {
    final name = await NativePlatform.channel.invokeMethod<String>('appIcon');
    return _AppIcon.values.byName(name ?? 'classic');
  }

  Future<void> apply(_AppIcon icon) async {
    setState(() {
      saving = true;
      saveFailed = false;
    });
    try {
      await NativePlatform.channel.invokeMethod<void>('setAppIcon', {
        'icon': icon.name,
      });
      if (!mounted) return;
      // The iOS confirmation can finish after the user has dismissed the sheet.
      if (ModalRoute.of(context)?.isCurrent ?? false) Navigator.pop(context);
    } on PlatformException {
      if (mounted) setState(() => saveFailed = true);
    } on MissingPluginException {
      if (mounted) setState(() => saveFailed = true);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<_AppIcon>(
    future: current,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(context.ui('Could not load app icons.')),
              TextButton(
                onPressed: () => setState(() => current = loadIcon()),
                child: Text(context.ui('Retry')),
              ),
            ],
          ),
        );
      }
      final active = snapshot.data;
      if (active == null) {
        return const Center(child: CircularProgressIndicator());
      }

      final choice = selected ?? active;
      final colors = Theme.of(context).colorScheme;
      return ListView(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 20),
        children: [
          for (final icon in _AppIcon.values) ...[
            HomeSurface(
              child: ListTile(
                enabled: !saving,
                selected: icon == choice,
                selectedTileColor: colors.primaryContainer,
                onTap: () => setState(() => selected = icon),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(13),
                  child: Image.asset(
                    icon.asset,
                    width: 52,
                    height: 52,
                    excludeFromSemantics: true,
                  ),
                ),
                title: Text(context.ui(icon.label)),
                trailing: Icon(
                  icon == choice
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          if (saveFailed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                context.ui('Could not change the app icon.'),
                style: TextStyle(color: colors.error),
              ),
            ),
          FilledButton(
            onPressed: saving || choice == active ? null : () => apply(choice),
            child: Text(context.ui(saving ? 'Saving…' : 'Apply')),
          ),
        ],
      );
    },
  );
}
