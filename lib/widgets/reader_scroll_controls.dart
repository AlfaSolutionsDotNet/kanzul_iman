import 'package:material_ui/material_ui.dart';

import '../app/app_language.dart';

class ReaderScrollControls extends StatelessWidget {
  const ReaderScrollControls({
    required this.expanded,
    required this.playing,
    required this.atEnd,
    required this.speed,
    required this.onToggle,
    required this.onPlayPause,
    required this.onSlower,
    required this.onFaster,
    super.key,
  });

  final bool expanded;
  final bool playing;
  final bool atEnd;
  final String speed;
  final VoidCallback onToggle;
  final VoidCallback? onPlayPause;
  final VoidCallback? onSlower;
  final VoidCallback? onFaster;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerLow.withAlpha(227),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(15),
        side: BorderSide(color: scheme.secondary.withAlpha(130)),
      ),
      shadowColor: scheme.onSurface.withAlpha(45),
      elevation: 2,
      clipBehavior: Clip.antiAlias,
      child: AnimatedSize(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        alignment: AlignmentDirectional.centerEnd,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (expanded) ...[
              _button(
                context.ui('Decrease auto-scroll speed'),
                Icons.remove,
                onSlower,
              ),
              SizedBox(
                width: 45,
                child: Semantics(
                  liveRegion: true,
                  label: atEnd
                      ? context.ui('End of section')
                      : context.ui('Auto-scroll speed {0}', speed),
                  excludeSemantics: true,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      atEnd ? context.ui('End') : speed,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ),
              _button(
                context.ui('Increase auto-scroll speed'),
                Icons.add,
                onFaster,
              ),
              _button(
                playing
                    ? context.ui('Pause auto-scroll')
                    : context.ui('Start auto-scroll'),
                playing
                    ? Icons.pause_circle_outline
                    : Icons.play_circle_outline,
                onPlayPause,
                color: scheme.primary,
              ),
              Container(
                width: 1,
                height: 24,
                color: scheme.secondary.withAlpha(95),
              ),
            ],
            IconButton(
              tooltip: context.ui('Auto-scroll'),
              onPressed: onToggle,
              icon: Icon(
                Icons.keyboard_double_arrow_down_rounded,
                color: scheme.primary,
              ),
              iconSize: 25,
              constraints: const BoxConstraints.tightFor(width: 48, height: 48),
            ),
          ],
        ),
      ),
    );
  }

  Widget _button(
    String label,
    IconData icon,
    VoidCallback? action, {
    Color? color,
  }) => IconButton(
    tooltip: label,
    onPressed: action,
    color: color,
    icon: Icon(icon),
    constraints: const BoxConstraints.tightFor(width: 44, height: 48),
    padding: EdgeInsets.zero,
  );
}
