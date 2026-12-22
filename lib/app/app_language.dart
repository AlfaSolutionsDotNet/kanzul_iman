import 'package:material_ui/material_ui.dart';

import '../models/section.dart';
import 'interface_strings.dart';

enum AppLanguage {
  english('en', 'English', 'English', 'Poppins'),
  hindi('hi', 'हिन्दी', 'Hindi', 'NotoSansDevanagari'),
  urdu('ur', 'اردو', 'Urdu', 'NotoNastaliqUrdu'),
  bengali('bn', 'বাংলা', 'Bengali', 'NotoSansBengali'),
  arabic('ar', 'العربية', 'Arabic', 'Arabic');

  const AppLanguage(this.code, this.nativeName, this.englishName, this.font);

  final String code;
  final String nativeName;
  final String englishName;
  final String font;

  Locale get locale => Locale(code);

  static AppLanguage fromCode(Object? code) => values.firstWhere(
    (language) => language.code == code,
    orElse: () => english,
  );

  String text(String englishText) =>
      interfaceStrings[englishText]?[index] ?? englishText;
}

extension AppLanguageContext on BuildContext {
  AppLanguage get appLanguage =>
      AppLanguage.fromCode(Localizations.maybeLocaleOf(this)?.languageCode);

  String sectionTitle(Section section) =>
      appLanguage == AppLanguage.arabic && section.arabic.isNotEmpty
      ? section.arabic
      : section.title;

  String ui(String text, [Object? value]) {
    final translated = appLanguage.text(text);
    return value == null
        ? translated
        : translated.replaceAll('{0}', value.toString());
  }
}
