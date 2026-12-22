import 'dart:convert';

import 'package:adhan/adhan.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'native_platform.dart';

typedef PrayerEntry = ({String name, DateTime time});

class PrayerSchedule extends ChangeNotifier {
  static const defaultMethod = 'Karachi';

  double? latitude;
  double? longitude;
  bool hanafi = true;
  String method = defaultMethod;
  bool _disposed = false;

  bool get hasLocation => latitude != null && longitude != null;

  Future<void> load() async {
    try {
      final saved = await NativePlatform.channel.invokeMethod<String>(
        'loadPrayerSettings',
      );
      if (saved == null || _disposed) return;
      final data = jsonDecode(saved) as Map<String, dynamic>;
      latitude = (data['latitude'] as num?)?.toDouble();
      longitude = (data['longitude'] as num?)?.toDouble();
      hanafi = data['hanafi'] != false;
      method = data['method'] as String? ?? defaultMethod;
      notifyListeners();
    } on PlatformException {
      // Prayer times can still be configured from the screen.
    } on MissingPluginException {
      // The app can be rendered without a native host.
    }
  }

  List<PrayerEntry> times(DateTime date) {
    final lat = latitude;
    final lon = longitude;
    if (lat == null || lon == null) return [];
    final parameters = switch (method) {
      'North America' => CalculationMethod.north_america.getParameters(),
      'Muslim World League' =>
        CalculationMethod.muslim_world_league.getParameters(),
      'Umm al-Qura' => CalculationMethod.umm_al_qura.getParameters(),
      _ => CalculationMethod.karachi.getParameters(),
    };
    parameters.madhab = hanafi ? Madhab.hanafi : Madhab.shafi;
    try {
      final schedule = PrayerTimes(
        Coordinates(lat, lon),
        DateComponents.from(date),
        parameters,
      );
      return [
        (name: 'Fajr', time: schedule.fajr.toLocal()),
        (name: 'Dhuhr', time: schedule.dhuhr.toLocal()),
        (name: 'Asr', time: schedule.asr.toLocal()),
        (name: 'Maghrib', time: schedule.maghrib.toLocal()),
        (name: 'Isha', time: schedule.isha.toLocal()),
      ];
    } on ArgumentError {
      return [];
    } on UnsupportedError {
      return [];
    }
  }

  PrayerEntry? next(DateTime now) {
    final entries = [
      ...times(now),
      ...times(DateTime(now.year, now.month, now.day + 1)),
    ];
    return entries.where((entry) => entry.time.isAfter(now)).firstOrNull;
  }

  Future<void> save(VoidCallback change) async {
    final previous = (latitude, longitude, hanafi, method);
    change();
    notifyListeners();
    try {
      await NativePlatform.channel.invokeMethod<void>('savePrayerSettings', {
        'settings': jsonEncode({
          'latitude': latitude,
          'longitude': longitude,
          'hanafi': hanafi,
          'method': method,
        }),
      });
    } catch (_) {
      final (oldLatitude, oldLongitude, oldHanafi, oldMethod) = previous;
      latitude = oldLatitude;
      longitude = oldLongitude;
      hanafi = oldHanafi;
      method = oldMethod;
      if (!_disposed) notifyListeners();
      rethrow;
    }
  }

  void updateClock() => notifyListeners();

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
