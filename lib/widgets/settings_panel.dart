import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_language.dart';

import '../models/record.dart';
import '../screens/language_screen.dart';
import '../services/reader_store.dart';
import 'app_dialog.dart';
import 'app_icon_sheet.dart';
import 'home_page_header.dart';
import 'home_surface.dart';
import 'promotion_banner.dart';
import 'preference_sheet.dart';
import 'screen_actions.dart';

class SettingsPanel extends StatelessWidget {
  const SettingsPanel({
    required this.store,
    this.readingOnly = false,
    this.onBack,
    super.key,
  });

  final ReaderStore store;
  final bool readingOnly;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            if (!readingOnly)
              HomePageHeader(
                title: context.ui('Settings'),
                onBack: onBack,
                artwork: const SizedBox(
                  width: 64,
                  height: 80,
                  child: Icon(
                    Icons.settings_outlined,
                    color: Colors.white,
                    size: 52,
                  ),
                ),
              ),
            if (!readingOnly) ...[
              const SizedBox(height: 16),
              _SettingsCard(
                children: [
                  _PreferenceRow(
                    icon: Icons.language,
                    title: context.ui('App language'),
                    subtitle: store.language.nativeName,
                    onTap: () => Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) => LanguageScreen(store: store),
                      ),
                    ),
                  ),
                  if (defaultTargetPlatform == TargetPlatform.android ||
                      defaultTargetPlatform == TargetPlatform.iOS)
                    _PreferenceRow(
                      icon: Icons.apps_outlined,
                      title: context.ui('App icon'),
                      onTap: () => showAppIconSheet(context),
                    ),
                ],
              ),
            ],
            _SectionLabel(context.ui('Reading preferences')),
            _SettingsCard(
              children: [
                _arabicFont(context),
                _PreferenceRow(
                  icon: Icons.format_size,
                  title: context.ui('Text appearance'),
                  subtitle: context.ui(
                    store.showTranslation
                        ? 'Arabic and translation text size'
                        : 'Arabic text size',
                  ),
                  onTap: () => _showTextAppearance(context),
                ),
                _choice(
                  context,
                  Icons.translate,
                  context.ui('Translation'),
                  'translation',
                  store.showTranslation ? store.translation : 0,
                  {
                    0: context.ui('No translation'),
                    1: context.ui('Urdu'),
                    2: context.ui('Hindi'),
                    3: context.ui('Bengali'),
                    4: context.ui('English'),
                  },
                ),
                FutureBuilder<List<Record>>(
                  future: store.reciters,
                  builder: (context, snapshot) {
                    final items = snapshot.data;
                    if (items == null || items.isEmpty) {
                      return _PreferenceRow(
                        icon: Icons.headphones_outlined,
                        title: context.ui('Recitation'),
                        subtitle: snapshot.hasError
                            ? context.ui('Could not load reciters')
                            : store.reciter,
                      );
                    }
                    return _choice(
                      context,
                      Icons.headphones_outlined,
                      context.ui('Recitation'),
                      'recitation',
                      store.reciter,
                      {
                        for (final item in items)
                          field(item, 'identifier'): field(item, 'englishName'),
                      },
                    );
                  },
                ),
              ],
            ),
            if (!readingOnly) ...[
              _SectionLabel(context.ui('About & support')),
              _SettingsCard(
                children: [
                  if (defaultTargetPlatform == TargetPlatform.iOS)
                    _PreferenceRow(
                      icon: Icons.privacy_tip_outlined,
                      title: context.ui('Privacy policy'),
                      onTap: () async {
                        final arabic =
                            context.appLanguage == AppLanguage.arabic;
                        final policy = await DefaultAssetBundle.of(context)
                            .loadString(
                              arabic
                                  ? 'assets/ios/privacy_ar.txt'
                                  : 'assets/ios/privacy.txt',
                            );
                        if (!context.mounted) return;
                        await showDialog<void>(
                          context: context,
                          builder: (context) => AppDialog(
                            icon: Icons.privacy_tip_outlined,
                            title: context.ui('Privacy policy'),
                            content: SelectableText(
                              policy,
                              textDirection: arabic
                                  ? TextDirection.rtl
                                  : TextDirection.ltr,
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(context),
                                child: Text(context.ui('Close')),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  _PreferenceRow(
                    icon: Icons.ios_share_outlined,
                    title: context.ui('Share app'),
                    onTap: () => shareText(
                      context,
                      defaultTargetPlatform == TargetPlatform.iOS
                          ? 'Quran - Kanzul Iman'
                          : 'Quran - Kanzul Iman\nhttps://play.google.com/store/apps/details?id=com.urdu.quran.kanzul.iman',
                    ),
                  ),
                  _PreferenceRow(
                    icon: Icons.groups_outlined,
                    title: context.ui('Community'),
                    onTap: () => openLink(
                      context,
                      'https://whatsapp.com/channel/0029VbBJj046xCSWMVccHs3c',
                    ),
                  ),
                  for (final (label, icon, url) in const [
                    (
                      'Email',
                      Icons.mail_outline,
                      'mailto:qadeerhm92@outlook.com?subject=Quran%20Kanzul%20Iman%20Feedback',
                    ),
                    (
                      'WhatsApp',
                      Icons.chat_bubble_outline,
                      'https://wa.me/923167557725?text=Asslamualaikum',
                    ),
                    (
                      'Facebook',
                      Icons.facebook,
                      'https://www.facebook.com/share/1HM4EUaT6Z/?mibextid=wwXIfr',
                    ),
                    (
                      'Twitter',
                      Icons.alternate_email,
                      'https://twitter.com/qadeermuniry',
                    ),
                  ])
                    _PreferenceRow(
                      icon: icon,
                      title: context.ui(label),
                      onTap: () => openLink(context, url),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              const PromotionBanner(),
            ],
          ],
        ),
      ),
    ),
  );

  Widget _arabicFont(BuildContext context) => _choice(
    context,
    Icons.text_fields,
    context.ui('Arabic font'),
    'font',
    store.font,
    const {5: 'Noore Huda', 1: 'Noor e Hidayat', 2: 'Noor e Hira'},
  );

  void _showTextAppearance(BuildContext context) => showPreferenceSheet(
    context: context,
    icon: Icons.format_size,
    title: context.ui('Text appearance'),
    closeLabel: context.ui('Done'),
    builder: (context) => ListenableBuilder(
      listenable: store,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          _SettingsCard(
            children: [
              _arabicFont(context),
              _TextSize(
                label: context.ui('Arabic'),
                value: store.arabicSize,
                fontFamily: store.arabicFontFamily,
                fontFamilyFallback: store.arabicFontFallback,
                // Match the reader's bundled Indo-Pak Quran orthography.
                sample: 'بِسۡمِ اللّٰہِ الرَّحۡمٰنِ الرَّحِیۡمِ',
                direction: TextDirection.rtl,
                onSave: (value) => store.save('arabic_font_size', value),
              ),
              if (store.showTranslation)
                _TextSize(
                  label: context.ui('Translation'),
                  value: store.translationSize,
                  fontFamily: store.translation == 1 ? 'Nastaliq' : null,
                  sample: switch (store.translation) {
                    1 => 'اللہ کے نام سے شروع',
                    2 => 'अल्लाह के नाम से',
                    3 => 'আল্লাহর নামে',
                    _ => context.ui('In the name of Allah'),
                  },
                  direction: store.translation == 1
                      ? TextDirection.rtl
                      : TextDirection.ltr,
                  onSave: (value) => store.save('trans_font_size', value),
                ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _choice<T extends Object>(
    BuildContext context,
    IconData icon,
    String title,
    String key,
    T value,
    Map<T, String> choices,
  ) => _PreferenceRow(
    icon: icon,
    title: title,
    subtitle: choices[value] ?? value.toString(),
    onTap: () => showDialog<void>(
      context: context,
      builder: (_) => _ChoiceDialog(
        icon: icon,
        title: title,
        value: value,
        choices: choices,
        onSave: (selected) => store.save(key, selected),
      ),
    ),
  );
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
    child: Semantics(
      header: true,
      child: Text(
        label,
        style: Theme.of(context).textTheme.titleSmall
            ?.copyWith(fontWeight: FontWeight.bold),
      ),
    ),
  );
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return HomeSurface(
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i != 0)
              Divider(
                height: 1,
                indent: 16,
                endIndent: 16,
                color: colors.onSurface.withAlpha(22),
              ),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _PreferenceRow extends StatelessWidget {
  const _PreferenceRow({
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
    leading: PreferenceIcon(icon),
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
    subtitle: subtitle == null ? null : Text(subtitle!),
    trailing: onTap == null ? null : const Icon(Icons.chevron_right),
    onTap: onTap,
  );
}

class _ChoiceDialog<T extends Object> extends StatefulWidget {
  const _ChoiceDialog({
    required this.icon,
    required this.title,
    required this.value,
    required this.choices,
    required this.onSave,
  });

  final IconData icon;
  final String title;
  final T value;
  final Map<T, String> choices;
  final Future<void> Function(T) onSave;

  @override
  State<_ChoiceDialog<T>> createState() => _ChoiceDialogState<T>();
}

class _ChoiceDialogState<T extends Object> extends State<_ChoiceDialog<T>> {
  late T selected = widget.value;
  String query = '';
  bool saving = false;
  bool failed = false;

  Future<void> apply() async {
    setState(() {
      saving = true;
      failed = false;
    });
    try {
      await widget.onSave(selected);
    } catch (error, stack) {
      debugPrint('$error\n$stack');
      if (mounted) {
        setState(() {
          saving = false;
          failed = true;
        });
      }
      return;
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final rows = widget.choices.entries.where(
      (row) => row.value.toLowerCase().contains(query),
    );
    return PopScope(
      canPop: !saving,
      child: AppDialog(
        icon: widget.icon,
        title: widget.title,
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.choices.length > 8) ...[
              TextField(
                onChanged: (text) =>
                    setState(() => query = text.trim().toLowerCase()),
                decoration: InputDecoration(
                  labelText: context.ui('Search reciters'),
                  prefixIcon: const Icon(Icons.search),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
            if (rows.isEmpty)
              Padding(
                padding: EdgeInsets.all(12),
                child: Text(context.ui('No matching reciters')),
              ),
            for (final row in rows)
              Semantics(
                selected: row.key == selected,
                child: ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  selected: row.key == selected,
                  selectedTileColor: colors.secondaryContainer,
                  selectedColor: colors.onSecondaryContainer,
                  title: Text(row.value),
                  trailing: row.key == selected
                      ? const Icon(Icons.check)
                      : null,
                  onTap: saving
                      ? null
                      : () => setState(() => selected = row.key),
                ),
              ),
            if (failed)
              Text(
                context.ui('Could not save. Try again.'),
                style: TextStyle(color: colors.error),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: saving ? null : () => Navigator.pop(context),
            child: Text(context.ui('Cancel')),
          ),
          FilledButton(
            onPressed: saving || selected == widget.value ? null : apply,
            child: Text(saving ? context.ui('Saving…') : context.ui('Apply')),
          ),
        ],
      ),
    );
  }
}

class _TextSize extends StatefulWidget {
  const _TextSize({
    required this.label,
    required this.value,
    required this.fontFamily,
    this.fontFamilyFallback,
    required this.sample,
    required this.direction,
    required this.onSave,
  });

  final String label;
  final double value;
  final String? fontFamily;
  final List<String>? fontFamilyFallback;
  final String sample;
  final TextDirection direction;
  final Future<void> Function(int) onSave;

  @override
  State<_TextSize> createState() => _TextSizeState();
}

class _TextSizeState extends State<_TextSize> {
  double? draft;
  bool saving = false;

  Future<void> save(double value) async {
    setState(() => saving = true);
    await runAction(context, () => widget.onSave(value.round()));
    if (mounted) {
      setState(() {
        saving = false;
        draft = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final size = draft ?? widget.value;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.label,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              Text(
                '${size.round()} pt',
                style: TextStyle(color: colors.onSurfaceVariant),
              ),
            ],
          ),
          Slider(
            min: 1,
            max: 60,
            divisions: 59,
            value: size,
            onChanged: saving ? null : (value) => setState(() => draft = value),
            onChangeEnd: saving ? null : save,
            semanticFormatterCallback: (value) =>
                '${widget.label} text size, ${value.round()} points',
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.secondaryContainer.withAlpha(125),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Text(
                widget.sample,
                textAlign: TextAlign.center,
                textDirection: widget.direction,
                style: TextStyle(
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: widget.fontFamilyFallback,
                  fontSize: size,
                  color: colors.onSurface,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
