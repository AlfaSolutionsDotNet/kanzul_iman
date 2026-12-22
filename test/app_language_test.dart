import 'package:kanzul_iman_flutter/app/app_language.dart';
import 'package:kanzul_iman_flutter/app/interface_strings.dart';
import 'package:kanzul_iman_flutter/services/reader_store.dart';
import 'package:kanzul_iman_flutter/services/offline_tafsir.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kanzul_iman_flutter/app/kanzul_iman_app.dart';
import 'package:kanzul_iman_flutter/services/native_platform.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('every interface entry has Arabic text and matching placeholders', () {
    for (final entry in interfaceStrings.entries) {
      expect(
        entry.value,
        hasLength(AppLanguage.values.length),
        reason: entry.key,
      );
      final ar = AppLanguage.arabic.text(entry.key);
      expect(ar, matches(RegExp('[ء-ي]')), reason: entry.key);
      expect(ar.contains('{0}'), entry.key.contains('{0}'));
    }
  });

  testWidgets(
    'Arabic opens RTL with no translation and preserves a manual selection',
    (tester) async {
      final state = _mockInstall(tester, newInstall: true);
      await tester.pumpWidget(const KanzulImanApp());
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('العربية'));
      await tester.tap(find.text('العربية'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('متابعة'));
      await tester.tap(find.text('متابعة'));
      await tester.pumpAndSettle();
      expect(state.savedCode, 'ar');
      expect(state.showTranslation, 0);
      expect(
        Directionality.of(tester.element(find.text('الإعدادات'))),
        TextDirection.rtl,
      );
      await tester.tap(find.text('الإعدادات'));
      await tester.pumpAndSettle();
      expect(find.text('بدون ترجمة'), findsOneWidget);
      await tester.tap(find.text('الترجمة'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('الهندية'),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('تطبيق'));
      await tester.pumpAndSettle();
      expect(state.showTranslation, 1);
      expect(state.translation, 2);
      await tester.pumpWidget(const SizedBox.shrink());
      final store = ReaderStore();
      addTearDown(store.dispose);
      await store.load();
      expect(store.showTranslation, isTrue);
      expect(store.tafsirEdition, TafsirEdition.arabic);
      expect(store.tafsirEdition.id, 14);
      expect(store.translation, 2);
      await store.saveAppLanguage(AppLanguage.arabic);
      await store.load();
      expect(store.showTranslation, isTrue);
      expect(store.translation, 2);
      expect(store.tafsirEdition, TafsirEdition.arabic);
      await store.saveAppLanguage(AppLanguage.english);
      expect(store.tafsirEdition, TafsirEdition.english);
      await store.saveAppLanguage(AppLanguage.arabic);
      expect(store.showTranslation, isFalse);
    },
  );

  testWidgets('iOS Settings opens the bundled privacy policy', (tester) async {
    _mockInstall(tester, newInstall: false);
    await tester.pumpWidget(const KanzulImanApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    final policy = find.text('Privacy policy');
    await tester.scrollUntilVisible(
      policy,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(policy);
    await tester.pumpAndSettle();
    expect(find.textContaining('Optional permissions'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Optional permissions'), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('new installs choose a language before Home and retain it', (
    tester,
  ) async {
    final state = _mockInstall(tester, newInstall: true);
    await tester.pumpWidget(const KanzulImanApp());
    await tester.pumpAndSettle();

    expect(find.text('Choose your language'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Choose your language')).dy,
      lessThan(80),
    );
    for (final name in ['English', 'हिन्दी', 'اردو', 'বাংলা']) {
      expect(find.text(name), findsOneWidget);
    }
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await tester.tap(find.text('اردو'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('آگے بڑھیں'));
    await tester.pumpAndSettle();

    final settings = find.text('ترتیبات');
    expect(settings, findsOneWidget);
    expect(Directionality.of(tester.element(settings)), TextDirection.rtl);
    expect(state.savedCode, 'ur');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(const KanzulImanApp());
    await tester.pumpAndSettle();
    expect(find.text('Choose your language'), findsNothing);
    expect(settings, findsOneWidget);
  });

  testWidgets('upgrades skip language setup and can change it from Settings', (
    tester,
  ) async {
    final state = _mockInstall(tester, newInstall: false);
    await tester.pumpWidget(const KanzulImanApp());
    await tester.pumpAndSettle();
    expect(find.text('Choose your language'), findsNothing);

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('App language'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('বাংলা'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('প্রয়োগ করুন'));
    await tester.pumpAndSettle();

    final setting = find.text('অ্যাপের ভাষা');
    expect(setting, findsOneWidget);
    expect(Directionality.of(tester.element(setting)), TextDirection.ltr);
    expect(state.savedCode, 'bn');
  });
}

class _InstallState {
  String? savedCode;
  int showTranslation = 1;
  int translation = 4;
}

_InstallState _mockInstall(WidgetTester tester, {required bool newInstall}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(400, 850);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  final state = _InstallState();
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(NativePlatform.channel, (call) async {
    switch (call.method) {
      case 'bootstrap':
        return {
          'settings': {
            'translation': state.translation,
            'show_translation': state.showTranslation,
          },
          'surahs': <Object>[],
          'paras': <Object>[],
          'bookmarks': <Object>[],
          'tasbih': 0,
          'appLanguage': state.savedCode,
          'needsAppLanguage': newInstall && state.savedCode == null,
        };
      case 'promotion':
      case 'refreshPromotion':
        return null;
      case 'saveSetting':
        expect(call.arguments['key'], 'translation');
        final choice = call.arguments['value'] as int;
        state.showTranslation = choice == 0 ? 0 : 1;
        if (choice != 0) state.translation = choice;
        return {
          'translation': state.translation,
          'show_translation': state.showTranslation,
        };
      case 'saveAppLanguage':
        state.savedCode = call.arguments['code'] as String;
        return null;
      default:
        throw MissingPluginException(call.method);
    }
  });
  addTearDown(
    () => messenger.setMockMethodCallHandler(NativePlatform.channel, null),
  );
  return state;
}
