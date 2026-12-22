import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app/app_language.dart';
import '../models/record.dart';
import '../models/section.dart';
import '../services/offline_recitation.dart';
import '../services/offline_tafsir.dart';
import '../services/reader_store.dart';
import 'app_dialog.dart';
import 'home_surface.dart';

class SurahDownloadButton extends StatefulWidget {
  const SurahDownloadButton({
    required this.store,
    required this.section,
    required this.verses,
    required this.onOpen,
    super.key,
  });

  final ReaderStore store;
  final Section section;
  final Future<List<Record>> verses;
  final VoidCallback onOpen;

  @override
  State<SurahDownloadButton> createState() => _SurahDownloadButtonState();
}

class _SurahDownloadButtonState extends State<SurahDownloadButton> {
  late final _store = widget.store;
  late final _reciter = _store.reciter;
  late final _edition = _store.tafsirEdition;
  late final _downloads = Listenable.merge([
    _store.offlineRecitation,
    _store.offlineTafsir,
  ]);
  late Future<_SurahDownloads> _contents = _load();

  Future<_SurahDownloads> _load() async {
    final records = await widget.verses;
    final ids = records
        .map((verse) => number(verse, 'id'))
        .whereType<int>()
        .toSet();
    final ayahs = records
        .map((verse) => number(verse, 'aya'))
        .whereType<int>()
        .toSet();
    if (ids.isEmpty || ayahs.isEmpty) throw StateError('Surah has no Ayahs');
    final contents = _SurahDownloads(
      _store,
      widget.section,
      _reciter,
      _edition,
      ids,
      ayahs,
    );
    await contents.inspect();
    return contents;
  }

  void _open() {
    widget.onOpen();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => FutureBuilder(
        future: _contents,
        builder: (context, snapshot) {
          if (snapshot.hasData) {
            return ListenableBuilder(
              listenable: _downloads,
              builder: (context, _) => _DownloadSheet(contents: snapshot.data!),
            );
          }
          return SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              child: snapshot.hasError
                  ? Text(context.ui('Could not open Surah downloads.'))
                  : const LinearProgressIndicator(),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _contents,
    builder: (context, snapshot) => ListenableBuilder(
      listenable: _downloads,
      builder: (context, _) {
        final contents = snapshot.data;
        final active = contents?.active;
        final saved = contents?.hasDownload == true;
        final colors = Theme.of(context).colorScheme;
        final icon = active != null
            ? Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox.square(
                    dimension: 26,
                    child: CircularProgressIndicator(
                      value: active.percent / 100,
                      strokeWidth: 2,
                      backgroundColor: colors.outlineVariant,
                    ),
                  ),
                  const Icon(Icons.arrow_downward, size: 15),
                ],
              )
            : Icon(
                saved
                    ? Icons.download_done_rounded
                    : Icons.file_download_outlined,
              );
        final label = active != null
            ? context.ui(
                '{0}% downloaded',
                MaterialLocalizations.of(context).formatDecimal(active.percent),
              )
            : context.ui(saved ? 'Manage Surah downloads' : 'Surah downloads');
        return IconButton(
          onPressed: () {
            if (snapshot.hasError) setState(() => _contents = _load());
            _open();
          },
          tooltip: label,
          color: saved || active != null ? colors.primary : null,
          icon: AnimatedSwitcher(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 180),
            child: SizedBox.square(
              key: ValueKey((active != null, saved)),
              dimension: 27,
              child: Center(child: icon),
            ),
          ),
        );
      },
    ),
  );
}

class _SurahDownloads {
  _SurahDownloads(
    this.store,
    this.section,
    this.reciter,
    this.edition,
    this.ids,
    this.ayahs,
  );

  final ReaderStore store;
  final Section section;
  final String reciter;
  final TafsirEdition edition;
  final Set<int> ids;
  final Set<int> ayahs;

  int get surah => section.id;
  OfflineRecitation get audio => store.offlineRecitation;
  OfflineTafsir get tafsir => store.offlineTafsir;
  DownloadProgress? get audioProgress => audio.progress(reciter, surah);
  DownloadProgress? get tafsirProgress => tafsir.progress(edition, surah);
  DownloadProgress? get active => audioProgress?.active == true
      ? audioProgress
      : tafsirProgress?.active == true
      ? tafsirProgress
      : null;
  bool get hasDownload => _ready(audioProgress) || _ready(tafsirProgress);

  late final reciterName = store.reciters.then(
    (list) =>
        list
            .where((item) => field(item, 'identifier') == reciter)
            .map((item) => field(item, 'englishName'))
            .firstOrNull ??
        reciter,
    onError: (Object _) => reciter,
  );

  Future<void> inspect() async {
    await Future.wait([
      audio.inspect(reciter, surah, ids),
      tafsir.inspect(edition, surah, ayahs),
    ]);
  }
}

bool _ready(DownloadProgress? progress) =>
    progress != null && !progress.active && progress.percent == 100;

class _DownloadSheet extends StatelessWidget {
  const _DownloadSheet({required this.contents});

