import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_language.dart';
import '../models/record.dart';
import '../services/native_platform.dart';
import '../services/qibla_direction.dart';
import '../widgets/screen_actions.dart';

class QiblaScreen extends StatefulWidget {
  const QiblaScreen({super.key, this.clock = DateTime.now});

  final DateTime Function() clock;

  @override
  State<QiblaScreen> createState() => _QiblaScreenState();
}

class _QiblaScreenState extends State<QiblaScreen> with WidgetsBindingObserver {
  Record reading = {};
  StreamSubscription<Record>? subscription;
  Timer? watchdog;
  double? stableSince;
  double? previousHeadingTime;
  bool nearTarget = false;
  double? previousHeading;
  (double, double)? coordinates;
  double? bearing;
  double? offset;
  bool aligned = false;
  bool showCalibration = false;
  double? calibrationSampleTime;
  double? poorHeadingSince;
  double? recoveredHeadingSince;
  bool haptics = true;
  final compassUpdates = ValueNotifier(0);
  bool sensorError = false;
  bool waiting = true;
  QiblaSignal signal = QiblaSignal.poor;

  String tr(String en, String ar, String ur) =>
      switch (Localizations.localeOf(context).languageCode) {
        'ar' => ar,
        'ur' => ur,
        _ => context.ui(en),
      };

  Widget localizedLayout(Widget child) => Directionality(
    textDirection: tr('en', 'ar', 'ur') == 'en'
        ? TextDirection.ltr
        : TextDirection.rtl,
    child: child,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    listen();
  }

