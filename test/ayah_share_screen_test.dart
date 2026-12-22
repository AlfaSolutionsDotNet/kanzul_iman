import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kanzul_iman_flutter/screens/ayah_share_screen.dart';
import 'package:kanzul_iman_flutter/services/native_platform.dart';
import 'package:kanzul_iman_flutter/widgets/ayah_poster.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'exports the full poster even when its translation extends below the preview',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 700);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final messenger = tester.binding.defaultBinaryMessenger;
      Uint8List? poster;
      Uint8List? downloaded;
      messenger.setMockMethodCallHandler(NativePlatform.channel, (call) async {
        if (call.method == 'shareAyahPoster') {
          poster = call.arguments['png'] as Uint8List;
        }
        if (call.method == 'saveAyahPoster') {
          downloaded = call.arguments['png'] as Uint8List;
          return true;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(NativePlatform.channel, null),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: AyahShareScreen(
            arabic: 'بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ',
            translation: List.filled(
              15,
              'This is the translation shown below the Ayah.',
            ).join(' '),
            reference: 'Al-Fatihah · 1:1',
            translationId: 4,
            arabicFont: 'NoorHidayat',
          ),
        ),
      );
      await tester.pumpAndSettle();

      Uint8List? classic;
      for (final design in AyahPosterDesign.values) {
        await tester.tap(find.text(design.label));
        await tester.pumpAndSettle();
        expect(
          tester.widget<AyahPoster>(find.byType(AyahPoster)).design,
          design,
        );
        expect(find.text('Kanzul Iman'), findsOneWidget);

        poster = null;
        await tester.tap(find.text('Share poster'));
        for (var attempt = 0; attempt < 100 && poster == null; attempt++) {
          await tester.pump();
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
        }
        expect(poster, isNotNull);
        final png = ByteData.sublistView(poster!);
        expect(poster!.sublist(0, 8), [137, 80, 78, 71, 13, 10, 26, 10]);
        expect(png.getUint32(16), 1080);
        expect(png.getUint32(20) / (1080 / 324), greaterThan(700));
        if (classic == null) {
          classic = poster;
        } else {
          expect(poster, isNot(orderedEquals(classic)));
        }
        await tester.pumpAndSettle();
      }

      await tester.tap(find.text('Download to phone'));
      for (var attempt = 0; attempt < 100 && downloaded == null; attempt++) {
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
      }
      expect(downloaded, orderedEquals(poster!));
      await tester.pumpAndSettle();
      expect(find.text('Poster saved to your phone.'), findsOneWidget);
    },
  );
}
