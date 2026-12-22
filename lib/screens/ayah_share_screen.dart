import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_language.dart';
import '../services/native_platform.dart';
import '../widgets/ayah_poster.dart';
import '../widgets/screen_actions.dart';

class AyahShareScreen extends StatefulWidget {
  const AyahShareScreen({
    required this.arabic,
    required this.translation,
    required this.reference,
    required this.translationId,
    required this.arabicFont,
    this.arabicFontFallback,
    super.key,
  });

  final String arabic;
  final String translation;
  final String reference;
  final int translationId;
  final String arabicFont;
  final List<String>? arabicFontFallback;

  @override
  State<AyahShareScreen> createState() => _AyahShareScreenState();
}

enum _PosterAction { share, save }

class _AyahShareScreenState extends State<AyahShareScreen> {
  final _posterKey = GlobalKey();
  _PosterAction? _action;
  AyahPosterDesign _design = AyahPosterDesign.classic;

  Future<void> _usePoster(_PosterAction action) async {
    if (_action != null) return;
    setState(() => _action = action);
    await runAction(context, () async {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      final poster = _posterKey.currentContext?.findRenderObject();
      if (poster is! RenderRepaintBoundary || poster.size.isEmpty) {
        throw StateError('The Ayah poster is unavailable');
      }
      final ratio = math.min(
        1080 / poster.size.width,
        5400 / poster.size.height,
      );
      final image = await poster.toImage(pixelRatio: ratio);
      final Uint8List bytes;
      try {
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        if (png == null) throw StateError('Could not create the poster image');
        bytes = png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
      } finally {
        image.dispose();
      }
      if (!mounted) return;
      if (action == _PosterAction.share) {
        await NativePlatform.channel.invokeMethod<void>('shareAyahPoster', {
          'png': bytes,
        });
      } else {
        try {
          final saved = await NativePlatform.channel.invokeMethod<bool>(
            'saveAyahPoster',
            {'png': bytes},
          );
          if (saved == true && mounted) {
            message(context, context.ui('Poster saved to your phone.'));
          }
        } on PlatformException catch (error) {
          if (error.code != 'photo_access_denied') rethrow;
          if (mounted) {
            message(
              context,
              context.ui('Allow photo access in Settings to save posters.'),
            );
          }
        }
      }
    });
    if (mounted) setState(() => _action = null);
  }

