import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'geometric_pattern.dart';
import 'quran_app_mark.dart';

enum AyahPosterDesign {
  classic('Classic'),
  focus('Ayah Focus'),
  midnight('Midnight');

  const AyahPosterDesign(this.label);

  final String label;
}

class AyahPoster extends StatelessWidget {
  const AyahPoster({
    required this.design,
    required this.arabic,
    required this.translation,
    required this.reference,
    required this.translationId,
    required this.arabicFont,
    this.arabicFontFallback,
    super.key,
  });

  final AyahPosterDesign design;
  final String arabic;
  final String translation;
  final String reference;
  final int translationId;
  final String arabicFont;
  final List<String>? arabicFontFallback;

  static const _green = Color(0xff133c3b);
  static const _gold = Color(0xffbb8748);
  static const _paper = Color(0xfffff9ed);
  static const _ink = Color(0xff153937);

  @override
  Widget build(BuildContext context) => switch (design) {
    AyahPosterDesign.classic => _classic(context),
    AyahPosterDesign.focus => _focus(context),
    AyahPosterDesign.midnight => _midnight(context),
  };

  Widget _classic(BuildContext context) => ColoredBox(
    color: _paper,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xff1c5753), _green, Color(0xff102d30)],
            ),
          ),
          child: CustomPaint(
            painter: GeometricPattern(_gold.withAlpha(150), radius: 1.1),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(23, 22, 23, 21),
              child: Row(
                textDirection: TextDirection.ltr,
                children: [
                  _mark(context, _paper, const Color(0xffe0bb7d), 39),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      textDirection: TextDirection.ltr,
                      children: [
                        const Text(
                          'Kanzul Iman',
                          textDirection: TextDirection.ltr,
                          style: TextStyle(
                            fontFamily: 'serif',
                            fontSize: 25,
                            height: 1.12,
                            fontWeight: FontWeight.bold,
                            color: _paper,
                          ),
                        ),
                        const SizedBox(height: 6),
                        _reference(const Color(0xfff1dab3), TextAlign.start),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 2, child: ColoredBox(color: _gold)),
        Padding(
          padding: const EdgeInsets.all(13),
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [_paper, Color(0xfff8ecd8)],
              ),
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: _gold.withAlpha(175)),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 314),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 25, 16, 25),
                child: _passage(
                  arabicColor: _ink,
                  translationColor: _ink,
                  accent: _gold,
                  arabicSize: 29,
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _focus(BuildContext context) {
    const ink = Color(0xff253d30);
    const sage = Color(0xff4c6352);
    const bronze = Color(0xffaa8758);
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xfffefcf7), Color(0xfff3efe3)],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: bronze.withAlpha(120)),
            borderRadius: BorderRadius.circular(3),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(13, 23, 13, 15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0xffeaece1),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 5,
                      ),
                      child: _reference(sage),
                    ),
                  ),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 297),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 28,
                      horizontal: 4,
                    ),
                    child: _passage(
                      arabicColor: ink,
                      translationColor: const Color(0xff39473c),
                      accent: bronze,
                      arabicSize: arabic.length > 180 ? 32 : 40,
                    ),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  textDirection: TextDirection.ltr,
                  children: [
                    _mark(context, sage, bronze, 14),
                    const SizedBox(width: 5),
                    const Flexible(
                      child: Text(
                        'Kanzul Iman',
                        textDirection: TextDirection.ltr,
                        style: TextStyle(
                          color: sage,
                          fontSize: 9,
                          fontWeight: FontWeight.w600,
                          letterSpacing: .6,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _midnight(BuildContext context) {
    const gold = Color(0xffdcbb7f);
    const ivory = Color(0xfffff3dc);
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xff233557), Color(0xff111f36), Color(0xff091220)],
        ),
      ),
      child: CustomPaint(
        painter: GeometricPattern(gold.withAlpha(160), radius: .72),
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: gold.withAlpha(155)),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 22, 16, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: gold.withAlpha(22),
                        shape: BoxShape.circle,
                        border: Border.all(color: gold.withAlpha(130)),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: _mark(context, ivory, gold, 28),
                      ),
                    ),
                  ),
                  const SizedBox(height: 7),
                  const Text(
                    'Kanzul Iman',
                    textDirection: TextDirection.ltr,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: ivory,
                      fontSize: 19,
                      fontFamily: 'serif',
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 255),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 25),
                      child: _passage(
                        arabicColor: ivory,
                        translationColor: const Color(0xffe5e1da),
                        accent: gold,
                        arabicSize: arabic.length > 180 ? 30 : 34,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  _reference(gold),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _mark(BuildContext context, Color ink, Color accent, double width) {
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        colorScheme: theme.colorScheme.copyWith(
          primary: ink,
          secondary: accent,
        ),
      ),
      child: SizedBox(
        width: width,
        height: (width * .92).roundToDouble(),
        child: const QuranAppMark(),
      ),
    );
  }

  Widget _reference(Color color, [TextAlign alignment = TextAlign.center]) =>
      Text(
        reference,
        textDirection: TextDirection.ltr,
        textAlign: alignment,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      );

  Widget _passage({
    required Color arabicColor,
    required Color translationColor,
    required Color accent,
    required double arabicSize,
  }) {
    final translationFont = switch (translationId) {
      2 => 'NotoSansDevanagari',
      3 => 'NotoSansBengali',
      4 => 'Poppins',
      _ => 'Nastaliq',
    };
    final urdu = translationFont == 'Nastaliq';
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          arabic,
          textDirection: TextDirection.rtl,
          textAlign: arabic.length > 180 ? TextAlign.start : TextAlign.center,
          style: TextStyle(
            color: arabicColor,
            fontFamily: arabicFont,
            fontFamilyFallback: arabicFontFallback,
            fontSize: arabicSize,
          ),
        ),
        if (translation.trim().isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: _PosterDivider(accent),
          ),
          Text(
            translation,
            textDirection: urdu ? TextDirection.rtl : TextDirection.ltr,
            textAlign: translation.length > 160
                ? TextAlign.start
                : TextAlign.center,
            style: TextStyle(
              color: translationColor,
              fontFamily: translationFont,
              fontSize: urdu ? 19 : 15,
              height: urdu ? null : 1.55,
            ),
          ),
        ],
      ],
    );
  }
}

class _PosterDivider extends StatelessWidget {
  const _PosterDivider(this.color);

  final Color color;

  @override
  Widget build(BuildContext context) {
    final line = SizedBox(
      width: 33,
      height: 1,
      child: ColoredBox(color: color),
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        line,
        const SizedBox(width: 9),
        Transform.rotate(
          angle: math.pi / 4,
          child: Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(border: Border.all(color: color)),
          ),
        ),
        const SizedBox(width: 9),
        line,
      ],
    );
  }
}
