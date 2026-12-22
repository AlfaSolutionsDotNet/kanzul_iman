import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kanzul_iman_flutter/app/kanzul_iman_app.dart';
import 'package:kanzul_iman_flutter/services/native_platform.dart';
import 'package:kanzul_iman_flutter/services/prayer_schedule.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('prayers are ordered and next prayer advances across midnight', () {
    final schedule = PrayerSchedule()
      ..latitude = 40.7128
      ..longitude = -74.006
      ..method = 'North America';
    addTearDown(schedule.dispose);
    final date = DateTime(2026, 12, 1);
    final prayers = schedule.times(date);
    expect(prayers.map((entry) => entry.name), [
      'Fajr',
      'Dhuhr',
      'Asr',
      'Maghrib',
      'Isha',
    ]);
    for (var i = 1; i < prayers.length; i++) {
      expect(prayers[i].time.isAfter(prayers[i - 1].time), isTrue);
    }
    expect(
      schedule
          .next(prayers.first.time.subtract(const Duration(seconds: 1)))
          ?.name,
      'Fajr',
    );
    expect(schedule.next(prayers.last.time)?.name, 'Fajr');
  });

  testWidgets(
    'aligns the next prayer with the name and exposes the default calculation',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(402, 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(NativePlatform.channel, (call) async {
        return switch (call.method) {
          'bootstrap' => {
            'settings': {'name': 'Saved Reader'},
            'surahs': [],
            'paras': [],
            'bookmarks': [],
            'tasbih': 0,
          },
          'loadPrayerSettings' => jsonEncode({
            'latitude': 40.7128,
            'longitude': -74.006,
          }),
          _ => null,
        };
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(NativePlatform.channel, null),
      );
      await tester.pumpWidget(const KanzulImanApp());
      await tester.pumpAndSettle();
      final prayer = find.byWidgetPredicate(
        (widget) =>
            widget is Text &&
            ['Fajr', 'Dhuhr', 'Asr', 'Maghrib', 'Isha'].contains(widget.data),
      );
      expect(prayer, findsOneWidget);
      double baseline(Finder widget) {
        final box = tester.renderObject<RenderBox>(widget);
        return tester.getTopLeft(widget).dy +
            box.getDryBaseline(box.constraints, TextBaseline.alphabetic)!;
      }

      expect(
        baseline(prayer),
        closeTo(baseline(find.text('Saved Reader')), .01),
      );
      final label = find.text('NEXT PRAYER');
      expect(
        tester.getTopRight(label).dx,
        closeTo(tester.getTopRight(prayer).dx, .01),
      );
      final time = find.textContaining(RegExp(r'^\d{1,2}:\d{2}'));
      final remaining = find.textContaining(RegExp(r' left$'));
      expect(
        tester.getTopRight(time).dx,
        closeTo(tester.getTopRight(prayer).dx, .01),
      );
      expect(
        tester.getTopRight(remaining).dx,
        closeTo(tester.getTopRight(time).dx, .01),
      );
      expect(
        tester.getTopLeft(time).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(prayer).dy),
      );
      expect(
        tester.getTopLeft(remaining).dy,
        greaterThan(tester.getBottomLeft(time).dy),
      );

      await tester.ensureVisible(find.text('Prayer Times'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Prayer Times'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Karachi'), findsOneWidget);
      expect(find.text('Fajr 18° · Isha 18°'), findsOneWidget);
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        isTrue,
      );
    },
  );

  test(
    'preserves timetable settings from installations that scheduled alarms',
    () async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const legacy = {
        'latitude': 40.7128,
        'longitude': -74.006,
        'method': 'North America',
        'hanafi': false,
        'alerts': true,
        'style': 'call',
      };
      final calls = <String>[];
      Object? saved;
      messenger.setMockMethodCallHandler(NativePlatform.channel, (call) async {
        calls.add(call.method);
        if (call.method == 'loadPrayerSettings') return jsonEncode(legacy);
        saved = jsonDecode(call.arguments['settings'] as String);
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(NativePlatform.channel, null),
      );

      final schedule = PrayerSchedule();
      addTearDown(schedule.dispose);
      await schedule.load();
      expect(schedule.hasLocation, isTrue);
      expect(schedule.method, 'North America');
      expect(schedule.hanafi, isFalse);
      expect(schedule.times(DateTime(2026, 12, 1)), hasLength(5));

      await schedule.save(() => schedule.hanafi = true);
      expect(calls, ['loadPrayerSettings', 'savePrayerSettings']);
      expect(saved, {
        'latitude': 40.7128,
        'longitude': -74.006,
        'method': 'North America',
        'hanafi': true,
      });
    },
  );
}
