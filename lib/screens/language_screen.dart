import 'package:material_ui/material_ui.dart';

import '../app/app_language.dart';
import '../services/reader_store.dart';
import '../widgets/home_page_header.dart';
import '../widgets/home_surface.dart';
import '../widgets/screen_actions.dart';

class LanguageScreen extends StatefulWidget {
  const LanguageScreen({required this.store, this.firstRun = false, super.key});

  final ReaderStore store;
  final bool firstRun;

  @override
  State<LanguageScreen> createState() => _LanguageScreenState();
}

class _LanguageScreenState extends State<LanguageScreen> {
  AppLanguage? selected;
  bool saving = false;

  Future<void> apply(AppLanguage language) async {
    if (saving) return;
    setState(() => saving = true);
    try {
      await widget.store.saveAppLanguage(language);
      if (mounted && !widget.firstRun) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        message(context, language.text('Could not save your language.'));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final choice = selected ?? (widget.firstRun ? null : widget.store.language);
    final language = choice ?? AppLanguage.english;
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
              children: [
                HomePageHeader(
                  title: widget.firstRun
                      ? 'Choose your language'
                      : context.ui('App language'),
                  onBack: widget.firstRun
                      ? null
                      : () => Navigator.maybePop(context),
                  artwork: const Icon(
                    Icons.language,
                    color: Colors.white,
                    size: 36,
                  ),
                ),
                if (widget.firstRun) ...[
                  const SizedBox(height: 14),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 16,
                    children: [
                      for (final option in AppLanguage.values.skip(1))
                        Text(
                          option.text('Choose your language'),
                          style: TextStyle(
                            fontFamily: option.font,
                            color: colors.primary,
                          ),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 18),
                for (final option in AppLanguage.values) ...[
                  HomeSurface(
                    child: ListTile(
                      enabled: !saving,
                      selected: option == choice,
                      selectedTileColor: colors.primaryContainer.withAlpha(135),
                      leading: Icon(
                        option == choice
                            ? Icons.radio_button_checked
                            : Icons.radio_button_unchecked,
                      ),
                      title: Text(
                        option.nativeName,
                        style: TextStyle(fontFamily: option.font, fontSize: 22),
                      ),
                      subtitle: option == AppLanguage.english
                          ? null
                          : Text(
                              option.englishName,
                              style: const TextStyle(fontFamily: 'Poppins'),
                            ),
                      onTap: () => setState(() => selected = option),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                const SizedBox(height: 10),
                FilledButton(
                  onPressed: saving || choice == null
                      ? null
                      : () => apply(choice),
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 50)),
                  child: Text(
                    language.text(widget.firstRun ? 'Continue' : 'Apply'),
                    style: TextStyle(fontFamily: language.font),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
