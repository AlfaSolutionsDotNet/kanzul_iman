import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kanzul_iman_flutter/models/record.dart';
import 'package:kanzul_iman_flutter/models/section.dart';
import 'package:kanzul_iman_flutter/services/native_platform.dart';
import 'package:kanzul_iman_flutter/services/offline_recitation.dart';
import 'package:kanzul_iman_flutter/services/offline_tafsir.dart';
import 'package:kanzul_iman_flutter/services/reader_store.dart';
import 'package:kanzul_iman_flutter/widgets/surah_downloads.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'downloaded audio changes the Surah header to a management action',
    (tester) async {
      final store = ReaderStore();
      addTearDown(store.dispose);
      final messenger = tester.binding.defaultBinaryMessenger;
      addTearDown(
        () => messenger.setMockMethodCallHandler(NativePlatform.channel, null),
      );
      await tester.runAsync(() async {
        final root = await Directory.systemTemp.createTemp('surah-header-');
        addTearDown(() => root.delete(recursive: true));
        messenger.setMockMethodCallHandler(
          NativePlatform.channel,
          (_) async => root.path,
        );
        await File('${root.path}/ar.alafasy/1/1.mp3').create(recursive: true);
        await store.offlineRecitation.inspect('ar.alafasy', 1, {1});
        await store.offlineTafsir.inspect(TafsirEdition.urdu, 1, {1});
      });
      final verses = Future.value(<Record>[
        {'id': 1, 'aya': 1},
      ]);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            appBar: AppBar(
              actions: [
                SurahDownloadButton(
                  store: store,
                  section: const Section({'id': 1, 'title': 'Al-Fatihah'}),
                  verses: verses,
                  onOpen: () {},
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final downloads = find.byTooltip('Manage Surah downloads');
      expect(downloads, findsOneWidget);
      expect(find.byIcon(Icons.download_done_rounded), findsOneWidget);
      await tester.tap(downloads);
      await tester.pumpAndSettle();
      expect(find.text('Saved offline'), findsOneWidget);
      expect(find.text('Download Tafsir'), findsOneWidget);
    },
  );

  test(
    'only complete tracks for the selected reciter count as offline',
    () async {
      final root = await Directory.systemTemp.createTemp('surah-audio-');
      addTearDown(() => root.delete(recursive: true));
      final recitation = OfflineRecitation(directory: () async => root.path);
      addTearDown(recitation.dispose);

      final track = File('${root.path}/ar.alafasy/1/1.mp3');
      await track.create(recursive: true);
      await track.writeAsBytes([0xff, 0xfb]);
      await File('${root.path}/ar.alafasy/1/2.mp3.part').writeAsBytes([0xff]);
      expect(await recitation.available('ar.alafasy', 1, {1, 2}), 1);
      expect(await recitation.audio('ar.alafasy', 1, 1), track.uri);
      expect(await recitation.audio('ar.alafasy', 1, 2), isNull);
      expect(await recitation.audio('ar.husary', 1, 1), isNull);
      await recitation.inspect('ar.alafasy', 1, {1, 2});
      expect(recitation.progress('ar.alafasy', 1)?.percent, 50);
      await recitation.inspect('ar.alafasy', 2, {8});
      expect(recitation.progress('ar.alafasy', 2)?.percent, 0);

      final percentages = <int>[];
      recitation.addListener(() {
        final progress = recitation.progress('ar.alafasy', 1);
        if (progress != null) percentages.add(progress.percent);
      });
      await recitation.download('ar.alafasy', 1, {1});
      expect(percentages, containsAllInOrder([0, 100]));
      expect(recitation.progress('ar.alafasy', 1)?.active, isFalse);
      await recitation.remove('ar.alafasy', 1);
      expect(await recitation.available('ar.alafasy', 1, {1, 2}), 0);
    },
  );
}
