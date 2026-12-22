import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_language.dart';
import '../models/record.dart';
import '../services/native_platform.dart';
import '../services/prayer_schedule.dart';
import '../widgets/app_dialog.dart';
import '../widgets/home_page_header.dart';
import '../widgets/home_surface.dart';

class PrayerTimesScreen extends StatefulWidget {
  const PrayerTimesScreen({required this.schedule, super.key});

  final PrayerSchedule schedule;

  @override
  State<PrayerTimesScreen> createState() => _PrayerTimesScreenState();
}

class _PrayerTimesScreenState extends State<PrayerTimesScreen> {
  StreamSubscription<Record>? location;
  Timer? timeout;
  String? status;
  bool saving = false;
  int tab = 0;

  PrayerSchedule get schedule => widget.schedule;

  @override
  void dispose() {
    timeout?.cancel();
    unawaited(location?.cancel());
    super.dispose();
  }

  Future<void> perform(Future<void> Function() action) async {
    if (saving) return;
    setState(() {
      saving = true;
      status = null;
    });
    try {
      await action();
    } on PlatformException {
      if (mounted) setState(() => status = 'Could not update prayer settings.');
    } on MissingPluginException {
      if (mounted) setState(() => status = 'Could not update prayer settings.');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> locate() async {
    if (location != null) return;
    setState(() => status = 'Finding your location…');
    void finish() {
      timeout?.cancel();
      unawaited(location?.cancel());
      location = null;
    }

    location = NativePlatform.compass
        .receiveBroadcastStream()
        .cast<Record>()
        .listen(
          (reading) {
            final lat = (reading['latitude'] as num?)?.toDouble();
            final lon = (reading['longitude'] as num?)?.toDouble();
            final time = (reading['locationTime'] as num?)?.toInt();
            final now = DateTime.now().millisecondsSinceEpoch;
            if (lat != null &&
                lon != null &&
                time != null &&
                now - time >= -1000 &&
                now - time <= 120000) {
              finish();
              if (!mounted) return;
              unawaited(
                perform(
                  () => schedule.save(() {
                    schedule.latitude = lat;
                    schedule.longitude = lon;
                  }),
                ),
              );
            }
          },
          onError: (Object _) {
            finish();
            if (mounted) {
              setState(() => status = 'Could not find your location.');
            }
          },
        );
    timeout = Timer(const Duration(seconds: 25), () {
      finish();
      if (mounted) setState(() => status = 'Could not find your location.');
    });
    try {
      await NativePlatform.channel.invokeMethod<void>('requestLocation');
    } on PlatformException {
      finish();
      if (mounted) setState(() => status = 'Could not find your location.');
    } on MissingPluginException {
      finish();
      if (mounted) setState(() => status = 'Could not find your location.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final material = MaterialLocalizations.of(context);
    String time(DateTime value) => material.formatTimeOfDay(
      TimeOfDay.fromDateTime(value),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );

    return Scaffold(
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (selected) => setState(() => tab = selected),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.schedule_outlined),
            selectedIcon: const Icon(Icons.schedule_rounded),
            label: context.ui('Times'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.tune_outlined),
            selectedIcon: const Icon(Icons.tune_rounded),
            label: context.ui('Settings'),
          ),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListenableBuilder(
              listenable: schedule,
              builder: (context, _) {
                final now = DateTime.now();
                final entries = schedule.times(now);
                final next = schedule.next(now);
                final advanced = tab == 1;
                return ListView(
                  key: PageStorageKey(tab),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  children: [
                    HomePageHeader(
                      title: context.ui(
                        advanced ? 'Prayer settings' : 'Prayer Times',
                      ),
                      subtitle: advanced
                          ? context.ui('Calculation preferences')
                          : material.formatFullDate(now),
                      onBack: () => Navigator.maybePop(context),
                      artwork: Icon(
                        advanced ? Icons.tune_rounded : Icons.mosque_outlined,
                        size: 51,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (advanced)
                      _calculationSettings(context)
                    else if (next != null) ...[
                      HomeSurface(
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Row(
                            children: [
                              Icon(
                                Icons.nightlight_outlined,
                                size: 32,
                                color: colors.secondary,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      context.ui('Next prayer'),
                                      style: theme.textTheme.labelMedium,
                                    ),
                                    Text(
                                      context.ui(next.name),
                                      style: theme.textTheme.headlineSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.bold,
                                            color: colors.primary,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                time(next.time),
                                style: theme.textTheme.titleLarge?.copyWith(
                                  color: colors.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      HomeSurface(
                        child: Column(
                          children: [
                            for (final (index, entry) in entries.indexed) ...[
                              if (index > 0)
                                const Divider(
                                  height: 1,
                                  indent: 16,
                                  endIndent: 16,
                                ),
                              ListTile(
                                leading: Icon(
                                  const [
                                    Icons.wb_twilight_outlined,
                                    Icons.wb_sunny_outlined,
                                    Icons.light_mode_outlined,
                                    Icons.nightlight_outlined,
                                    Icons.nights_stay_outlined,
                                  ][index],
                                  color: colors.secondary,
                                ),
                                title: Text(context.ui(entry.name)),
                                trailing: Text(
                                  time(entry.time),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ] else
                      HomeSurface(
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Text(
                            context.ui(
                              schedule.hasLocation
                                  ? 'Prayer times are unavailable for this location.'
                                  : 'Use your location to see local prayer times.',
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                    if (status != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(
                          context.ui(status!),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    if (advanced || !schedule.hasLocation) ...[
                      const SizedBox(height: 12),
                      _locationButton(context),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _locationButton(BuildContext context) => OutlinedButton.icon(
    onPressed: saving || location != null ? null : locate,
    icon: const Icon(Icons.my_location),
    label: Text(
      context.ui(schedule.hasLocation ? 'Update location' : 'Use location'),
    ),
  );

  Widget _calculationSettings(BuildContext context) {
    final theme = Theme.of(context);
    const methods = [
      PrayerSchedule.defaultMethod,
      'North America',
      'Muslim World League',
      'Umm al-Qura',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HomeSurface(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const PreferenceIcon(Icons.wb_twilight_outlined),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        context.ui('Calculation method'),
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: methods.contains(schedule.method)
                        ? schedule.method
                        : PrayerSchedule.defaultMethod,
                    isExpanded: true,
                    borderRadius: BorderRadius.circular(14),
                    onChanged: saving
                        ? null
                        : (method) {
                            if (method != null) {
                              unawaited(
                                perform(
                                  () => schedule.save(
                                    () => schedule.method = method,
                                  ),
                                ),
                              );
                            }
                          },
                    items: [
                      for (final method in methods)
                        DropdownMenuItem(
                          value: method,
                          child: Text(
                            context.ui(method),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                  ),
                ),
                if (schedule.method == PrayerSchedule.defaultMethod)
                  Text(
                    context.ui('Fajr 18° · Isha 18°'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        HomeSurface(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: SwitchListTile(
              secondary: const PreferenceIcon(Icons.wb_sunny_outlined),
              title: Text(
                context.ui('Hanafi Asr'),
                style: theme.textTheme.titleMedium,
              ),
              subtitle: Text(
                context.ui(
                  schedule.hanafi ? 'Two shadow lengths' : 'One shadow length',
                ),
              ),
              value: schedule.hanafi,
              onChanged: saving
                  ? null
                  : (value) => perform(
                      () => schedule.save(() => schedule.hanafi = value),
                    ),
            ),
          ),
        ),
      ],
    );
  }
}
