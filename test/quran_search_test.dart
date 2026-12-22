import 'package:flutter_test/flutter_test.dart';
import 'package:kanzul_iman_flutter/models/record.dart';
import 'package:kanzul_iman_flutter/models/section.dart';
import 'package:kanzul_iman_flutter/screens/quran_search_screen.dart';
import 'package:kanzul_iman_flutter/services/native_platform.dart';
import 'package:kanzul_iman_flutter/services/quran_search.dart';
import 'package:kanzul_iman_flutter/services/reader_store.dart';
import 'package:material_ui/material_ui.dart';

const _verses = <Record>[
  {'id': 7, 'sura': 2, 'aya': 1, 'arabic': 'الٓـمّٓ', 'translation': 'Opening'},
  {
    'id': 8,
    'sura': 2,
    'aya': 2,
    'arabic': 'ذٰلِکَ الۡکِتٰبُ',
    'translation': 'This is the Book of guidance.',
  },
];

class _SearchStore extends ReaderStore {
  @override
  Future<List<IndexedAyah>> searchCorpus(int translation) async =>
      indexQuranCorpus(_verses);
}

void main() {
  test(
    'matches Arabic spelling variants and preserves marks in highlights',
    () {
      final corpus = indexQuranCorpus(_verses);
      expect(
        searchQuranCorpus(
          corpus,
          'الكتاب',
          QuranSearchScope.arabic,
        ).single.ayah.id,
        8,
      );
      expect(
        searchQuranCorpus(corpus, '২:২', QuranSearchScope.all).single.ayah.id,
        8,
      );
      final parts = searchExcerpt('ذٰلِکَ الۡکِتٰبُ', 'الكتاب');
      expect(parts.where((part) => part.match).single.text, 'الۡکِتٰبُ');
    },
  );

  testWidgets(
    'highlighted translation opens its exact ayah and retains query',
    (tester) async {
      tester.view.physicalSize = const Size(400, 850);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = _SearchStore()
        ..settings = {'translation': 4}
        ..surahs = [
          const Section({'id': 2, 'title': 'Al-Baqarah', 'verses': 2}),
        ];
      addTearDown(store.dispose);
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(NativePlatform.channel, (call) async {
        if (call.method == 'verses') return _verses;
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(NativePlatform.channel, null),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: store.appearance.theme,
          home: QuranSearchScreen(store: store),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'book of guidance');
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pumpAndSettle();
      final snippet = tester.widget<Text>(
        find.byWidgetPredicate(
          (widget) =>
              widget is Text &&
              widget.textSpan?.toPlainText() == 'This is the Book of guidance.',
        ),
      );
      final spans = (snippet.textSpan! as TextSpan).children!.cast<TextSpan>();
      expect(
        spans.singleWhere((span) => span.style?.backgroundColor != null).text,
        contains('Book of guidance'),
      );
      await tester.tap(find.text('Al-Baqarah · Ayah 2'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Play recitation').hitTestable(), findsWidgets);
      expect(
        find.text('This is the Book of guidance.').hitTestable(),
        findsOneWidget,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('book of guidance'), findsOneWidget);
    },
  );
}
