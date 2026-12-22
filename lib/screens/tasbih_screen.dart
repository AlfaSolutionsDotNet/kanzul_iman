import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_language.dart';

import '../services/native_platform.dart';
import '../services/reader_store.dart';
import '../widgets/app_dialog.dart';
import '../widgets/screen_actions.dart';

enum _Stone {
  onyx('Onyx', Color(0xff444448), Color(0xff08090c)),
  jade('Jade', Color(0xff9ad4b2), Color(0xff236147)),
  amber('Amber', Color(0xffffcb77), Color(0xffac5625)),
  lapis('Lapis', Color(0xff244ed2), Color(0xff0b143f)),
  roseQuartz('Rose quartz', Color(0xfff9d9e4), Color(0xffb96482)),
  wood('Wood', Color(0xffb77c48), Color(0xff472818));

  const _Stone(this.label, this.light, this.shade);

  final String label;
  final Color light;
  final Color shade;

  RadialGradient get polish => RadialGradient(
    center: const Alignment(-.35, -.48),
    radius: .91,
    colors: [Color.lerp(light, Colors.white, .54)!, light, shade],
    stops: const [0, .48, 1],
  );
}

class TasbihScreen extends StatefulWidget {
  const TasbihScreen({required this.store, super.key});

  final ReaderStore store;

  @override
  State<TasbihScreen> createState() => _TasbihScreenState();
}

