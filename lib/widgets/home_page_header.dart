import 'package:material_ui/material_ui.dart';

import '../app/app_theme.dart';
import 'geometric_pattern.dart';

class HomePageHeader extends StatelessWidget {
  const HomePageHeader({
    required this.title,
    required this.artwork,
    this.subtitle,
    this.onBack,
    super.key,
  });

  final String title;
  final String? subtitle;
  final Widget artwork;

  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final home = theme.extension<HomeColors>();
    final hero = home?.hero ?? colors.primary;
    const shape = BorderRadius.all(Radius.circular(24));
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: shape,
        boxShadow: [
          BoxShadow(
            color: hero.withAlpha(48),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: hero,
        shape: RoundedRectangleBorder(
          borderRadius: shape,
          side: BorderSide(color: colors.secondary.withAlpha(138)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: AlignmentDirectional.topStart,
              end: AlignmentDirectional.bottomEnd,
              colors: [hero, Color.lerp(hero, colors.secondary, .17)!],
            ),
          ),
          child: CustomPaint(
            painter: GeometricPattern(colors.secondary.withAlpha(130)),
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(14, 14, 15, 14),
              child: Row(
                children: [
                  if (onBack != null) ...[
                    Material(
                      color: Colors.white.withAlpha(31),
                      shape: CircleBorder(
                        side: BorderSide(color: Colors.white.withAlpha(75)),
                      ),
                      child: IconButton(
                        onPressed: onBack,
                        tooltip: MaterialLocalizations.of(context)
                            .backButtonTooltip,
                        icon: const BackButtonIcon(),
                        color: Colors.white,
                        constraints: const BoxConstraints.tightFor(
                          width: 44,
                          height: 44,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(
                              title,
                              maxLines: 1,
                              style: const TextStyle(
                                color: Colors.white,
                                fontFamily: 'serif',
                                fontWeight: FontWeight.bold,
                                fontSize: 29,
                                height: 1.1,
                              ),
                            ),
                          ),
                        ),
                        if (subtitle != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            subtitle!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: Colors.white.withAlpha(215),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  artwork,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
