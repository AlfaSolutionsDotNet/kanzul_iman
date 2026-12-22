import 'package:material_ui/material_ui.dart';

enum AppAppearance {
  lavender(0, 'Lavender'),
  midnight(1, 'Midnight'),
  parchment(2, 'Parchment');

  const AppAppearance(this.setting, this.label);

  final int setting;
  final String label;

  static AppAppearance fromSetting(int? setting) => switch (setting) {
    1 => midnight,
    2 => parchment,
    _ => lavender,
  };

  AppAppearance get next => values[(index + 1) % values.length];
  ThemeData get theme => _themes[this]!;
}

final _themes = {
  AppAppearance.lavender: _theme(
    surface: const Color(0xfff4f1fc),
    ink: const Color(0xff202c56),
    accent: const Color(0xffc58056),
    hero: const Color(0xff202e58),
    heroPaper: const Color(0xffe5dff8),
    selection: const Color(0xffdad8fa),
    tiles: const [
      Color(0xffe0e2fa),
      Color(0xfff6e3e8),
      Color(0xffdeedf9),
      Color(0xffebe3fb),
      Color(0xffdfe7f4),
      Color(0xfff6e7e2),
    ],
  ),
  AppAppearance.midnight: _theme(
    brightness: Brightness.dark,
    surface: const Color(0xff0c1117),
    ink: const Color(0xfff8edd8),
    accent: const Color(0xffeeb86d),
    hero: const Color(0xff141b21),
    heroPaper: const Color(0xfff1d7ae),
    selection: const Color(0xff503b26),
    tiles: const [
      Color(0xff202d33),
      Color(0xff20262b),
      Color(0xff252a2d),
      Color(0xff202d33),
      Color(0xff202d33),
      Color(0xff252a2d),
    ],
  ),
  AppAppearance.parchment: _theme(
    surface: const Color(0xfff6f1eb),
    ink: const Color(0xff153f40),
    accent: const Color(0xffad834f),
    hero: const Color(0xff1b5051),
    heroPaper: const Color(0xfff3e1cb),
    selection: const Color(0xffd3e4d7),
    tiles: const [
      Color(0xffdde6db),
      Color(0xfff5e2d8),
      Color(0xfff1e6d8),
      Color(0xffe9e8f4),
      Color(0xffdde6db),
      Color(0xffefe4d7),
    ],
  ),
};

ThemeData _theme({
  Brightness brightness = Brightness.light,
  required Color surface,
  required Color ink,
  required Color accent,
  required Color hero,
  required Color heroPaper,
  required Color selection,
  required List<Color> tiles,
}) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(seedColor: ink, brightness: brightness)
      .copyWith(
        primary: dark ? accent : ink,
        onPrimary: dark ? surface : Colors.white,
        secondary: accent,
        surface: surface,
        onSurface: ink,
        surfaceContainerLow: dark ? const Color(0xff181d23) : Colors.white,
        secondaryContainer: selection,
        onSecondaryContainer: ink,
      );
  return ThemeData(
    useMaterial3: false,
    fontFamily: 'Poppins',
    colorScheme: scheme,
    scaffoldBackgroundColor: surface,
    appBarTheme: AppBarTheme(
      backgroundColor: surface,
      foregroundColor: ink,
      elevation: 0,
    ),
    extensions: [HomeColors(hero: hero, paper: heroPaper, tiles: tiles)],
  );
}

class HomeColors extends ThemeExtension<HomeColors> {
  const HomeColors({
    required this.hero,
    required this.paper,
    required this.tiles,
  });

  final Color hero;
  final Color paper;
  final List<Color> tiles;

  @override
  HomeColors copyWith({Color? hero, Color? paper, List<Color>? tiles}) =>
      HomeColors(
        hero: hero ?? this.hero,
        paper: paper ?? this.paper,
        tiles: tiles ?? this.tiles,
      );

  @override
  HomeColors lerp(covariant HomeColors? other, double t) {
    if (other == null) return this;
    return HomeColors(
      hero: Color.lerp(hero, other.hero, t)!,
      paper: Color.lerp(paper, other.paper, t)!,
      tiles: [
        for (var index = 0; index < tiles.length; index++)
          Color.lerp(tiles[index], other.tiles[index], t)!,
      ],
    );
  }
}
