import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../app/app_language.dart';

import '../models/section.dart';
import '../services/reader_store.dart';
import 'app_dialog.dart';
import 'screen_actions.dart';
import 'section_search.dart';

class QuickAccess extends StatefulWidget {
  const QuickAccess({required this.store, required this.onOpen, super.key});

  final ReaderStore store;
  final ValueChanged<Section> onOpen;

  @override
  State<QuickAccess> createState() => _QuickAccessState();
}

class _QuickAccessState extends State<QuickAccess> {
  final scroll = ScrollController();
  bool editing = false;

  ReaderStore get store => widget.store;

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  Future<void> edit(Future<void> Function() action) async {
    if (editing) return;
    setState(() => editing = true);
    try {
      await runAction(context, action);
    } finally {
      if (mounted) setState(() => editing = false);
    }
  }

  Future<void> add() => edit(() async {
    final saved = store.quickAccessIds.toSet();
    final selected = await Navigator.of(context).push(
      MaterialPageRoute<Section>(
        builder: (_) => SectionSearch(
          sections: store.surahs
              .where((item) => !saved.contains(item.id))
              .toList(),
          title: context.ui('Add a Surah'),
          hint: context.ui('Search Surah to add'),
          emptyMessage: context.ui('No matching Surah to add'),
        ),
      ),
    );
    if (!mounted || selected == null) return;
    await store.saveQuickAccess([selected.id, ...store.quickAccessIds]);
    if (mounted && scroll.hasClients) scroll.jumpTo(0);
  });

  Future<void> remove(Section section) => edit(() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AppDialog(
        icon: Icons.remove_circle_outline,
        title: context.ui('Remove from Quick Access?'),
        content: Text(
          context.ui('Remove {0} from your shortcuts?', _label(section)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.ui('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.ui('Remove')),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    await store.saveQuickAccess(
      store.quickAccessIds.where((id) => id != section.id).toList(),
    );
  });

  String _label(Section item) => context.appLanguage == AppLanguage.arabic
      ? context.sectionTitle(item)
      : switch (item.id) {
          18 => 'Al-Kahf',
          36 => 'Ya-Seen',
          55 => 'Ar-Rahman',
          _ => item.title,
        };

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final byId = {for (final section in store.surahs) section.id: section};
      final items = store.quickAccessIds
          .map((id) => byId[id])
          .nonNulls
          .toList();
      final canAdd = items.length < byId.length;
      return SizedBox(
        height: 45,
        child: Row(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final slotWidth = (constraints.maxWidth - 22).clamp(
                    160.0,
                    420.0,
                  );
                  return ListView.separated(
                    key: const PageStorageKey('quick-access'),
                    controller: scroll,
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 3,
                      vertical: 4,
                    ),
                    itemCount: canAdd
                        ? math.max(items.length, 2)
                        : items.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      if (index >= items.length) {
                        return _addSlot(context, width: slotWidth * .33);
                      }
                      final item = items[index];
                      final fraction = switch (item.id) {
                        36 => .30,
                        55 => .36,
                        _ => .34,
                      };
                      return _shortcut(context, item, slotWidth * fraction);
                    },
                  );
                },
              ),
            ),
            if (canAdd) ...[
              const SizedBox(width: 4),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: _addSlot(context, width: 43),
              ),
            ],
          ],
        ),
      );
    },
  );

  Widget _addSlot(BuildContext context, {required double width}) {
    final colors = Theme.of(context).colorScheme;
    final label = context.ui('Add to Quick Access');
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        onTap: editing ? null : add,
        child: Material(
          color: colors.secondaryContainer.withAlpha(80),
          shape: StadiumBorder(
            side: BorderSide(color: colors.secondary.withAlpha(130)),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: editing ? null : add,
            child: SizedBox(
              width: width,
              child: Icon(Icons.add, size: 22, color: colors.primary),
            ),
          ),
        ),
      ),
    );
  }

  Widget _shortcut(BuildContext context, Section item, double width) {
    final scheme = Theme.of(context).colorScheme;
    final shade = 1 - (scheme.surface.computeLuminance() * 2).clamp(0.0, 1.0);
    return Material(
      key: ValueKey(item.id),
      color: Color.lerp(scheme.surface, scheme.surfaceContainerLow, shade),
      elevation: 2,
      shadowColor: scheme.onSurface.withAlpha(65),
      shape: StadiumBorder(
        side: BorderSide(color: scheme.secondary.withAlpha(180), width: .75),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => widget.onOpen(item),
        onLongPress: editing ? null : () => remove(item),
        child: SizedBox(
          width: width,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                children: [
                  Text(
                    _label(item),
                    style: const TextStyle(
                      fontFamily: 'sans-serif',
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(height: 15, width: .6, color: scheme.secondary),
                  const SizedBox(width: 5),
                  Image.asset(
                    'assets/images/sname_${item.id}.png',
                    width: 32,
                    height: 26,
                    fit: BoxFit.contain,
                    color: scheme.primary,
                    excludeFromSemantics: true,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
