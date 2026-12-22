import 'package:flutter_test/flutter_test.dart';
import 'package:kanzul_iman_flutter/services/native_platform.dart';
import 'package:kanzul_iman_flutter/widgets/app_icon_sheet.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('previews icons and applies only the confirmed selection', (
    tester,
  ) async {
    var activeIcon = 'classic';
    final changes = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(NativePlatform.channel, (call) async {
      if (call.method == 'appIcon') return activeIcon;
      if (call.method == 'setAppIcon') {
        activeIcon = call.arguments['icon'] as String;
        changes.add(activeIcon);
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(NativePlatform.channel, null),
    );

    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 850);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showAppIconSheet(context),
              child: const Text('Open picker'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open picker'));
    await tester.pumpAndSettle();
    for (final label in ['Classic', 'Parchment', 'Lavender', 'Midnight']) {
      expect(find.text(label), findsOneWidget);
    }
    await tester.tap(find.text('Midnight'));
    await tester.pumpAndSettle();
    expect(changes, isEmpty);
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(changes, ['midnight']);

    await tester.tap(find.text('Open picker'));
    await tester.pumpAndSettle();
    final midnight = find.widgetWithText(ListTile, 'Midnight');
    expect(tester.widget<ListTile>(midnight).selected, isTrue);
  });
}