class _TasbihScreenState extends State<TasbihScreen>
    with SingleTickerProviderStateMixin {
  int get count => widget.store.tasbih;
  late _Stone stone = _Stone.values.firstWhere(
    (value) => value.name == widget.store.tasbihStone,
    orElse: () => _Stone.jade,
  );
  late final AnimationController motion =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 300),
        value: 1,
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed && beadQueued) {
          beadQueued = false;
          unawaited(motion.forward(from: 0));
        }
      });
  bool beadQueued = false;
  int countRequest = 0;
  bool savingStone = false;
  final feedbackClock = Stopwatch()..start();
  int lastFeedback = -70;
  int goalHapticUntil = 0;

  void countBead() {
    final nextCount = count + 1;
    final reachedGoal = nextCount == goal;
    unawaited(updateCount(nextCount));
    if (!MediaQuery.disableAnimationsOf(context)) {
      if (motion.isAnimating) {
        beadQueued = true;
      } else {
        unawaited(motion.forward(from: 0));
      }
    }
    final now = feedbackClock.elapsedMilliseconds;
    if (reachedGoal) goalHapticUntil = now + 600;
    if (reachedGoal || now - lastFeedback >= 70) {
      lastFeedback = now;
      unawaited(feedback(reachedGoal, now >= goalHapticUntil));
    }
  }

  Future<void> feedback(bool reachedGoal, bool lightImpact) async {
    if (reachedGoal) {
      try {
        await NativePlatform.channel.invokeMethod<void>('tasbihGoalHaptic');
      } on PlatformException {
        await HapticFeedback.vibrate();
      } on MissingPluginException {
        await HapticFeedback.vibrate();
      }
    } else if (lightImpact) {
      await HapticFeedback.lightImpact();
    }
    if (!mounted) return;
    try {
      await NativePlatform.channel.invokeMethod<void>('tick');
    } on PlatformException catch (error) {
      debugPrint('Tasbih sound unavailable: ${error.message}');
    } on MissingPluginException {
      // Counting also works on platforms without the native sound.
    }
  }

  Future<void> updateCount(int value) async {
    final request = ++countRequest;
    final pending = widget.store.setTasbih(value);
    setState(() {});
    try {
      await pending;
    } catch (_) {
      if (mounted && request == countRequest) {
        setState(() {});
        message(context, context.ui('Could not save the Tasbih count.'));
      }
    }
  }

  Future<void> selectStone(_Stone selected) async {
    if (savingStone || selected == stone) return;
    final previous = stone;
    setState(() {
      stone = selected;
      savingStone = true;
    });
    try {
      await widget.store.setTasbihStone(selected.name);
    } catch (_) {
      if (mounted) {
        setState(() => stone = previous);
        message(context, context.ui('Could not save the Tasbih stone.'));
      }
    } finally {
      if (mounted) setState(() => savingStone = false);
    }
  }

  Future<void> reset() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AppDialog(
        icon: Icons.restart_alt,
        title: context.ui('Reset counter?'),
        content: Text(context.ui('Start your Tasbih count again from zero.')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.ui('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.ui('Reset')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    beadQueued = false;
    motion.value = 1;
    await updateCount(0);
  }

  @override
  void dispose() {
    motion.dispose();
    feedbackClock.stop();
    super.dispose();
  }

  int goal = 33;
  int phrase = 0;
  static const phrases = [
    'سُبْحَانَ اللَّهِ',
    'الْحَمْدُ لِلَّهِ',
    'اللَّهُ أَكْبَرُ',
  ];

  Future<void> openStones() async {
    final selected = await showModalBottomSheet<_Stone>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) {
        final colors = Theme.of(context).colorScheme;
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        context.ui('Choose your stone'),
                        style: TextStyle(fontFamily: 'serif', fontSize: 25),
                      ),
                    ),
                    IconButton(
                      tooltip: context.ui('Close'),
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Center(
                  child: Wrap(
                    spacing: 3,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      for (final option in _Stone.values)
                        Semantics(
                          selected: stone == option,
                          button: true,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () => Navigator.pop(context, option),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: SizedBox(
                                width: 61,
                                child: Column(
                                  children: [
                                    Container(
                                      width: 54,
                                      height: 54,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: stone == option
                                              ? colors.primary
                                              : Colors.transparent,
                                          width: 2,
                                        ),
                                      ),
                                      child: CustomPaint(
                                        painter: _StonePreview(option),
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    Text(
                                      context.ui(option.label),
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontFamily: 'serif',
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (mounted && selected != null) await selectStone(selected);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Text(
          context.ui('Tasbih'),
          style: TextStyle(
            fontFamily: 'serif',
            fontSize: 29,
            color: colors.primary,
          ),
        ),
        actions: [
          IconButton(
            tooltip: context.ui('Tasbih options'),
            onPressed: savingStone ? null : openStones,
            icon: const Icon(Icons.more_horiz),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, size) => Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: countBead,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: RepaintBoundary(
                  child: CustomPaint(
                    key: const ValueKey('tasbih-beads'),
                    size: Size(
                      size.maxWidth,
                      math.min(size.maxHeight * .48, size.maxWidth * .82),
                    ),
                    painter: _BeadTrack(motion, stone),
                  ),
                ),
              ),
            ),
            Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      Text(
                        context.ui('A moment of dhikr'),
                        style: TextStyle(
                          fontFamily: 'serif',
                          fontStyle: FontStyle.italic,
                          fontSize: 18,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      SizedBox(
                        height: (size.maxHeight * .10).clamp(10.0, 64.0),
                      ),
                      PopupMenuButton<int>(
                        tooltip: context.ui('Choose dhikr'),
                        initialValue: phrase,
                        onSelected: (value) => setState(() => phrase = value),
                        itemBuilder: (context) => [
                          for (var i = 0; i < phrases.length; i++)
                            PopupMenuItem(
                              value: i,
                              child: Text(
                                phrases[i],
                                textDirection: TextDirection.rtl,
                                style: const TextStyle(fontSize: 24),
                              ),
                            ),
                        ],
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                phrases[phrase],
                                textDirection: TextDirection.rtl,
                                style: const TextStyle(fontSize: 31),
                              ),
                              const SizedBox(width: 5),
                              const Icon(Icons.keyboard_arrow_down),
                            ],
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          SizedBox(
                            width: 76,
                            child: Column(
                              children: [
                                Tooltip(
                                  message: context.ui('Reset counter'),
                                  child: TextButton(
                                    onPressed: count == 0 ? null : reset,
                                    child: Column(
                                      children: [
                                        Icon(Icons.restart_alt),
                                        Text(context.ui('Reset')),
                                      ],
                                    ),
                                  ),
                                ),
                                PopupMenuButton<int>(
                                  tooltip: context.ui('Goal {0}', goal),
                                  initialValue: goal,
                                  onSelected: (value) =>
                                      setState(() => goal = value),
                                  itemBuilder: (context) => [
                                    for (final value in [33, 99, 100])
                                      PopupMenuItem(
                                        value: value,
                                        child: Text('$value'),
                                      ),
                                  ],
                                  child: Padding(
                                    padding: const EdgeInsets.all(8),
                                    child: Column(
                                      children: [
                                        const Icon(Icons.outlined_flag),
                                        Text(context.ui('Goal {0}', goal)),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: countBead,
                              child: Column(
                                children: [
                                  Semantics(
                                    liveRegion: true,
                                    label: context.ui(
                                      'Tasbih count: {0}',
                                      count,
                                    ),
                                    excludeSemantics: true,
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        '$count',
                                        style: TextStyle(
                                          fontFamily: 'serif',
                                          fontWeight: FontWeight.bold,
                                          fontSize: size.maxHeight < 480
                                              ? 70
                                              : 118,
                                          height: 1.1,
                                          color: colors.onSurface,
                                        ),
                                      ),
                                    ),
                                  ),
                                  Text(
                                    count >= goal
                                        ? context.ui('Goal reached')
                                        : context.ui('of {0}', goal),
                                    style: const TextStyle(
                                      fontFamily: 'serif',
                                      fontSize: 22,
                                      fontStyle: FontStyle.italic,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  LinearProgressIndicator(
                                    value: (count / goal).clamp(0.0, 1.0),
                                    minHeight: 4,
                                    borderRadius: BorderRadius.circular(5),
                                    color: colors.secondary,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 76),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BeadTrack extends CustomPainter {
  _BeadTrack(this.motion, this.stone) : super(repaint: motion);

  final Animation<double> motion;
  final _Stone stone;

  @override
  void paint(Canvas canvas, Size size) {
    Offset point(double t) => Offset(
      size.width * (-.12 + t * 1.24),
      size.height * (.13 + .99 * math.pow(1 - t, 2.4)),
    );
    final path = Path()..moveTo(point(0).dx, point(0).dy);
    for (var i = 1; i <= 40; i++) {
      final position = point(i / 40);
      path.lineTo(position.dx, position.dy);
    }
    canvas.drawPath(
      path.shift(const Offset(0, 4)),
      Paint()
        ..color = const Color(0x40312312)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xffb29c79)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.5,
    );
    canvas.drawPath(
      path.shift(const Offset(0, -1)),
      Paint()
        ..color = const Color(0xfff8ebd4)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    final radius = (size.width * .061).clamp(12.0, 34.0);
    final t = Curves.easeInOutCubic.transform(motion.value);
    const from = [.07, .16, .25, .35, .46, .78, .89];
    const to = [.16, .25, .35, .46, .78, .89, 1.0];
    for (var i = 0; i < from.length; i++) {
      final progress = i == 4 ? t : Curves.easeOut.transform(t);
      _drawBead(
        canvas,
        point(from[i] + (to[i] - from[i]) * progress),
        radius,
        stone,
        i == 4 ? t : 0,
      );
    }
  }

  @override
  bool shouldRepaint(_BeadTrack oldDelegate) =>
      motion != oldDelegate.motion || stone != oldDelegate.stone;
}

class _StonePreview extends CustomPainter {
  const _StonePreview(this.stone);

  final _Stone stone;

  @override
  void paint(Canvas canvas, Size size) => _drawBead(
    canvas,
    size.center(Offset.zero),
    size.shortestSide * .40,
    stone,
    0,
  );

  @override
  bool shouldRepaint(_StonePreview oldDelegate) => stone != oldDelegate.stone;
}

void _drawBead(
  Canvas canvas,
  Offset center,
  double radius,
  _Stone stone,
  double roll,
) {
  final rect = Rect.fromCircle(center: center, radius: radius);
  canvas.drawOval(
    rect.shift(Offset(2, radius * .28)),
    Paint()
      ..color = const Color(0x590c0804)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, radius * .22),
  );
  canvas.drawCircle(
    center,
    radius,
    Paint()..shader = stone.polish.createShader(rect),
  );
  canvas.save();
  canvas.clipPath(Path()..addOval(rect));
  canvas.translate(center.dx, center.dy);
  canvas.rotate(roll * 2);
  if (stone == _Stone.wood) {
    final grain = Paint()..style = PaintingStyle.stroke;
    for (var i = 0; i < 38; i++) {
      final y = (i / 18 - 1) * radius;
      final path = Path()..moveTo(-radius, y);
      for (var j = 1; j <= 16; j++) {
        final x = j / 8 - 1;
        final bend =
            .12 * math.sin(3 * x + i * .13) + .028 * math.sin(9 * x + i * .52);
        path.lineTo(radius * x, y + radius * bend);
      }
      grain
        ..color = i % 4 == 0 ? const Color(0x76ffcf8d) : const Color(0x79432010)
        ..strokeWidth = radius * (i % 5 == 0 ? .051 : .018);
      canvas.drawPath(path, grain);
    }
  } else {
    final grain = Paint()
      ..color = (stone == _Stone.lapis ? const Color(0xffefbe63) : stone.shade)
          .withValues(alpha: stone == _Stone.onyx ? .18 : .36)
      ..strokeWidth = radius * .035
      ..style = PaintingStyle.stroke;
    for (var i = 0; i < 9; i++) {
      final y = (i - 4) * radius * .22;
      final vein = Path()..moveTo(-radius, y);
      for (var j = 1; j <= 8; j++) {
        vein.lineTo(
          radius * (j / 4 - 1),
          y + radius * .19 * math.sin(i * 7 + j * 1.9),
        );
      }
      canvas.drawPath(vein, grain);
    }
  }
  canvas.restore();
  final highlight = Rect.fromCenter(
    center: center.translate(-radius * .34, -radius * .47),
    width: radius * .92,
    height: radius * .62,
  );
  canvas.drawOval(
    highlight,
    Paint()
      ..shader = RadialGradient(
        colors: [
          stone == _Stone.wood
              ? const Color(0x68ffe1ba)
              : const Color(0xbfffffff),
          Colors.transparent,
        ],
      ).createShader(highlight),
  );
}