  void _shareText() {
    shareText(
      context,
      [
        widget.arabic,
        if (widget.translation.trim().isNotEmpty) widget.translation,
        widget.reference,
      ].join('\n\n'),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.ui('Share ayah'))),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 6, 18, 3),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: _DesignPicker(
                  selected: _design,
                  onSelected: _action != null
                      ? null
                      : (design) => setState(() => _design = design),
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                key: ValueKey(_design),
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 22),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: [
                          BoxShadow(
                            color: Theme.of(context).colorScheme.shadow
                                .withAlpha(44),
                            blurRadius: 20,
                            offset: const Offset(0, 7),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: RepaintBoundary(
                          key: _posterKey,
                          child: AyahPoster(
                            design: _design,
                            arabic: widget.arabic,
                            translation: widget.translation,
                            reference: widget.reference,
                            translationId: widget.translationId,
                            arabicFont: widget.arabicFont,
                            arabicFontFallback: widget.arabicFontFallback,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: _PosterActions(
        active: _action,
        onSharePoster: () => _usePoster(_PosterAction.share),
        onSavePoster: () => _usePoster(_PosterAction.save),
        onShareText: _shareText,
      ),
    );
  }
}

class _PosterActions extends StatelessWidget {
  const _PosterActions({
    required this.active,
    required this.onSharePoster,
    required this.onSavePoster,
    required this.onShareText,
  });

  final _PosterAction? active;
  final VoidCallback onSharePoster;
  final VoidCallback onSavePoster;
  final VoidCallback onShareText;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    const buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(13)),
    );
    const minimumSize = Size(0, 48);
    final textStyle = theme.textTheme.labelLarge?.copyWith(
      fontWeight: FontWeight.w700,
    );
    final secondary = OutlinedButton.styleFrom(
      foregroundColor: colors.primary,
      backgroundColor: colors.surfaceContainerLow,
      side: BorderSide(color: colors.outlineVariant),
      shape: buttonShape,
      minimumSize: minimumSize,
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 9),
      textStyle: theme.textTheme.labelMedium?.copyWith(
        fontWeight: FontWeight.w700,
      ),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
    return Material(
      color: colors.surface,
      elevation: 3,
      shadowColor: colors.shadow.withAlpha(54),
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        side: BorderSide(color: colors.outlineVariant.withAlpha(165)),
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(18, 12, 18, 12),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FilledButton.icon(
                  onPressed: active == null ? onSharePoster : null,
                  style: FilledButton.styleFrom(
                    shape: buttonShape,
                    minimumSize: const Size(0, 52),
                    textStyle: textStyle,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                  icon: _icon(Icons.ios_share_rounded, _PosterAction.share),
                  label: Text(
                    context.ui(
                      active == _PosterAction.share
                          ? 'Preparing poster…'
                          : 'Share poster',
                    ),
                  ),
                ),
                const SizedBox(height: 7),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 9,
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: secondary,
                          onPressed: active == null ? onSavePoster : null,
                          icon: _icon(
                            Icons.download_rounded,
                            _PosterAction.save,
                          ),
                          label: Text(
                            context.ui(
                              active == _PosterAction.save
                                  ? 'Saving poster…'
                                  : 'Download to phone',
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: secondary,
                          onPressed: active == null ? onShareText : null,
                          icon: const Icon(Icons.notes_rounded, size: 19),
                          label: Text(
                            context.ui('Share text only'),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _icon(IconData icon, _PosterAction action) => active == action
      ? const SizedBox.square(
          dimension: 17,
          child: CircularProgressIndicator(strokeWidth: 2),
        )
      : Icon(icon, size: 19);
}

class _DesignPicker extends StatelessWidget {
  const _DesignPicker({required this.selected, required this.onSelected});

  final AyahPosterDesign selected;
  final ValueChanged<AyahPosterDesign>? onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        for (final design in AyahPosterDesign.values)
          Expanded(
            child: Semantics(
              button: true,
              selected: design == selected,
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: onSelected == null ? null : () => onSelected!(design),
                  child: AnimatedContainer(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: design == selected
                          ? colors.primary.withAlpha(19)
                          : colors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: design == selected
                            ? colors.primary.withAlpha(180)
                            : colors.outlineVariant,
                      ),
                    ),
                    child: Column(
                      children: [
                        _DesignThumbnail(design),
                        const SizedBox(height: 3),
                        Text(
                          context.ui(design.label),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: design == selected
                                ? colors.primary
                                : colors.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _DesignThumbnail extends StatelessWidget {
  const _DesignThumbnail(this.design);

  final AyahPosterDesign design;

  @override
  Widget build(BuildContext context) {
    final (background, ink, accent) = switch (design) {
      AyahPosterDesign.classic => (
        const Color(0xfffff9ed),
        const Color(0xff194b46),
        const Color(0xffbb8748),
      ),
      AyahPosterDesign.focus => (
        const Color(0xfff5f0e5),
        const Color(0xff4c6352),
        const Color(0xffaa8758),
      ),
      AyahPosterDesign.midnight => (
        const Color(0xff172843),
        const Color(0xfffff3dc),
        const Color(0xffdcbb7f),
      ),
    };
    return Container(
      width: 32,
      height: 24,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: background,
        border: Border.all(color: accent),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (design == AyahPosterDesign.classic)
            SizedBox(
              width: double.infinity,
              height: 5,
              child: ColoredBox(color: ink),
            )
          else
            Icon(
              design == AyahPosterDesign.focus
                  ? Icons.remove
                  : Icons.auto_awesome,
              size: 7,
              color: accent,
            ),
          const SizedBox(height: 3),
          SizedBox(width: 17, height: 2, child: ColoredBox(color: ink)),
          const SizedBox(height: 3),
          SizedBox(width: 12, height: 1, child: ColoredBox(color: accent)),
        ],
      ),
    );
  }
}
