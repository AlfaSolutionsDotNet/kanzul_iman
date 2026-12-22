import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kanzul_iman_flutter/screens/qibla_screen.dart';
import 'package:kanzul_iman_flutter/services/native_platform.dart';
import 'package:kanzul_iman_flutter/services/qibla_direction.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'shows a compass bearing without implying an uncertain alignment',
    (tester) async {
      tester.view.physicalSize = const Size(400, 850);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final messenger = tester.binding.defaultBinaryMessenger;
      final calls = <String>[];
      messenger.setMockMethodCallHandler(
        const MethodChannel('kanzul_iman/compass'),
        (_) async => null,
      );
      messenger.setMockMethodCallHandler(NativePlatform.channel, (call) async {
        calls.add(call.method);
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(
          const MethodChannel('kanzul_iman/compass'),
          null,
        );
        messenger.setMockMethodCallHandler(NativePlatform.channel, null);
      });
      Future<void> emit(Map<String, Object> event) async {
        await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          'kanzul_iman/compass',
          const StandardMethodCodec().encodeSuccessEnvelope(event),
          (_) {},
        );
        await tester.pump();
      }

      var clock = DateTime.now();
      await tester.pumpWidget(
        MaterialApp(home: QiblaScreen(clock: () => clock)),
      );
      await tester.pump();
      expect(find.text('Compass'), findsOneWidget);
      await tester.tap(find.text('Compass'));
      await tester.pumpAndSettle();
      await emit({'locationState': 'permission', 'headingAvailable': false});
      expect(
        find.text('Use your location to calculate the Qibla bearing.'),
        findsOneWidget,
      );
      expect(find.text('Live AR'), findsNothing);
      await tester.ensureVisible(find.text('Use location'));
      await tester.tap(find.text('Use location'));
      expect(calls, contains('requestLocation'));

      final now = clock.millisecondsSinceEpoch;
      final reading = <String, Object>{
        'latitude': 40.7128,
        'longitude': -74.006,
        'locationAccuracy': 25.0,
        'locationTime': now,
        'heading': 40.0,
        'headingAccuracy': 3.0,
        'headingTime': now,
      };
      await emit(reading);
      expect(find.text('Calibrate'), findsNothing);
      expect(find.text('Turn right 18°'), findsOneWidget);

      for (var i = 1; i <= 6; i++) {
        clock = clock.add(const Duration(milliseconds: 300));
        await emit({
          ...reading,
          'heading': 58.0,
          'headingTime': clock.millisecondsSinceEpoch,
        });
        if (i < 6) expect(find.text('Facing Qibla'), findsNothing);
      }
      expect(find.text('Facing Qibla'), findsOneWidget);

      await emit({...reading, 'headingTime': now - 3000});
      expect(find.text('Direction uncertain'), findsOneWidget);
      expect(find.text('Turn right 18°'), findsNothing);
      expect(find.text('58° from true north'), findsOneWidget);
      expect(find.text('Facing Qibla'), findsNothing);
      expect(find.text('Verify on a map'), findsNothing);
      expect(find.text('Enter coordinates'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      addTearDown(tester.platformDispatcher.clearLocaleTestValue);
      tester.platformDispatcher.localeTestValue = const Locale('ar');
      await tester.pumpWidget(
        const MaterialApp(
          locale: Locale('ar'),
          supportedLocales: [Locale('ar')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: QiblaScreen(),
        ),
      );
      await tester.pump();
      final title = find.text('البوصلة');
      expect(title, findsOneWidget);
      expect(Directionality.of(tester.element(title)), TextDirection.rtl);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets('panorama centers on the Qibla only with a reliable heading', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final messenger = tester.binding.defaultBinaryMessenger;
    const compass = MethodChannel('kanzul_iman/compass');
    messenger.setMockMethodCallHandler(compass, (_) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(compass, null));

    var now = DateTime.now();
    final time = now.millisecondsSinceEpoch;
    var haptics = 0;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') haptics++;
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    final bearing = qiblaBearing(40.7128, -74.006)!;
    Future<void> emit(
      double? heading, {
      double? accuracy,
      bool needsCalibration = false,
    }) async {
      await messenger.handlePlatformMessage(
        compass.name,
        const StandardMethodCodec().encodeSuccessEnvelope({
          'latitude': 40.7128,
          'longitude': -74.006,
          'locationTime': time,
          'locationAccuracy': 25.0,
          'heading': ?heading,
          if (heading != null || needsCalibration || accuracy != null) ...{
            'headingTime': now.millisecondsSinceEpoch,
            'headingAccuracy': accuracy ?? 3.0,
            'headingNeedsCalibration': needsCalibration,
          },
        }),
        (_) {},
      );
      await tester.pump();
    }

    await tester.pumpWidget(MaterialApp(home: QiblaScreen(clock: () => now)));
    await emit(null);
    expect(find.text('Waiting for a reliable direction'), findsOneWidget);
    expect(find.byType(Image), findsNothing);

    await emit(null, accuracy: -1);
    expect(find.text('Calibrate your compass'), findsNothing);
    for (var i = 0; i < 4; i++) {
      now = now.add(const Duration(milliseconds: 500));
      await emit(null, needsCalibration: true);
    }
    expect(find.text('Calibrate your compass'), findsOneWidget);
    expect(
      find.text('Move your phone slowly in a figure eight.'),
      findsOneWidget,
    );
    expect(find.byType(Image), findsNothing);
    expect(haptics, 0);
    now = now.add(const Duration(milliseconds: 500));
    await emit(bearing);
    expect(find.text('Calibrate your compass'), findsOneWidget);
    for (var i = 0; i < 2; i++) {
      now = now.add(const Duration(milliseconds: 500));
      await emit(bearing);
    }
    expect(find.text('Calibrate your compass'), findsNothing);

    final tiles = find.byType(Image);
    expect(tiles, findsNWidgets(3));
    final centered = tester.getCenter(tiles.at(1)).dx;
    expect(centered, closeTo(200, .01));
    expect(tester.getSize(tiles.at(1)).height, greaterThanOrEqualTo(850));

    await emit(bearing - 25);
    expect(find.byIcon(Icons.arrow_forward_rounded), findsOneWidget);
    expect(tester.getCenter(tiles.at(1)).dx, greaterThan(centered));
    await emit(bearing + 25);
    expect(find.byIcon(Icons.arrow_back_rounded), findsOneWidget);
    expect(tester.getCenter(tiles.at(1)).dx, lessThan(centered));
    for (var i = 0; i < 7; i++) {
      now = now.add(const Duration(milliseconds: 300));
      await emit(bearing);
    }
    expect(find.byIcon(Icons.arrow_downward_rounded), findsOneWidget);
    expect(haptics, 1);

    await tester.tap(find.text('Compass'));
    await tester.pumpAndSettle();
    expect(find.text('Find the Qibla'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Compass'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_downward_rounded), findsOneWidget);
    expect(haptics, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
