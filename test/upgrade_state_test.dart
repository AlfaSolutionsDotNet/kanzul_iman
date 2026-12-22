import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kanzul_iman_flutter/app/kanzul_iman_app.dart';
import 'package:kanzul_iman_flutter/services/native_platform.dart';
import 'package:kanzul_iman_flutter/widgets/last_read_card.dart';
import 'package:kanzul_iman_flutter/widgets/reader_header.dart';
import 'package:kanzul_iman_flutter/widgets/home_surface.dart';
import 'package:kanzul_iman_flutter/widgets/verse_tile.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('uses saved preferences and resumes the legacy Surah ayah', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 10);
    addTearDown(tester.view.resetPadding);
    final calls = <MethodCall>[];
    List<Object?>? savedShortcuts;
    final savedBookmarks = <Map<String, Object?>>[
      {'id': 23, 'ayah_no': 10, 'verse': 'Saved Quran text'},
    ];
    final settings = <String, Object>{
      'id': 1,
      'name': 'Saved Reader',
      'translation': 4,
      'font': 8,
      'dark_mode': 1,
      'arabic_font_size': 42,
      'trans_font_size': 28,
      'recitation': 'ar.husary',
      'surah_name': 'Al-Baqarah',
      'ayah_no': 3,
      'ayah_id': 3,
      'ind': '2',
    };
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      NativePlatform.channel,
      (call) async {
        calls.add(call);
        return switch (call.method) {
          'bootstrap' => {
            'settings': settings,
            'quickAccess': savedShortcuts,
            'surahs': [
              {'id': 2, 'title': 'Al-Baqarah', 'verses': 286, 'type': 'مدنی'},
              {'id': 18, 'title': 'Al-Kahf'},
              {'id': 36, 'title': 'Ya-Sin'},
              {'id': 55, 'title': 'Ar-Rahman'},
            ],
            'paras': [
              {
                'id': 1,
                'title': 'Alif Lam Meem',
                'verses': 148,
                'arabic': 'الم',
              },
            ],
            'bookmarks': savedBookmarks,
            'tasbih': 31,
          },
          'verses' => [
            for (var ayah = 1; ayah <= 8; ayah++) _verse(7 + ayah, 2, ayah),
          ],
          'addBookmark' => (() {
            savedBookmarks.add({
              'id': 24,
              'ayah_no': call.arguments['id'],
              'verse': call.arguments['verse'],
              'translation': call.arguments['translation'],
              'surah_name': call.arguments['name'],
            });
            return savedBookmarks;
          })(),
          'deleteBookmark' => (() {
            final ayah = call.arguments['ayahId'];
            savedBookmarks.removeWhere(
              (row) => ayah != null
                  ? row['ayah_no'] == ayah
                  : row['id'] == call.arguments['id'],
            );
            return savedBookmarks;
          })(),
          'saveSetting' => (() {
            final key = call.arguments['key'] as String;
            final value = call.arguments['value'] as Object;
            if (key == 'translation') {
              if (value != 0) settings[key] = value;
              settings['show_translation'] = value == 0 ? 0 : 1;
              return {...settings};
            }
            return {...settings, key: value};
          })(),
          'saveQuickAccess' => (() {
            savedShortcuts = call.arguments['ids'] as List<Object?>;
            return null;
          })(),
          'saveAyahNote' => null,
          'promotion' || 'refreshPromotion' => <String, Object>{},
          'openLink' || 'share' || 'stop' => null,
          _ => throw MissingPluginException(call.method),
        };
      },
    );
    await tester.pumpWidget(const KanzulImanApp());
    await tester.pumpAndSettle();
    expect(find.text('Saved Reader'), findsOneWidget);
    expect(find.text('Ayah No: 3'), findsOneWidget);
    for (final label in ['Al-Kahf', 'Ya-Seen', 'Ar-Rahman']) {
      expect(find.text(label).hitTestable(), findsOneWidget);
    }
    for (final id in [18, 36, 55]) {
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Image &&
              widget.image == AssetImage('assets/images/sname_$id.png'),
        ),
        findsOneWidget,
      );
    }
    expect(find.byIcon(Icons.palette_outlined), findsOneWidget);
    final artwork = find.byWidgetPredicate(
      (widget) =>
          widget is Image &&
          widget.image == const AssetImage('assets/images/last_read_quran.png'),
    );
    expect(artwork, findsOneWidget);
    Color surface() =>
        Theme.of(tester.element(find.text('Saved Reader')))
            .scaffoldBackgroundColor;
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    final midnight = surface();
    final surfaces = <Color>{midnight};
    List<Rect> positions() => [
      tester.getRect(find.text('Saved Reader')),
      tester.getRect(find.text('Quick Access')),
      tester.getRect(find.byType(LastReadCard)),
      tester.getRect(find.text('Settings')),
    ];
    final initialPositions = positions();
    expect(initialPositions[2].top, closeTo(258, 4));
    expect(initialPositions[2].height, closeTo(162, 3));
    for (final label in ['Parchment', 'Lavender', 'Midnight']) {
      final previousColor = surface();
      await tester.tap(find.byTooltip('Switch theme to $label'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 160));
      expect(positions(), initialPositions);
      final intermediateColor = surface();
      expect(intermediateColor, isNot(previousColor));

      await tester.pumpAndSettle();
      expect(artwork, findsOneWidget);
      expect(positions(), initialPositions);
      expect(surface(), isNot(intermediateColor));
      for (final feature in [
        'Quran',
        'Tasbih',
        'Qibla',
        'Prayer Times',
        'Bookmark',
        'Settings',
      ]) {
        expect(find.text(feature).hitTestable(), findsOneWidget);
      }
      if (label == 'Midnight') {
        expect(surface(), midnight);
      } else {
        expect(surfaces.add(surface()), isTrue);
      }
    }
    expect(
      calls
          .where((call) => call.method == 'saveSetting')
          .map((call) => call.arguments),
      [
        {'key': 'dark_mode', 'value': 2},
        {'key': 'dark_mode', 'value': 0},
        {'key': 'dark_mode', 'value': 1},
      ],
    );

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Facebook').hitTestable(), 180);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Facebook'));
    expect(calls.last.arguments, {
      'url': 'https://www.facebook.com/share/1HM4EUaT6Z/?mibextid=wwXIfr',
    });
    await tester.scrollUntilVisible(find.byTooltip('Back').hitTestable(), -180);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    expect(find.text('Profile'), findsNothing);
    expect(find.byTooltip('Search sections'), findsOneWidget);
    await tester.tap(find.text('Bookmark'));
    await tester.pumpAndSettle();
    final bookmarksTitle = find.text('Bookmarks');
    expect(bookmarksTitle, findsOneWidget);
    expect(tester.widget<Text>(bookmarksTitle).maxLines, 1);
    expect(
      tester
          .getSize(
            find
                .ancestor(of: bookmarksTitle, matching: find.byType(FittedBox))
                .first,
          )
          .width,
      greaterThan(190),
    );
    expect(find.text('1 saved ayah'), findsOneWidget);
    expect(find.text('Saved Quran text'), findsOneWidget);
    await tester.tap(find.byTooltip('Share bookmark'));
    expect(calls.last.method, 'share');
    await tester.tap(find.byTooltip('Remove bookmark'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Saved Quran text'), findsOneWidget);
    expect(calls.where((call) => call.method == 'deleteBookmark'), isEmpty);
    Future<void> swipeBack() async {
      await tester.dragFrom(const Offset(1, 320), const Offset(340, 0));
      await tester.pumpAndSettle();
      expect(find.text('Quick Access'), findsOneWidget);
    }

    await swipeBack(); // Bookmarks
    await tester.tap(find.text('Quran'));
    await tester.pumpAndSettle();
    expect(find.text('Last Read'), findsNothing);
    expect(find.textContaining('286 ayahs'), findsOneWidget);
    await tester.tap(find.text('Al-Baqarah').hitTestable());
    await tester.pumpAndSettle();
    expect(find.byType(ReaderHeader), findsOneWidget);
    expect(find.bySemanticsLabel('Bismillah'), findsOneWidget);
    final expandedHeader = find.byType(ReaderHeader);
    final headerBounds = tester.getRect(expandedHeader);
    final expandedCalligraphy = find.descendant(
      of: expandedHeader,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image == const AssetImage('assets/images/sname_2.png'),
      ),
    );
    final titleBounds = tester.getRect(
      find.descendant(of: expandedHeader, matching: find.text('Al-Baqarah')),
    );
    final detailBounds = tester.getRect(
      find.descendant(
        of: expandedHeader,
        matching: find.text('Madani · 286 ayahs'),
      ),
    );
    final calligraphyBounds = tester.getRect(expandedCalligraphy);
    expect(titleBounds.right, detailBounds.right);
    final contentBounds = titleBounds.expandToInclude(detailBounds);
    expect(contentBounds.left - calligraphyBounds.right, closeTo(22, .01));
    expect(
      calligraphyBounds.expandToInclude(contentBounds).center.dx,
      closeTo(headerBounds.center.dx, .01),
    );
    final headerCenter = tester.getCenter(expandedHeader).dx;
    expect(
      tester.getCenter(find.bySemanticsLabel('Bismillah')).dx,
      greaterThan(headerCenter),
    );
    expect(
      tester.getCenter(find.text('Play Surah')).dx,
      lessThan(headerCenter),
    );
    final playButton = find.ancestor(
      of: find.text('Play Surah'),
      matching: find.byType(OutlinedButton),
    );
    final bismillahOutline = find.ancestor(
      of: find.bySemanticsLabel('Bismillah'),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is DecoratedBox && widget.decoration is ShapeDecoration,
      ),
    );
    expect(tester.getSize(playButton), tester.getSize(bismillahOutline));
    final playStyle = tester.widget<OutlinedButton>(playButton).style!;
    final bismillahStyle =
        tester.widget<DecoratedBox>(bismillahOutline).decoration
            as ShapeDecoration;
    expect(playStyle.shape?.resolve({}), bismillahStyle.shape);
    expect(playStyle.backgroundColor?.resolve({}), bismillahStyle.color);
    final compactHeader = find.byKey(const ValueKey('compact-reader-header'));
    expect(compactHeader, findsNothing);
    final scroll = tester
        .state<ScrollableState>(find.byType(Scrollable))
        .position;
    final expandedHeight = tester.getSize(find.byType(ReaderHeader)).height;
    expect(expandedHeight, lessThan(205));
    final firstAyah = find.byType(VerseTile).first;
    expect(
      find.descendant(of: firstAyah, matching: find.byType(HomeSurface)),
      findsNothing,
    );
    expect(
      find.descendant(of: firstAyah, matching: find.byType(CustomPaint)),
      findsWidgets,
    );
    await tester.tap(
      find.descendant(of: firstAyah, matching: find.byTooltip('Share ayah')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Kanzul Iman'), findsOneWidget);
    expect(find.text('Al-Baqarah · 2:1'), findsOneWidget);
    expect(find.text('Share poster'), findsOneWidget);
    await tester.tap(find.text('Share text only'));
    await tester.pumpAndSettle();
    expect(calls.last.method, 'share');
    expect(calls.last.arguments['text'], endsWith('Al-Baqarah · 2:1'));
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: firstAyah, matching: find.byTooltip('Add note')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Al-Baqarah · Ayah 1'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Reflection on this Ayah');
    await tester.pump();
    await tester.tap(find.text('Save').hitTestable());
    await tester.pumpAndSettle();
    final savedNote = calls.lastWhere((call) => call.method == 'saveAyahNote');
    expect(savedNote.arguments, {'id': 8, 'body': 'Reflection on this Ayah'});
    expect(
      find.descendant(
        of: firstAyah,
        matching: find.text('Reflection on this Ayah'),
      ),
      findsOneWidget,
    );
    scroll.jumpTo(expandedHeight * .64);
    await tester.pumpAndSettle();
    expect(
      tester.widget<Opacity>(compactHeader).opacity,
      inExclusiveRange(0, 1),
    );
    scroll.jumpTo(expandedHeight + 100);
    await tester.pumpAndSettle();
    expect(tester.widget<Opacity>(compactHeader).opacity, 1);
    expect(
      find.descendant(
        of: compactHeader,
        matching: find.text('Madani · 286 ayahs'),
      ),
      findsOneWidget,
    );
    final compactImage = find.descendant(
      of: compactHeader,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image == const AssetImage('assets/images/sname_2.png'),
      ),
    );
    expect(compactImage, findsOneWidget);
    scroll.jumpTo(0);
    await tester.pumpAndSettle();
    expect(compactHeader, findsNothing);

    await tester.tap(find.byTooltip('Auto-scroll'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 16));
    expect(scroll.pixels, greaterThan(0));
    expect(find.text('1×'), findsOneWidget);
    final arrow = find.byTooltip('Auto-scroll');
    final faster = find.byTooltip('Increase auto-scroll speed');
    expect(tester.getCenter(faster).dy, tester.getCenter(arrow).dy);
    expect(tester.getCenter(faster).dx, lessThan(tester.getCenter(arrow).dx));

    await tester.tap(find.byTooltip('Increase auto-scroll speed'));
    await tester.pump();
    expect(find.text('1.25×'), findsOneWidget);
    await tester.tapAt(const Offset(160, 460));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Start auto-scroll'), findsOneWidget);
    final pausedOffset = scroll.pixels;
    await tester.pump(const Duration(milliseconds: 200));
    expect(scroll.pixels, pausedOffset);
    await tester.tap(find.byTooltip('Decrease auto-scroll speed'));
    await tester.pumpAndSettle();
    expect(find.text('1×'), findsOneWidget);
    await tester.tap(find.byTooltip('Auto-scroll'));
    scroll.jumpTo(0);
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Mark as Last Read').hitTestable().first);
    await tester.pumpAndSettle();
    expect(find.text('Mark as Last Read?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Para'));
    await tester.pumpAndSettle();
    expect(find.text('Alif Lam Meem').hitTestable(), findsOneWidget);
    expect(find.text('Para · 148 ayahs'), findsOneWidget);
    await tester.tap(find.byTooltip('Search sections'));
    await tester.pumpAndSettle();
    expect(find.text('Search Quran'), findsOneWidget);
    await tester.dragFrom(const Offset(1, 320), const Offset(340, 0));
    await tester.pumpAndSettle();
    expect(find.text('Alif Lam Meem').hitTestable(), findsOneWidget);
    await swipeBack();
    await tester.tap(find.byTooltip('Search sections'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('Search Quran'), findsOneWidget);
    await tester.tap(find.text('Surah and Para'));
    await tester.enterText(find.byType(TextField), 'no such surah');
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(find.text('No matches found'), findsOneWidget);
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(find.text('Al-Baqarah').hitTestable(), findsOneWidget);
    await swipeBack();

    await tester.tap(find.byTooltip('Add to Quick Access'));
    await tester.pumpAndSettle();
    expect(find.text('Add a Surah'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'al baqarah');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Al-Baqarah').hitTestable());
    await tester.pumpAndSettle();
    expect(savedShortcuts, [2, 18, 36, 55]);
    await tester.longPress(find.text('Al-Kahf'));
    await tester.pumpAndSettle();
    expect(find.text('Remove from Quick Access?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(savedShortcuts, [2, 18, 36, 55]);
    await tester.longPress(find.text('Al-Kahf'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(savedShortcuts, [2, 36, 55]);
    expect(find.text('Al-Kahf'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(const KanzulImanApp());
    await tester.pumpAndSettle();
    final shortcuts = find.byKey(const PageStorageKey('quick-access'));
    expect(
      find.descendant(of: shortcuts, matching: find.text('Al-Baqarah')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: shortcuts, matching: find.text('Al-Kahf')),
      findsNothing,
    );

    await tester.tap(find.text('Last Read'));
    await tester.pumpAndSettle();

    expect(calls.where((call) => call.method == 'verses').last.arguments, {
      'id': 2,
      'para': false,
      'translation': 4,
    });
    expect(find.text('Translation for 10').hitTestable(), findsOneWidget);
    final savedFontVerse = tester.widget<Text>(
      find.text('Arabic for 10').hitTestable(),
    );
    expect(savedFontVerse.style?.fontFamily, 'NoorHidayat');
    expect(tester.widget<Opacity>(compactHeader).opacity, 1);
    final bookmarkedVerse = find.ancestor(
      of: find.text('Arabic for 10'),
      matching: find.byType(VerseTile),
    );
    Finder bookmarkAction(String label) => find
        .descendant(of: bookmarkedVerse, matching: find.byTooltip(label))
        .hitTestable();
    await tester.tap(bookmarkAction('Remove bookmark'));
    await tester.pumpAndSettle();
    final removal = calls.lastWhere((call) => call.method == 'deleteBookmark');
    expect(removal.arguments, {'ayahId': 10});
    expect(savedBookmarks, isEmpty);
    expect(bookmarkAction('Bookmark ayah'), findsOneWidget);

    await tester.tap(bookmarkAction('Bookmark ayah'));
    await tester.pumpAndSettle();
    expect(savedBookmarks.single['ayah_no'], 10);
    expect(bookmarkAction('Remove bookmark'), findsOneWidget);

    await tester.tap(find.byTooltip('Reading settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Translation').hitTestable().first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hindi'));
    await tester.pump();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(calls.where((call) => call.method == 'saveSetting'), hasLength(3));

    await tester.tap(find.text('Translation').hitTestable().first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hindi'));
    await tester.pump();
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(find.text('Hindi').hitTestable(), findsOneWidget);
    await tester.tap(find.byTooltip('Close reading settings'));
    await tester.pumpAndSettle();
    expect(calls.where((call) => call.method == 'verses').last.arguments, {
      'id': 2,
      'para': false,
      'translation': 2,
    });

    Future<void> chooseTranslation(String option) async {
      await tester.tap(find.byTooltip('Reading settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Translation').hitTestable().first);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(option),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Close reading settings'));
      await tester.pumpAndSettle();
    }

    await chooseTranslation('No translation');
    expect(calls.where((call) => call.method == 'saveSetting').last.arguments, {
      'key': 'translation',
      'value': 0,
    });
    expect(find.text('Arabic for 10').hitTestable(), findsOneWidget);
    expect(find.text('Translation for 10'), findsNothing);
    await tester.tap(find.byTooltip('Share ayah').hitTestable().first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Share text only'));
    await tester.pumpAndSettle();
    expect(calls.last.arguments['text'], isNot(contains('Translation for')));
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(const KanzulImanApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Last Read'));
    await tester.pumpAndSettle();
    expect(find.text('Translation for 10'), findsNothing);
    await chooseTranslation('Hindi');
    expect(find.text('Translation for 10').hitTestable(), findsOneWidget);

    await tester.tap(find.byTooltip('Reading settings'));
    await tester.pumpAndSettle();
    expect(find.byType(Slider), findsNothing);
    await tester.tap(find.text('Text appearance'));
    await tester.pumpAndSettle();
    expect(find.byType(Slider), findsNWidgets(2));
    final sheet = find.ancestor(
      of: find.byType(Slider).first,
      matching: find.byType(BottomSheet),
    );
    expect(sheet, findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    await tester.tap(find.text('Arabic font').hitTestable().last);
    await tester.pumpAndSettle();
    Finder fontOption(String name) => find.descendant(
      of: find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(ListTile),
      ),
      matching: find.text(name),
    );
    final nooreHuda = fontOption('Noore Huda');
    for (final font in ['Noor e Hidayat', 'Noor e Hira']) {
      final option = fontOption(font);
      expect(option, findsOneWidget);
      expect(
        tester.getTopLeft(nooreHuda).dy,
        lessThan(tester.getTopLeft(option).dy),
      );
    }
    await tester.tap(nooreHuda);
    await tester.pump();
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    final nooreHudaPreview = tester.widget<Text>(
      find.text('بِسۡمِ اللّٰہِ الرَّحۡمٰنِ الرَّحِیۡمِ'),
    );
    expect(nooreHudaPreview.style?.fontFamily, 'NooreHuda');
    expect(nooreHudaPreview.style?.fontFamilyFallback, contains('NoorHidayat'));
    expect(calls.where((call) => call.method == 'saveSetting').last.arguments, {
      'key': 'font',
      'value': 5,
    });
    await tester.tap(find.text('Arabic font').hitTestable().last);
    await tester.pumpAndSettle();
    await tester.tap(fontOption('Noor e Hidayat'));
    await tester.pump();
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(find.text('Noor e Hidayat').hitTestable(), findsOneWidget);
    final preview = tester.widget<Text>(
      find.text('بِسۡمِ اللّٰہِ الرَّحۡمٰنِ الرَّحِیۡمِ'),
    );
    expect(preview.style?.fontFamily, 'NoorHidayat');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Noor e Hidayat').hitTestable(), findsOneWidget);
    expect(calls.where((call) => call.method == 'saveSetting').last.arguments, {
      'key': 'font',
      'value': 1,
    });

    await tester.tap(find.text('Arabic font').hitTestable());
    await tester.pumpAndSettle();
    for (final removed in [
      'Digital Khatt V2',
      'IndoPak Nastaleeq',
      'Me Quran',
      'Saleem',
      'Al Qalam',
      'Muhammadi Bold',
    ]) {
      expect(fontOption(removed), findsNothing);
    }
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
  });

  testWidgets('allows resolving an ambiguous native Para ayah', (tester) async {
    MethodCall? saved;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      NativePlatform.channel,
      (call) async => switch (call.method) {
        'bootstrap' => {
          'settings': {
            'id': 1,
            'surah_name': 'Para 1 - Alif Lam Meem',
            'ayah_id': 1,
            'ind': '1',
          },
          'surahs': [
            {'id': 1, 'title': 'Al-Fatihah'},
            {'id': 2, 'title': 'Al-Baqarah'},
          ],
          'paras': [
            {'id': 1, 'title': 'Alif Lam Meem', 'verses': 148},
          ],
          'bookmarks': <Object?>[],
          'tasbih': 0,
        },
        'verses' => [_verse(1, 1, 1), _verse(8, 2, 1)],
        'saveLastRead' => (() {
          saved = call;
          return {
            'surah_name': 'Para 1 - Alif Lam Meem',
            'ayah_id': 1,
            'ind': '1',
            'verse_id': 8,
          };
        })(),
        'stop' => null,
        _ => throw MissingPluginException(call.method),
      },
    );
    await tester.pumpWidget(const KanzulImanApp());
    await tester.pumpAndSettle();
    final card = find.byType(LastReadCard);
    expect(
      find.descendant(of: card, matching: find.text('Alif Lam Meem')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.text('Para 1 - Alif Lam Meem')),
      findsNothing,
    );
    await tester.tap(find.text('Last Read'));
    await tester.pumpAndSettle();

    expect(find.text('Choose the surah for saved Ayah 1'), findsOneWidget);
    expect(saved, isNull);
    await tester.tap(find.text('Al-Baqarah'));
    await tester.pumpAndSettle();

    expect((saved?.arguments as Map)['verseId'], 8);
    expect((saved?.arguments as Map)['name'], 'Para 1 - Alif Lam Meem');
    expect(find.text('Translation for 8').hitTestable(), findsOneWidget);
  });
}

Map<String, Object> _verse(int id, int surah, int ayah) => {
  'id': id,
  'sura': surah,
  'aya': ayah,
  'para': 1,
  'arabic': 'Arabic for $id',
  'translation': 'Translation for $id',
};
