import 'package:material_ui/material_ui.dart';

import '../app/app_language.dart';

import '../models/section.dart';
import '../services/reader_store.dart';
import '../widgets/home_page_header.dart';
import '../widgets/home_surface.dart';
import '../widgets/section_card.dart';

class QuranScreen extends StatelessWidget {
  const QuranScreen({
    required this.store,
    required this.onOpen,
    required this.onSearch,
    super.key,
  });

  final ReaderStore store;
  final ValueChanged<Section> onOpen;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: DefaultTabController(
            length: 2,
            child: NestedScrollView(
              headerSliverBuilder: (context, _) => [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
                  sliver: SliverToBoxAdapter(
                    child: HomePageHeader(
                      title: context.ui('Quran'),
                      onBack: () => Navigator.pop(context),
                      artwork: const SizedBox(
                        width: 64,
                        height: 70,
                        child: Icon(
                          Icons.menu_book_outlined,
                          color: Colors.white,
                          size: 49,
                        ),
                      ),
                    ),
                  ),
                ),
                SliverOverlapAbsorber(
                  handle: NestedScrollView.sliverOverlapAbsorberHandleFor(
                    context,
                  ),
                  sliver: SliverPersistentHeader(
                    pinned: true,
                    delegate: _BrowseControls(onSearch),
                  ),
                ),
              ],
              body: TabBarView(
                children: [
                  _CatalogList(
                    key: const PageStorageKey('quran-surahs'),
                    sections: store.surahs,
                    onOpen: onOpen,
                    emptyMessage: context.ui('No Surahs available'),
                  ),
                  _CatalogList(
                    key: const PageStorageKey('quran-paras'),
                    sections: store.paras,
                    onOpen: onOpen,
                    emptyMessage: context.ui('No Paras available'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _BrowseControls extends SliverPersistentHeaderDelegate {
  const _BrowseControls(this.onSearch);

  final VoidCallback onSearch;

  @override
  double get minExtent => 66;

  @override
  double get maxExtent => 66;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final colors = Theme.of(context).colorScheme;
    return ColoredBox(
      color: colors.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
        child: Row(
          children: [
            Expanded(
              child: HomeSurface(
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: TabBar(
                    labelColor: colors.onSecondaryContainer,
                    unselectedLabelColor: colors.onSurfaceVariant,
                    labelStyle: const TextStyle(fontWeight: FontWeight.w600),
                    indicatorSize: TabBarIndicatorSize.tab,
                    indicator: ShapeDecoration(
                      color: colors.secondaryContainer,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(13),
                      ),
                    ),
                    dividerColor: Colors.transparent,
                    tabs: [
                      Tab(height: 44, text: context.ui('Surah')),
                      Tab(height: 44, text: context.ui('Para')),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            HomeSurface(
              child: IconButton(
                tooltip: context.ui('Search sections'),
                onPressed: onSearch,
                constraints: const BoxConstraints.tightFor(
                  width: 52,
                  height: 52,
                ),
                icon: Icon(Icons.search, color: colors.primary),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(_BrowseControls oldDelegate) =>
      onSearch != oldDelegate.onSearch;
}

class _CatalogList extends StatelessWidget {
  const _CatalogList({
    required this.sections,
    required this.onOpen,
    required this.emptyMessage,
    super.key,
  });

  final List<Section> sections;
  final ValueChanged<Section> onOpen;
  final String emptyMessage;

  @override
  Widget build(BuildContext context) => CustomScrollView(
    slivers: [
      SliverOverlapInjector(
        handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
      ),
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 2, 16, 16),
        sliver: sections.isEmpty
            ? SliverToBoxAdapter(
                child: HomeSurface(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(emptyMessage, textAlign: TextAlign.center),
                  ),
                ),
              )
            : SliverList.builder(
                itemCount: sections.length,
                itemBuilder: (context, index) {
                  final section = sections[index];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 9),
                    child: SectionCard(
                      section: section,
                      onTap: () => onOpen(section),
                    ),
                  );
                },
              ),
      ),
    ],
  );
}
