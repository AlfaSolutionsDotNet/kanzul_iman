import 'package:material_ui/material_ui.dart';

import '../app/app_language.dart';

import '../models/record.dart';
import '../services/native_platform.dart';
import '../services/reader_store.dart';
import '../widgets/app_dialog.dart';
import '../widgets/home_page_header.dart';
import '../widgets/home_surface.dart';
import '../widgets/screen_actions.dart';
import 'reader_screen.dart';

class BookmarkList extends StatelessWidget {
  const BookmarkList({required this.store, required this.onBack, super.key});

  final ReaderStore store;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final count = store.bookmarks.length;
      final theme = Theme.of(context);
      final colors = theme.colorScheme;
      return Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: CustomScrollView(
            key: const PageStorageKey('bookmarks'),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
                sliver: SliverToBoxAdapter(
                  child: HomePageHeader(
                    title: context.ui('Bookmarks'),
                    subtitle: count == 0
                        ? null
                        : '$count saved ${count == 1 ? 'ayah' : 'ayahs'}',
                    onBack: onBack,
                    artwork: const SizedBox(
                      width: 64,
                      height: 80,
                      child: Icon(
                        Icons.bookmark_border_rounded,
                        color: Colors.white,
                        size: 52,
                      ),
                    ),
                  ),
                ),
              ),
              if (count == 0)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  sliver: SliverToBoxAdapter(
                    child: HomeSurface(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          children: [
                            const PreferenceIcon(Icons.bookmark_add_outlined),
                            const SizedBox(height: 12),
                            Text(
                              context.ui('No bookmarks yet'),
                              style: theme.textTheme.titleMedium,
                            ),
                            const SizedBox(height: 5),
                            Text(
                              context.ui(
                                'Tap the bookmark icon on any ayah to save it here.',
                              ),
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 22),
                  sliver: SliverList.builder(
                    itemCount: count,
                    itemBuilder: (context, index) {
                      final row = store.bookmarks[index];
                      return Padding(
                        key: ValueKey(number(row, 'id') ?? row),
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _BookmarkCard(
                          row: row,
                          store: store,
                          onOpen: () => _open(context, row),
                          onRemove: () => _remove(context, row),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );

  Future<void> _remove(BuildContext context, Record row) async {
    final id = number(row, 'id');
    if (id == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AppDialog(
        icon: Icons.bookmark_remove_outlined,
        title: context.ui('Remove bookmark?'),
        content: Text(
          context.ui('This ayah will be removed from your saved bookmarks.'),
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
    if (confirmed == true && context.mounted) {
      await runAction(context, () => store.deleteBookmark(id));
    }
  }

  Future<void> _open(BuildContext context, Record row) async {
    await runAction(context, () async {
      final id = number(row, 'ayah_no');
      final location = await NativePlatform.channel.invokeMethod<Record>(
        'verseLocation',
        {'id': id},
      );
      if (!context.mounted) return;
      final para = field(row, 'surah_name').startsWith('Para ');
      final sections = para ? store.paras : store.surahs;
      final sectionId = location == null
          ? null
          : number(location, para ? 'para' : 'sura');
      final section = sections
          .where((item) => item.id == sectionId)
          .firstOrNull;
      if (section == null) {
        message(
          context,
          context.ui('This bookmark could not be matched to a verse.'),
        );
        return;
      }
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) =>
              ReaderScreen(store: store, section: section, verseId: id),
        ),
      );
    });
  }
}

class _BookmarkCard extends StatelessWidget {
  const _BookmarkCard({
    required this.row,
    required this.store,
    required this.onOpen,
    required this.onRemove,
  });

  final Record row;
  final ReaderStore store;
  final VoidCallback onOpen;
  final VoidCallback onRemove;

  static final _arabic = RegExp(r'[\u0600-\u06ff]');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final title = field(row, 'surah_name');
    final verse = field(row, 'verse');
    final translation = store.visibleTranslation(row);
    final rtlTranslation = _arabic.hasMatch(translation);
    return HomeSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            leading: const PreferenceIcon(Icons.bookmark_border_rounded),
            title: Text(
              title.isEmpty ? context.ui('Saved ayah') : title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: onOpen,
          ),
          if (verse.isNotEmpty || translation.isNotEmpty)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 14),
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: colors.secondaryContainer.withAlpha(125),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (verse.isNotEmpty)
                    Text(
                      verse,
                      textDirection: TextDirection.rtl,
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontFamily: store.arabicFontFamily,
                        fontFamilyFallback: store.arabicFontFallback,
                        fontSize: store.arabicSize,
                      ),
                    ),
                  if (verse.isNotEmpty && translation.isNotEmpty)
                    const SizedBox(height: 8),
                  if (translation.isNotEmpty)
                    Text(
                      translation,
                      textDirection: rtlTranslation
                          ? TextDirection.rtl
                          : TextDirection.ltr,
                      style: TextStyle(
                        fontFamily: rtlTranslation ? 'Nastaliq' : null,
                        fontSize: store.translationSize,
                      ),
                    ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                IconButton(
                  tooltip: context.ui('Share bookmark'),
                  icon: const Icon(Icons.share_outlined),
                  onPressed: () => shareText(
                    context,
                    [
                      verse,
                      translation,
                      title,
                    ].where((part) => part.isNotEmpty).join('\n'),
                  ),
                ),
                IconButton(
                  tooltip: context.ui('Remove bookmark'),
                  icon: const Icon(Icons.delete_outline),
                  onPressed: number(row, 'id') == null ? null : onRemove,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
