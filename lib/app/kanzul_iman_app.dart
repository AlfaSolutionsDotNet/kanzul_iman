import 'package:material_ui/material_ui.dart';

import '../screens/home_screen.dart';
import '../screens/language_screen.dart';
import 'app_language.dart';
import '../services/reader_store.dart';

class KanzulImanApp extends StatefulWidget {
  const KanzulImanApp({super.key});

  @override
  State<KanzulImanApp> createState() => _KanzulImanAppState();
}

class _KanzulImanAppState extends State<KanzulImanApp> {
  final store = ReaderStore();
  late Future<void> loading = store.load();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => MaterialApp(
      title: 'Quran - Kanzul Iman',
      debugShowCheckedModeBanner: false,
      locale: store.language.locale,
      supportedLocales: AppLanguage.values.map((language) => language.locale),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: _theme(),
      themeAnimationDuration:
          MediaQuery.maybeOf(context)?.disableAnimations == true
          ? Duration.zero
          : const Duration(milliseconds: 320),
      themeAnimationCurve: Curves.easeInOutCubic,
      home: FutureBuilder<void>(
        future: loading,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Scaffold(
              body: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(context.ui('Could not open your Quran data.')),
                    TextButton(
                      onPressed: () => setState(() => loading = store.load()),
                      child: Text(context.ui('Retry')),
                    ),
                  ],
                ),
              ),
            );
          }
          if (snapshot.connectionState != ConnectionState.done) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          if (store.needsAppLanguage) {
            return LanguageScreen(store: store, firstRun: true);
          }
          return Home(store: store);
        },
      ),
    ),
  );

  ThemeData _theme() {
    final theme = store.appearance.theme;
    final fallback = [
      store.language.font,
      for (final language in AppLanguage.values)
        if (language != store.language) language.font,
    ];
    return theme.copyWith(
      textTheme: theme.textTheme.apply(fontFamilyFallback: fallback),
      primaryTextTheme: theme.primaryTextTheme.apply(
        fontFamilyFallback: fallback,
      ),
    );
  }

  @override
  void dispose() {
    store.dispose();
    super.dispose();
  }
}
