import 'package:material_ui/material_ui.dart';

import '../app/app_language.dart';

import '../models/section.dart';
import 'home_surface.dart';

class SectionCard extends StatelessWidget {
  const SectionCard({required this.section, required this.onTap, super.key});

  final Section section;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final details = [
      if (section.isPara)
        context.ui('Para')
      else if (section.type.isNotEmpty)
        switch (section.type) {
          'مکی' || 'مكي' => context.ui('Makki'),
          'مدنی' || 'مدني' => context.ui('Madani'),
          _ => section.type,
        },
      if (section.verses > 0)
        context.ui(
          section.verses == 1 ? '{0} ayah' : '{0} ayahs',
          section.verses,
        ),
    ].join(' · ');
    return HomeSurface(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        onTap: onTap,
        leading: Container(
          width: 42,
          height: 42,
          alignment: Alignment.center,
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: colors.secondaryContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '${section.id}',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.bold,
                color: colors.onSecondaryContainer,
              ),
            ),
          ),
        ),
        title: Text(
          context.sectionTitle(section),
          style: theme.textTheme.titleMedium?.copyWith(
            color: colors.onSurface,
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: details.isEmpty ? null : Text(details),
        trailing: section.isPara
            ? SizedBox(
                width: 56,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    section.arabic,
                    textDirection: TextDirection.rtl,
                    style: TextStyle(
                      fontFamily: 'Arabic',
                      color: colors.primary,
                      fontSize: 21,
                    ),
                  ),
                ),
              )
            : Image.asset(
                'assets/images/sname_${section.id}.png',
                width: 62,
                height: 38,
                fit: BoxFit.contain,
                color: colors.primary,
                excludeFromSemantics: true,
              ),
      ),
    );
  }
}
