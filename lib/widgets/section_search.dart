import 'package:material_ui/material_ui.dart';

import '../app/app_language.dart';

import '../models/section.dart';
import 'app_dialog.dart';
import 'home_page_header.dart';
import 'home_surface.dart';
import 'section_card.dart';

class SectionSearch extends StatefulWidget {
  const SectionSearch({
    required this.sections,
    this.title = 'Search Quran',
    this.hint = 'Search Surah or Para',
    this.emptyMessage = 'No matching Surah or Para',
    super.key,
  });

  final List<Section> sections;
  final String title;
  final String hint;
  final String emptyMessage;

  @override
  State<SectionSearch> createState() => _SectionSearchState();
}

class _SectionSearchState extends State<SectionSearch> {
  final controller = TextEditingController();

  static final _nameSeparators = RegExp(r"[\s'’\-ـ\u064b-\u065f\u0670]+");

  String _normalize(String text) =>
      text.toLowerCase().replaceAll(_nameSeparators, '');

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  List<Section> _matches(String query) {
    final search = _normalize(query);
    if (search.isEmpty) return widget.sections;
    return widget.sections
        .where(
          (section) =>
              _normalize(section.title).contains(search) ||
              _normalize(section.arabic).contains(search) ||
              search == '${section.id}' ||
              (section.isPara && search == 'para${section.id}'),
        )
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              child: SliverToBoxAdapter(
                child: Column(
                  children: [
                    HomePageHeader(
                      title: context.ui(widget.title),
                      onBack: () => Navigator.pop(context),
                      artwork: const SizedBox(
                        width: 64,
                        height: 68,
                        child: Icon(
                          Icons.manage_search_outlined,
                          color: Colors.white,
                          size: 49,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    HomeSurface(
                      child: TextField(
                        controller: controller,
                        autofocus: true,
                        textInputAction: TextInputAction.search,
                        style: TextStyle(color: colors.onSurface),
                        decoration: InputDecoration(
                          labelText: context.ui(widget.hint),
                          floatingLabelBehavior: FloatingLabelBehavior.never,
                          labelStyle: TextStyle(color: colors.onSurfaceVariant),
                          prefixIcon: Icon(Icons.search, color: colors.primary),
                          suffixIcon: ValueListenableBuilder<TextEditingValue>(
                            valueListenable: controller,
                            builder: (context, value, _) => value.text.isEmpty
                                ? const SizedBox.shrink()
                                : IconButton(
                                    onPressed: controller.clear,
                                    icon: const Icon(Icons.close),
                                    tooltip: context.ui('Clear search'),
                                  ),
                          ),
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 16,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              builder: (context, value, header) {
                final sections = _matches(value.text.trim());
                return CustomScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
                      sliver: header,
                    ),
                    if (sections.isEmpty)
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 22),
                        sliver: SliverToBoxAdapter(
                          child: HomeSurface(
                            child: Padding(
                              padding: const EdgeInsets.all(22),
                              child: Column(
                                children: [
                                  const PreferenceIcon(
                                    Icons.search_off_outlined,
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    context.ui(widget.emptyMessage),
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.titleMedium,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      )
                    else ...[
                      if (value.text.trim().isNotEmpty)
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                          sliver: SliverToBoxAdapter(
                            child: Semantics(
                              liveRegion: true,
                              child: Text(
                                '${sections.length} ${sections.length == 1 ? 'result' : 'results'}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                        ),
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                        sliver: SliverList.builder(
                          itemCount: sections.length,
                          itemBuilder: (context, index) => Padding(
                            padding: const EdgeInsets.only(bottom: 9),
                            child: SectionCard(
                              section: sections[index],
                              onTap: () =>
                                  Navigator.pop(context, sections[index]),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