  void listen() {
    if (subscription != null) return;
    subscription = NativePlatform.compass
        .receiveBroadcastStream()
        .cast<Record>()
        .listen(
          (event) {
            if (!mounted || subscription == null) return;
            setState(() {
              reading = event;
              waiting = false;
              sensorError = false;
              evaluate();
            });
          },
          onError: (Object error) {
            if (!mounted || subscription == null) return;
            setState(() {
              reading = {};
              waiting = false;
              sensorError = true;
              evaluate();
            });
          },
        );
    watchdog = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        waiting = false;
        evaluate();
      });
    });
  }

  void stop() {
    final active = subscription;
    subscription = null;
    unawaited(active?.cancel());
    watchdog?.cancel();
    reading = {};
    evaluate();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      setState(() => waiting = true);
      listen();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      setState(stop);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    stop();
    compassUpdates.dispose();
    super.dispose();
  }

  double? value(String key) {
    final result = (reading[key] as num?)?.toDouble();
    return result != null && result.isFinite ? result : null;
  }

  void evaluate() {
    final now = widget.clock();
    final latitude = value('latitude');
    final longitude = value('longitude');
    if (latitude != null && longitude != null) {
      final next = (latitude, longitude);
      if (next != coordinates) {
        coordinates = next;
        bearing = qiblaBearing(latitude, longitude);
      }
    } else {
      bearing = null;
      coordinates = null;
    }

    final heading = value('heading');
    final headingTime = value('headingTime');
    final locationAccuracy = value('locationAccuracy');
    final locationFresh = isFreshQiblaReading(
      now,
      value('locationTime'),
      const Duration(minutes: 2),
    );
    final headingFresh =
        heading != null &&
        heading >= 0 &&
        heading < 360 &&
        isFreshQiblaReading(now, headingTime, const Duration(seconds: 2));
    final oldHeading = previousHeading;
    final oldTime = previousHeadingTime;
    final newSample =
        headingFresh &&
        headingTime != null &&
        (oldTime == null || headingTime > oldTime);
    final stable =
        newSample &&
        oldHeading != null &&
        oldTime != null &&
        headingTime - oldTime <= 650 &&
        bearingOffset(heading, oldHeading).abs() <= 2;
    if (newSample || !headingFresh) {
      previousHeading = headingFresh ? heading : null;
      previousHeadingTime = headingFresh ? headingTime : null;
    }
    // Near the target, a small change in location can greatly change bearing.
    nearTarget =
        latitude != null &&
        longitude != null &&
        (latitude - kaabaLatitude).abs() < .02 &&
        bearingOffset(longitude, kaabaLongitude).abs() < .02;
    final accuracy = value('headingAccuracy');
    final nativeCalibration = reading['headingNeedsCalibration'] == true;
    final poorHeading =
        nativeCalibration ||
        (accuracy != null && (accuracy < 0 || accuracy > 15));
    final locationUsable =
        locationFresh &&
        !nearTarget &&
        bearing != null &&
        locationAccuracy != null &&
        locationAccuracy >= 0 &&
        locationAccuracy <= 1000;
    signal = qiblaSignal(
      headingAccuracy: nativeCalibration ? null : accuracy,
      locationAccuracy: locationAccuracy,
      headingFresh: headingFresh,
      locationFresh: locationUsable,
    );
    updateCalibration(
      available:
          locationUsable &&
          !sensorError &&
          reading['headingAvailable'] != false,
      sampleTime:
          isFreshQiblaReading(now, headingTime, const Duration(seconds: 2))
          ? headingTime
          : null,
      poorHeading: poorHeading,
    );
    final direction = bearing;
    offset =
        !showCalibration &&
            direction != null &&
            headingFresh &&
            signal != QiblaSignal.poor
        ? bearingOffset(direction, heading)
        : null;
    final eligible = signal == QiblaSignal.good && (offset?.abs() ?? 180) <= 3;
    final wasAligned = aligned;
    if (!eligible || (newSample && !stable)) {
      stableSince = null;
      aligned = false;
    } else if (stable) {
      final start = stableSince ?? headingTime;
      stableSince = start;
      aligned = headingTime - start >= 1000;
    }
    compassUpdates.value++;
    if (aligned && !wasAligned && haptics) {
      unawaited(HapticFeedback.selectionClick());
    }
  }

  void updateCalibration({
    required bool available,
    required double? sampleTime,
    required bool poorHeading,
  }) {
    if (!available || sampleTime == null) {
      showCalibration = false;
      calibrationSampleTime = null;
      poorHeadingSince = null;
      recoveredHeadingSince = null;
      return;
    }
    final previousSample = calibrationSampleTime;
    if (previousSample != null && sampleTime <= previousSample) return;
    calibrationSampleTime = sampleTime;
    if (previousSample != null && sampleTime - previousSample > 1500) {
      poorHeadingSince = null;
      recoveredHeadingSince = null;
    }
    if (poorHeading) {
      recoveredHeadingSince = null;
      poorHeadingSince ??= sampleTime;
      if (sampleTime - poorHeadingSince! >= 2000) showCalibration = true;
      return;
    }

    poorHeadingSince = null;
    if (!showCalibration) return;
    if (signal == QiblaSignal.poor) {
      recoveredHeadingSince = null;
      return;
    }
    recoveredHeadingSince ??= sampleTime;
    if (sampleTime - recoveredHeadingSince! >= 1000) {
      showCalibration = false;
      recoveredHeadingSince = null;
    }
  }

  void requestLocation() => runAction(context, () async {
    await NativePlatform.channel.invokeMethod<void>('requestLocation');
  });

  String get locationHint {
    if (reading['locationState'] == 'denied') {
      return tr(
        'Allow location in device settings.',
        'اسمح بالموقع من إعدادات الجهاز.',
        'آلے کی ترتیبات میں مقام کی اجازت دیں۔',
      );
    }
    if (reading['locationState'] == 'disabled') {
      return tr(
        'Turn on location services.',
        'فعّل خدمات الموقع.',
        'مقام کی خدمات فعال کریں۔',
      );
    }
    if (reading['locationState'] == 'permission') {
      return tr(
        'Use your location to calculate the Qibla bearing.',
        'استخدم موقعك لحساب اتجاه القبلة.',
        'قبلے کا زاویہ معلوم کرنے کے لیے اپنا مقام استعمال کریں۔',
      );
    }
    return tr(
      'Location needs updating. Try an open area.',
      'يلزم تحديث الموقع. جرّب مكانًا مفتوحًا.',
      'مقام تازہ کرنا ضروری ہے۔ کھلی جگہ پر جائیں۔',
    );
  }

  int degrees(double angle) => angle.round() % 360;

  void details(BuildContext context) {
    final location = value('locationAccuracy')?.round();
    final heading = value('headingAccuracy')?.round();
    showModalBottomSheet<void>(
      context: context,
      builder: (context) => localizedLayout(
        SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              ListTile(
                title: Text(
                  tr(
                    'Estimated heading uncertainty',
                    'الشك المقدّر في الاتجاه',
                    'سمت کی تخمینی غیر یقینی',
                  ),
                ),
                subtitle: Text(heading == null ? '—' : '$heading°'),
              ),
              ListTile(
                title: Text(
                  tr(
                    'Reported location uncertainty',
                    'دقة الموقع المبلّغ عنها',
                    'مقام کی بتائی گئی غیر یقینی',
                  ),
                ),
                subtitle: Text(location == null ? '—' : '$location m'),
              ),
              StatefulBuilder(
                builder: (context, update) => SwitchListTile(
                  title: Text(
                    tr(
                      'Alignment vibration',
                      'اهتزاز عند المحاذاة',
                      'سیدھ پر وائبریشن',
                    ),
                  ),
                  value: haptics,
                  onChanged: (value) => update(() => haptics = value),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void openCompass() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => ValueListenableBuilder<int>(
          valueListenable: compassUpdates,
          builder: (context, _, _) => buildCompass(context),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final turn = offset;
    final direction = aligned
        ? tr('Facing Qibla', 'أنت باتجاه القبلة', 'آپ کا رخ قبلے کی طرف ہے')
        : turn == null
        ? tr('Direction uncertain', 'الاتجاه غير مؤكد', 'سمت غیر یقینی ہے')
        : turn.abs() <= 3
        ? tr('Hold still', 'اثبت الهاتف', 'فون کو ساکن رکھیں')
        : turn < 0
        ? tr('Qibla is left', 'القبلة إلى اليسار', 'قبلہ بائیں طرف ہے')
        : tr('Qibla is right', 'القبلة إلى اليمين', 'قبلہ دائیں طرف ہے');

    return localizedLayout(
      Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            if (showCalibration)
              const SafeArea(
                child: Center(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(24, 72, 24, 60),
                    child: _CalibrationGuide(),
                  ),
                ),
              )
            else
              _QiblaPanorama(
                offset: turn,
                label: tr(
                  'Masjid al-Haram panorama',
                  'صورة بانورامية للمسجد الحرام',
                  'مسجد الحرام کا پینوراما',
                ),
                unavailable: tr(
                  'Waiting for a reliable direction',
                  'بانتظار اتجاه موثوق',
                  'قابل اعتماد سمت کا انتظار ہے',
                ),
              ),
            SafeArea(
              minimum: const EdgeInsets.all(12),
              child: Stack(
                children: [
                  Align(
                    alignment: Alignment.topLeft,
                    child: IconButton(
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.black54,
                        foregroundColor: Colors.white,
                      ),
                      tooltip: MaterialLocalizations.of(context)
                          .backButtonTooltip,
                      onPressed: () => Navigator.maybePop(context),
                      icon: const BackButtonIcon(),
                    ),
                  ),
                  Align(
                    alignment: Alignment.topRight,
                    child: TextButton(
                      style: TextButton.styleFrom(
                        backgroundColor: Colors.black54,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: openCompass,
                      child: Text(tr('Compass', 'البوصلة', 'قبلہ نما')),
                    ),
                  ),
                  if (turn != null)
                    Align(
                      alignment: Alignment.topCenter,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 56),
                        child: Semantics(
                          label: direction,
                          liveRegion: true,
                          child: DecoratedBox(
                            decoration: const BoxDecoration(
                              color: Colors.black54,
                              shape: BoxShape.circle,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: Icon(
                                aligned
                                    ? Icons.arrow_downward_rounded
                                    : turn.abs() <= 3
                                    ? Icons.arrow_upward_rounded
                                    : turn < 0
                                    ? Icons.arrow_back_rounded
                                    : Icons.arrow_forward_rounded,
                                color: aligned
                                    ? const Color(0xff79ed9a)
                                    : Colors.white,
                                textDirection: TextDirection.ltr,
                                size: 36,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: showCalibration
                        ? null
                        : !waiting && bearing == null
                        ? FilledButton(
                            onPressed: requestLocation,
                            child: Text(
                              tr(
                                'Use location',
                                'استخدم الموقع',
                                'مقام استعمال کریں',
                              ),
                            ),
                          )
                        : DecoratedBox(
                            decoration: BoxDecoration(
                              color: Colors.black54,
                              borderRadius: BorderRadius.circular(24),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 10,
                              ),
                              child: Text(
                                tr(
                                  'Keep your phone flat and turn slowly.',
                                  'أبقِ هاتفك أفقيًا واستدر ببطء.',
                                  'فون ہموار رکھیں اور آہستہ مڑیں۔',
                                ),
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Colors.white),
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
  }

  Widget buildCompass(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final latestBearing =
        isFreshQiblaReading(
          widget.clock(),
          value('locationTime'),
          const Duration(minutes: 2),
        )
        ? bearing
        : null;
    final turn = offset;
    return localizedLayout(
      Scaffold(
        appBar: AppBar(
          centerTitle: true,
          title: Text(
            tr('Qibla', 'القبلة', 'قبلہ'),
            style: TextStyle(fontFamily: 'serif', color: scheme.primary),
          ),
          actions: [
            IconButton(
              tooltip: tr(
                'Accuracy details',
                'تفاصيل الدقة',
                'درستگی کی تفصیل',
              ),
              onPressed: () => details(context),
              icon: const Icon(Icons.info_outline),
            ),
          ],
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
            children: [
              Text(
                tr('Prayer direction', 'اتجاه الصلاة', 'نماز کی سمت'),
                textAlign: TextAlign.center,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: scheme.primary,
                  letterSpacing: 2,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                waiting
                    ? tr(
                        'Finding your direction',
                        'جارٍ تحديد الاتجاه',
                        'آپ کی سمت معلوم کی جا رہی ہے',
                      )
                    : tr('Find the Qibla', 'اعثر على القبلة', 'قبلہ تلاش کریں'),
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontFamily: 'serif',
                  color: scheme.primary,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 10),
              const SizedBox(height: 18),
              if (showCalibration)
                const _CalibrationGuide()
              else
                Center(
                  child: RepaintBoundary(
                    child: SizedBox.square(
                      dimension: math.min(
                        340,
                        math.max(100, MediaQuery.sizeOf(context).width - 48),
                      ),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(end: aligned ? 1 : 0),
                        duration:
                            !aligned || MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 240),
                        builder: (context, ring, _) => CustomPaint(
                          painter: _Dial(
                            scheme,
                            turn,
                            turn == null ? null : value('heading'),
                            ring,
                            [
                              tr('N', 'ش', 'ش'),
                              tr('E', 'ق', 'م'),
                              tr('S', 'ج', 'ج'),
                              tr('W', 'غ', 'مغ'),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 18),
              const SizedBox(height: 6),
              Center(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: turn == null
                        ? scheme.surfaceContainer
                        : scheme.primary,
                    borderRadius: BorderRadius.circular(28),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 10,
                    ),
                    child: Text(
                      turn == null
                          ? nearTarget
                                ? tr(
                                    'Follow local prayer-direction markers.',
                                    'اتبع علامات اتجاه الصلاة المحلية.',
                                    'مقامی قبلہ نشانات استعمال کریں۔',
                                  )
                                : latestBearing == null
                                ? locationHint
                                : sensorError ||
                                      reading['headingAvailable'] == false
                                ? tr(
                                    'Compass sensor unavailable.',
                                    'مستشعر البوصلة غير متاح.',
                                    'کمپاس سینسر دستیاب نہیں۔',
                                  )
                                : tr(
                                    'Direction uncertain',
                                    'الاتجاه غير مؤكد',
                                    'سمت غیر یقینی ہے',
                                  )
                          : aligned
                          ? tr(
                              'Facing Qibla',
                              'أنت باتجاه القبلة',
                              'آپ کا رخ قبلے کی طرف ہے',
                            )
                          : turn.abs() < .5
                          ? tr('Hold still', 'اثبت الهاتف', 'فون کو ساکن رکھیں')
                          : turn > 0
                          ? context.ui('Turn right {0}°', turn.abs().round())
                          : context.ui('Turn left {0}°', turn.abs().round()),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'serif',
                        color: turn == null
                            ? scheme.onSurface
                            : scheme.onPrimary,
                        fontSize: turn == null ? 16 : 22,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              if (latestBearing != null)
                Text(
                  context.ui('{0}° from true north', degrees(latestBearing)),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium,
                ),
              const SizedBox(height: 18),
              if (latestBearing == null)
                OutlinedButton(
                  onPressed: requestLocation,
                  child: Text(
                    tr('Use location', 'استخدم الموقع', 'مقام استعمال کریں'),
                  ),
                ),
              const SizedBox(height: 14),
              Text(
                tr(
                  'Keep your phone flat and away from magnets.',
                  'أبقِ الهاتف أفقيًا وبعيدًا عن المغناطيس.',
                  'فون ہموار اور مقناطیس سے دور رکھیں۔',
                ),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CalibrationGuide extends StatefulWidget {
  const _CalibrationGuide();

  @override
  State<_CalibrationGuide> createState() => _CalibrationGuideState();
}

class _CalibrationGuideState extends State<_CalibrationGuide>
    with SingleTickerProviderStateMixin {
  late final motion = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 4),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      motion.stop();
      motion.value = .15;
    } else if (!motion.isAnimating) {
      motion.repeat();
    }
  }

  @override
  void dispose() {
    motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
      liveRegion: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Card(
          color: colors.surfaceContainer,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  context.ui('Calibrate your compass'),
                  style: theme.textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                RepaintBoundary(
                  child: CustomPaint(
                    size: const Size(200, 108),
                    painter: _CalibrationMotion(motion, colors),
                  ),
                ),
                Text(
                  context.ui('Move your phone slowly in a figure eight.'),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  context.ui(
                    'If the reading stays weak, move away from magnets or metal.',
                  ),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CalibrationMotion extends CustomPainter {
  _CalibrationMotion(this.motion, this.colors) : super(repaint: motion);

  final Animation<double> motion;
  final ColorScheme colors;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    Offset point(double angle) =>
        center +
        Offset(
          size.width * .36 * math.sin(angle),
          size.height * .26 * math.sin(angle * 2),
        );

    final path = Path()..moveTo(center.dx, center.dy);
    for (var i = 1; i <= 64; i++) {
      final next = point(i * math.pi / 32);
      path.lineTo(next.dx, next.dy);
    }
    final pen = Paint()
      ..color = colors.primary.withAlpha(100)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2;
    canvas.drawPath(path, pen);

    final angle = motion.value * math.pi * 2;
    final phone = point(angle);
    canvas.save();
    canvas.translate(phone.dx, phone.dy);
    canvas.rotate(.44 * math.sin(angle));
    final frame = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-9, -15, 18, 30),
      const Radius.circular(4),
    );
    canvas.drawRRect(frame, Paint()..color = colors.primaryContainer);
    canvas.drawRRect(frame, pen..color = colors.primary);
    canvas.drawLine(const Offset(-3, 10), const Offset(3, 10), pen);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CalibrationMotion oldDelegate) =>
      motion != oldDelegate.motion || colors != oldDelegate.colors;
}

class _QiblaPanorama extends StatelessWidget {
  const _QiblaPanorama({
    required this.offset,
    required this.label,
    required this.unavailable,
  });

  final double? offset;
  final String label;
  final String unavailable;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final turn = offset;
    return turn == null
        ? ColoredBox(
            color: colors.surfaceContainer,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Text(unavailable, textAlign: TextAlign.center),
              ),
            ),
          )
        : Semantics(
            image: true,
            label: label,
            child: LayoutBuilder(
              builder: (context, dimensions) {
                // The Kaaba sits at the center of the 2:1 panorama.
                final width = math.max(
                  dimensions.maxWidth * 360 / 110,
                  dimensions.maxHeight * 2,
                );
                final left =
                    (dimensions.maxWidth - width) / 2 + (turn / 360) * width;
                final view = const Image(
                  image: AssetImage('assets/images/qibla_panorama.jpg'),
                  fit: BoxFit.fill,
                  excludeFromSemantics: true,
                );
                return Stack(
                  children: [
                    for (final copy in [-1, 0, 1])
                      Positioned(
                        left: left + copy * width,
                        top: (dimensions.maxHeight - width / 2) / 2,
                        width: width,
                        height: width / 2,
                        child: view,
                      ),
                  ],
                );
              },
            ),
          );
  }
}

class _Dial extends CustomPainter {
  const _Dial(
    this.scheme,
    this.offset,
    this.heading,
    this.alignmentRing,
    this.cardinals,
  );

  final ColorScheme scheme;
  final double? offset;
  final double? heading;
  final double alignmentRing;
  final List<String> cardinals;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    final fill = Paint()..color = scheme.secondaryContainer.withAlpha(100);
    canvas.drawCircle(center, radius - 2, fill);
    final ring = Paint()
      ..color = Color.lerp(
        scheme.secondary.withAlpha(155),
        scheme.primary,
        alignmentRing,
      )!
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1 + alignmentRing * 2;
    canvas.drawCircle(center, radius - 2, ring);
    canvas.drawCircle(center, radius - 7, ring);
    final rotation = -(heading ?? 0) * math.pi / 180;
    for (var i = 0; i < 60; i++) {
      final angle = i * math.pi / 30 + rotation;
      final vector = Offset(math.sin(angle), -math.cos(angle));
      canvas.drawLine(
        center + vector * (radius - 9),
        center + vector * (radius - (i % 5 == 0 ? 20 : 14)),
        ring,
      );
    }
    for (var i = 0; i < cardinals.length; i++) {
      final angle = rotation + i * math.pi / 2;
      final label = TextPainter(
        text: TextSpan(
          text: cardinals[i],
          style: TextStyle(
            fontFamily: 'serif',
            color: scheme.primary,
            fontSize: 21,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final point =
          center + Offset(math.sin(angle), -math.cos(angle)) * (radius - 38);
      label.paint(canvas, point - label.size.center(Offset.zero));
      label.dispose();
    }
    final turn = offset;
    if (turn == null) return;
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(turn * math.pi / 180);
    for (var y = radius * .58; y < radius - 17; y += 7) {
      canvas.drawLine(Offset(0, -y), Offset(0, -y - 3), ring);
    }
    final arrow = Path()
      ..moveTo(0, -radius * .58)
      ..lineTo(radius * .057, 0)
      ..quadraticBezierTo(0, radius * .09, -radius * .057, 0)
      ..close();
    canvas.drawPath(arrow, fill..color = scheme.primary);
    canvas.drawCircle(Offset.zero, 8, fill..color = scheme.secondaryContainer);
    canvas.drawCircle(Offset.zero, 3, fill..color = scheme.primary);
    final marker = Offset(0, -radius + 16);
    canvas.drawCircle(marker, 13, fill..color = scheme.secondaryContainer);
    canvas.drawCircle(marker, 13, ring);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: marker, width: 13, height: 12),
        const Radius.circular(2),
      ),
      fill..color = scheme.primary,
    );
    canvas.drawLine(
      marker.translate(-6, -2),
      marker.translate(6, -2),
      ring..color = scheme.secondaryContainer,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Dial oldDelegate) =>
      scheme != oldDelegate.scheme ||
      offset != oldDelegate.offset ||
      heading != oldDelegate.heading ||
      cardinals.join() != oldDelegate.cardinals.join() ||
      alignmentRing != oldDelegate.alignmentRing;
}
