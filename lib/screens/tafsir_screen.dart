import 'package:material_ui/material_ui.dart';

import '../app/app_language.dart';

import '../models/record.dart';
import '../services/offline_tafsir.dart';
import '../services/reader_store.dart';

void showTafsir(BuildContext context, Record verse, ReaderStore store) {
  Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => TafsirScreen(
        verse: verse,
        edition: store.tafsirEdition,
        tafsir: store.offlineTafsir,
      ),
    ),
  );
}

class TafsirScreen extends StatefulWidget {
  const TafsirScreen({
    required this.verse,
    required this.edition,
    required this.tafsir,
    super.key,
  });

  final Record verse;
  final TafsirEdition edition;
  final OfflineTafsir tafsir;

  @override
  State<TafsirScreen> createState() => _TafsirScreenState();
}

class _TafsirScreenState extends State<TafsirScreen> {
  late var loading = load();

  Future<({String text, bool offline})> load() => widget.tafsir.read(
    widget.edition,
    number(widget.verse, 'sura')!,
    number(widget.verse, 'aya')!,
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        '${context.ui('Tafsir')} · ${field(widget.verse, 'sura')}:${field(widget.verse, 'aya')}',
      ),
    ),
    body: FutureBuilder(
      future: loading,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: TextButton(
              onPressed: () => setState(() => loading = load()),
              child: Text(context.ui('Could not load tafsir. Retry')),
            ),
          );
        }
        final content = snapshot.data;
        if (content == null) {
          return const Center(child: CircularProgressIndicator());
        }
        return SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (content.offline)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    context.ui('Saved offline'),
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
              SelectableText(
                content.text,
                textDirection:
                    widget.edition == TafsirEdition.urdu ||
                        widget.edition == TafsirEdition.arabic
                    ? TextDirection.rtl
                    : TextDirection.ltr,
                style: const TextStyle(fontSize: 18),
              ),
            ],
          ),
        );
      },
    ),
  );
}
