import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kanzul_iman_flutter/models/record.dart';
import 'package:kanzul_iman_flutter/models/section.dart';
import 'package:kanzul_iman_flutter/screens/reader_screen.dart';
import 'package:kanzul_iman_flutter/services/native_platform.dart';
import 'package:kanzul_iman_flutter/services/offline_recitation.dart';
import 'package:kanzul_iman_flutter/services/offline_tafsir.dart';
import 'package:kanzul_iman_flutter/services/reader_recitation.dart';
import 'package:kanzul_iman_flutter/services/reader_store.dart';
import 'package:kanzul_iman_flutter/widgets/verse_tile.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Play Surah opens the bottom player and moves the Ayah highlight',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 730);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final messenger = tester.binding.defaultBinaryMessenger;
      final store = ReaderStore();
      addTearDown(store.dispose);
      late String path;
      await tester.runAsync(() async {
        final dir = await Directory.systemTemp.createTemp('reader-playback-');
        addTearDown(() => dir.delete(recursive: true));
        path = dir.path;
        for (final id in [1, 2]) {
          final file = await File('$path/ar.alafasy/1/$id.mp3')
              .create(recursive: true);
          await file.writeAsBytes([0xff, 0xfb]);
        }
      });
      var started = Completer<MethodCall>();
      messenger.setMockMethodCallHandler(NativePlatform.channel, (call) async {
        if (call.method == 'play') started.complete(call);
        return switch (call.method) {
          'recitationDirectory' => path,
          'verses' => [
            for (final id in [1, 2])
              {
                'id': id,
                'aya': id,
                'sura': 1,
                'arabic': 'آیت',
                'translation': 'Verse $id',
              },
          ],
          _ => null,
        };
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(NativePlatform.channel, null),
      );
      await tester.runAsync(() async {
        await store.offlineRecitation.inspect('ar.alafasy', 1, {1, 2});
        await store.offlineTafsir.inspect(TafsirEdition.urdu, 1, {1, 2});
      });
      await tester.pumpWidget(
        MaterialApp(
          home: ReaderScreen(
            store: store,
            section: const Section({
              'id': 1,
              'title': 'Al-Fatihah',
              'verses': 2,
            }),
          ),
        ),
      );
      await tester.pumpAndSettle();

      Future<void> event(MethodCall track, String state) async {
        await messenger.handlePlatformMessage(
          NativePlatform.channel.name,
          const StandardMethodCodec().encodeMethodCall(
            MethodCall('audioStatus', {
              'token': track.arguments['token'],
              'state': state,
            }),
          ),
          null,
        );
      }

      Future<MethodCall> waitForTrack() async {
        for (var attempt = 0; attempt < 25; attempt++) {
          await tester.pump();
          if (started.isCompleted) return started.future;
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
        }
        throw StateError('The native player did not receive a track');
      }

      await tester.tap(find.text('Play Surah'));
      final first = await waitForTrack();
      await event(first, 'playing');
      await tester.pumpAndSettle();
      expect(find.text('Ayah 1 / 2'), findsOneWidget);
      bool highlighted(int id) => tester
          .widgetList<VerseTile>(find.byType(VerseTile))
          .any((tile) => tile.verse['id'] == id && tile.highlight);
      expect(highlighted(1), isTrue);

      started = Completer();
      await event(first, 'ended');
      final second = await waitForTrack();
      await event(second, 'playing');
      await tester.pumpAndSettle();
      expect(find.text('Ayah 2 / 2'), findsOneWidget);
      expect(highlighted(1), isFalse);
      expect(highlighted(2), isTrue);

      await event(second, 'ended');
      await tester.pumpAndSettle();
      expect(find.text('Surah complete'), findsOneWidget);
      expect(highlighted(2), isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'pauses downloaded audio and advances once per Ayah until the Surah ends',
    () async {
      final directory = await Directory.systemTemp.createTemp('surah-player-');
      addTearDown(() => directory.delete(recursive: true));
      final offline = OfflineRecitation(directory: () async => directory.path);
      addTearDown(offline.dispose);
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      var nextPlay = Completer<MethodCall>();
      messenger.setMockMethodCallHandler(NativePlatform.channel, (call) async {
        calls.add(call);
        if (call.method == 'play') nextPlay.complete(call);
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(NativePlatform.channel, null),
      );
      final playback = ReaderRecitation(offline);
      addTearDown(playback.dispose);

      final verses = <Record>[];
      for (var id = 1; id <= 3; id++) {
        verses.add({'sura': 1, 'aya': id, 'id': id});
        final file = File('${directory.path}/ar.alafasy/1/$id.mp3');
        await file.create(recursive: true);
        await file.writeAsBytes([0xff, 0xfb]);
      }
      void event(MethodCall track, String state) {
        playback.handleStatus({
          'token': track.arguments['token'],
          'state': state,
        });
      }

      playback.start(verses, surah: 1, reciter: 'ar.alafasy', fullSurah: true);
      final first = await nextPlay.future;
      expect(
        Uri.parse(first.arguments['url'] as String).path,
        endsWith('/1.mp3'),
      );
      expect(playback.currentId, 1);
      event(first, 'playing');
      expect(playback.state, RecitationState.playing);
      playback.toggle();
      expect(playback.state, RecitationState.paused);
      expect(calls.last.method, 'setRecitationPaused');
      expect(calls.last.arguments['paused'], isTrue);
      event(first, 'playing'); // A ready event in flight cannot undo a pause.
      expect(playback.state, RecitationState.paused);
      playback.toggle();
      expect(calls.last.arguments['paused'], isFalse);
      event(first, 'playing');

      nextPlay = Completer();
      event(first, 'ended');
      event(first, 'ended');
      final second = await nextPlay.future;
      expect(playback.currentId, 2);
      expect(
        Uri.parse(second.arguments['url'] as String).path,
        endsWith('/2.mp3'),
      );
      event(second, 'error');
      expect(playback.state, RecitationState.failed);
      expect(playback.currentId, 2);

      nextPlay = Completer();
      playback.toggle();
      final retry = await nextPlay.future;
      expect(retry.arguments['url'], second.arguments['url']);
      nextPlay = Completer();
      event(retry, 'ended');
      final last = await nextPlay.future;
      expect(playback.currentId, 3);
      expect(last.arguments['keepSession'], isFalse);
      event(last, 'ended');
      expect(playback.state, RecitationState.complete);
      expect(playback.currentId, isNull);
      expect(nextPlay.isCompleted, isTrue);

      nextPlay = Completer();
      playback.toggle();
      final replay = await nextPlay.future;
      expect(replay.arguments['url'], first.arguments['url']);
      playback.stop();
      event(replay, 'ended');
      expect(playback.state, RecitationState.idle);
      expect(playback.currentId, isNull);
      expect(calls.where((call) => call.method == 'play'), hasLength(5));
    },
  );
}
