import 'package:material_ui/material_ui.dart';

import '../app/app_language.dart';
import '../models/record.dart';
import '../services/reader_recitation.dart';

class SurahPlayer extends StatelessWidget {
  const SurahPlayer({
    required this.title,
    required this.recitation,
    required this.onShowAyah,
    super.key,
  });

  final String title;
  final ReaderRecitation recitation;
  final VoidCallback onShowAyah;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final local = MaterialLocalizations.of(context);
    final state = recitation.state;
    final complete = state == RecitationState.complete;
    final loading = state == RecitationState.loading;
    final failed = state == RecitationState.failed;
    final ayah = recitation.current;
    final label = switch (state) {
      RecitationState.complete => context.ui('Surah complete'),
      RecitationState.failed => context.ui('Recitation could not be played.'),
      _ =>
        '${context.ui('Ayah {0}', field(ayah ?? {}, 'aya'))} / ${local.formatDecimal(recitation.total)}',
    };
    final actions = switch (state) {
      RecitationState.complete => (Icons.replay_rounded, 'Replay Surah'),
      RecitationState.failed => (Icons.refresh_rounded, 'Retry recitation'),
      RecitationState.playing ||
      RecitationState.loading => (Icons.pause_rounded, 'Pause recitation'),
      _ => (Icons.play_arrow_rounded, 'Resume recitation'),
    };

    return Material(
      color: colors.surfaceContainerLow,
      elevation: 5,
      shadowColor: colors.shadow.withAlpha(70),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(10, 0, 10, 3),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 700),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      minHeight: 3,
                      value: complete
                          ? 1
                          : (recitation.position - 1) / recitation.total,
                      semanticsLabel: context.ui('Surah progress'),
                    ),
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: Tooltip(
                        message: ayah == null
                            ? ''
                            : context.ui('Show current Ayah'),
                        child: InkWell(
                          onTap: ayah == null ? null : onShowAyah,
                          borderRadius: BorderRadius.circular(10),
                          child: Padding(
                            padding: const EdgeInsetsDirectional.fromSTEB(
                              6,
                              7,
                              2,
                              7,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Row(
                                  children: [
                                    if (ayah != null) ...[
                                      Icon(
                                        Icons.my_location,
                                        size: 13,
                                        color: colors.primary,
                                      ),
                                      const SizedBox(width: 5),
                                    ],
                                    Flexible(
                                      child: Text(
                                        label,
                                        maxLines: failed ? 2 : 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.labelMedium
                                            ?.copyWith(
                                              color: failed
                                                  ? colors.error
                                                  : colors.onSurfaceVariant,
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
                    ),
                    if (!complete)
                      IconButton(
                        onPressed: recitation.canGoBack
                            ? recitation.previous
                            : null,
                        tooltip: context.ui('Previous Ayah'),
                        icon: const Icon(Icons.skip_previous_rounded),
                      ),
                    FilledButton(
                      onPressed: recitation.toggle,
                      style: FilledButton.styleFrom(
                        shape: const CircleBorder(),
                        minimumSize: const Size.square(48),
                        padding: EdgeInsets.zero,
                      ),
                      child: Tooltip(
                        message: context.ui(actions.$2),
                        child: Semantics(
                          label: context.ui(actions.$2),
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              if (loading)
                                SizedBox.square(
                                  dimension: 32,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: colors.onPrimary.withAlpha(175),
                                    semanticsLabel: context.ui(
                                      'Loading recitation',
                                    ),
                                  ),
                                ),
                              Icon(actions.$1, size: 24),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (!complete)
                      IconButton(
                        onPressed: recitation.canGoNext
                            ? recitation.next
                            : null,
                        tooltip: context.ui('Next Ayah'),
                        icon: const Icon(Icons.skip_next_rounded),
                      ),
                    IconButton(
                      onPressed: recitation.stop,
                      tooltip: context.ui(
                        complete ? 'Close player' : 'Stop Surah',
                      ),
                      icon: Icon(complete ? Icons.close : Icons.stop_rounded),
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
}