  final _SurahDownloads contents;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surah = contents.surah;
    final reciter = contents.reciter;
    final edition = contents.edition;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 2, bottom: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.ui('Surah downloads'),
                    style: theme.textTheme.titleLarge,
                  ),
                  Text(
                    context.sectionTitle(contents.section),
                    style: theme.textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
            _DownloadCard(
              icon: Icons.headphones_outlined,
              title: context.ui('Recitation'),
              detail: FutureBuilder(
                future: contents.reciterName,
                builder: (_, result) => Text(result.data ?? reciter),
              ),
              progress: contents.audioProgress,
              downloadLabel: context.ui('Download audio'),
              confirmation: context.ui('Remove downloaded audio?'),
              onDownload: () =>
                  contents.audio.download(reciter, surah, contents.ids),
              onPause: () => contents.audio.cancel(reciter, surah),
              onRemove: () => contents.audio.remove(reciter, surah),
            ),
            const SizedBox(height: 12),
            _DownloadCard(
              icon: Icons.menu_book_outlined,
              title: context.ui('Tafsir'),
              detail: Text(
                '${context.ui('Ibn Kathir')} · ${context.ui(edition.language)}',
              ),
              progress: contents.tafsirProgress,
              downloadLabel: context.ui('Download Tafsir'),
              confirmation: context.ui('Remove downloaded Tafsir?'),
              onDownload: () =>
                  contents.tafsir.download(edition, surah, contents.ayahs),
              onPause: () => contents.tafsir.pause(edition, surah),
              onRemove: () => contents.tafsir.remove(edition, surah),
            ),
          ],
        ),
      ),
    );
  }
}

class _DownloadCard extends StatefulWidget {
  const _DownloadCard({
    required this.icon,
    required this.title,
    required this.detail,
    required this.progress,
    required this.downloadLabel,
    required this.confirmation,
    required this.onDownload,
    required this.onPause,
    required this.onRemove,
  });

  final IconData icon;
  final String title;
  final Widget detail;
  final DownloadProgress? progress;
  final String downloadLabel;
  final String confirmation;
  final Future<void> Function() onDownload;
  final VoidCallback onPause;
  final Future<void> Function() onRemove;

  @override
  State<_DownloadCard> createState() => _DownloadCardState();
}

class _DownloadCardState extends State<_DownloadCard> {
  bool _stopping = false;
  bool _removing = false;
  bool _removeFailed = false;

  Future<void> _remove() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AppDialog(
        icon: Icons.delete_outline,
        title: widget.confirmation,
        content: widget.detail,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.ui('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.ui('Remove')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _removing = true;
      _removeFailed = false;
    });
    try {
      await widget.onRemove();
    } catch (_) {
      if (mounted) setState(() => _removeFailed = true);
    } finally {
      if (mounted) setState(() => _removing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final progress = widget.progress;
    final active = progress?.active == true;
    final ready = _ready(progress);
    final partial = (progress?.available ?? 0) > 0;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final local = MaterialLocalizations.of(context);
    return HomeSurface(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                PreferenceIcon(widget.icon),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.title, style: theme.textTheme.titleMedium),
                      DefaultTextStyle(
                        style: theme.textTheme.bodySmall!.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                        child: widget.detail,
                      ),
                    ],
                  ),
                ),
                if (ready)
                  Semantics(
                    label: context.ui('Saved offline'),
                    child: Icon(
                      Icons.check_circle_outline,
                      color: colors.primary,
                    ),
                  ),
                if (partial && !active)
                  IconButton(
                    onPressed: _removing ? null : _remove,
                    icon: const Icon(Icons.delete_outline),
                    tooltip: context.ui('Remove download'),
                  ),
              ],
            ),
            if (progress != null && (active || partial) && !ready) ...[
              const SizedBox(height: 10),
              Text(
                context.ui(
                  '{0}% downloaded',
                  local.formatDecimal(progress.percent),
                ),
                style: theme.textTheme.labelLarge,
              ),
              const SizedBox(height: 5),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(value: progress.percent / 100),
              ),
            ],
            if (progress?.failed == true || _removeFailed)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  context.ui(
                    _removeFailed
                        ? 'Could not remove the download.'
                        : 'Download interrupted. Try again.',
                  ),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.error,
                  ),
                ),
              ),
            if (ready)
              Padding(
                padding: const EdgeInsets.only(top: 7),
                child: Text(
                  context.ui('Saved offline'),
                  style: theme.textTheme.labelLarge,
                ),
              )
            else ...[
              const SizedBox(height: 8),
              if (active)
                OutlinedButton(
                  onPressed: _stopping
                      ? null
                      : () {
                          setState(() => _stopping = true);
                          widget.onPause();
                        },
                  child: Text(
                    context.ui(_stopping ? 'Stopping…' : 'Pause download'),
                  ),
                )
              else
                FilledButton.tonalIcon(
                  onPressed: _removing
                      ? null
                      : () {
                          setState(() {
                            _stopping = false;
                            _removeFailed = false;
                          });
                          unawaited(widget.onDownload());
                        },
                  icon: const Icon(Icons.file_download_outlined),
                  label: Text(
                    partial
                        ? context.ui('Resume download')
                        : widget.downloadLabel,
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
