import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kanzul_iman_flutter/app/kanzul_iman_app.dart';
import 'package:kanzul_iman_flutter/services/native_platform.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('saves fast taps, chosen stone, and reset locally', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 850);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    final firstSave = Completer<void>();
    final writes = <int>[];
    var savedCount = 31;
    var goalHaptics = 0;
    var savedStone = 'onyx';
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(NativePlatform.channel, (call) async {
      switch (call.method) {
        case 'bootstrap':
          return {
            'settings': <String, Object>{},
            'surahs': <Object>[],
            'paras': <Object>[],
            'bookmarks': <Object>[],
            'tasbih': savedCount,
            'tasbihStone': savedStone,
          };
        case 'setTasbih':
          final value = call.arguments['value'] as int;
          writes.add(value);
          if (writes.length == 1) await firstSave.future;
          savedCount = value;
          return value;
        case 'setTasbihStone':
          savedStone = call.arguments['value'] as String;
          return null;
        case 'tasbihGoalHaptic':
          goalHaptics++;
          return null;
        case 'tick':
          return null;
        default:
          throw MissingPluginException(call.method);
      }
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(NativePlatform.channel, null),
    );

    Future<void> openTasbih() async {
      await tester.pumpWidget(const KanzulImanApp());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tasbih'));
      await tester.pumpAndSettle();
    }

    await openTasbih();
    expect(find.text('31'), findsOneWidget);
    expect(find.text('Tap to count'), findsNothing);
    final tap = find.byKey(const ValueKey('tasbih-beads'));
    for (var i = 0; i < 3; i++) {
      await tester.tap(tap);
    }
    await tester.pump();
    expect(find.text('34'), findsOneWidget);
    expect(tester.hasRunningAnimations, isTrue);
    expect(writes, [32]);
    firstSave.complete();
    await tester.pumpAndSettle();
    expect(writes, [32, 34]);
    expect(savedCount, 34);
    expect(goalHaptics, 1);

    await tester.tap(find.byTooltip('Tasbih options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wood'));
    await tester.pumpAndSettle();
    expect(savedStone, 'wood');
    await tester.tap(find.byTooltip('Reset counter'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(savedCount, 34);

    await tester.tap(find.byTooltip('Reset counter'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Reset'));
    await tester.pumpAndSettle();
    expect(find.text('0'), findsOneWidget);
    expect(savedCount, 0);

    await tester.pumpWidget(const SizedBox());
    await openTasbih();
    expect(find.text('0'), findsOneWidget);
    await tester.tap(find.byTooltip('Tasbih options'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Semantics>(
            find
                .ancestor(
                  of: find.text('Wood'),
                  matching: find.byWidgetPredicate(
                    (widget) =>
                        widget is Semantics &&
                        widget.properties.selected == true,
                  ),
                )
                .first,
          )
          .properties
          .selected,
      isTrue,
    );
  });
}
