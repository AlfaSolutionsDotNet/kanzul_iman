import 'package:flutter_test/flutter_test.dart';
import 'package:kanzul_iman_flutter/services/qibla_direction.dart';

void main() {
  test('matches GeographicLib WGS84 initial azimuth fixtures', () {
    // GeographicLib 2.1 Geodesic.WGS84.Inverse(...)[ 'azi1' ].
    const fixtures = [
      (40.7128, -74.006, 58.39603554), // New York
      (51.5074, -.1278, 118.86840781), // London
      (-33.8688, 151.2093, 277.31881886), // Sydney
      (-33.9249, 18.4241, 23.46726697), // Cape Town
      (24.8607, 67.0011, 267.78517405), // Karachi
      (-17.7, 178.1, 282.38380405), // Fiji, near the date line
      (89.9, 30.0, 170.16701016), // Near the North Pole
      (21.42, 39.83, 304.99511207), // Near the target
    ];
    for (final (lat, lon, expected) in fixtures) {
      expect(qiblaBearing(lat, lon), closeTo(expected, .000001));
      expect(qiblaBearing(lat, lon - 360), closeTo(expected, .000001));
    }
  });

  test('handles boundary bearings and declines undefined directions', () {
    expect(normalizeBearing(-1), 359);
    expect(normalizeBearing(720), 0);
    expect(bearingOffset(1, 359), 2);
    expect(bearingOffset(359, 1), -2);
    expect(bearingOffset(180, 0), -180);
    expect(qiblaBearing(0, 179, targetLatitude: 0, targetLongitude: -179), 90);
    expect(qiblaBearing(90, 0), isNull);
    expect(qiblaBearing(21.422487, 39.826206), isNull);
    expect(qiblaBearing(-21.422487, -140.173794), isNull);
    expect(qiblaBearing(double.nan, 0), isNull);
  });

  test('fails closed when heading or location confidence is inadequate', () {
    QiblaSignal signal(
      double? heading,
      double? location, {
      bool fresh = true,
    }) => qiblaSignal(
      headingAccuracy: heading,
      locationAccuracy: location,
      headingFresh: fresh,
      locationFresh: true,
    );
    expect(signal(5, 100), QiblaSignal.good);
    expect(signal(5, 101), QiblaSignal.fair);
    expect(signal(15, 100), QiblaSignal.fair);
    expect(signal(15.1, 100), QiblaSignal.poor);
    expect(signal(null, 100), QiblaSignal.poor);
    expect(signal(-1, 100), QiblaSignal.poor);
    expect(signal(3, 1001), QiblaSignal.poor);
    expect(signal(3, 100, fresh: false), QiblaSignal.poor);
    final now = DateTime.utc(2026, 1, 1);
    final ms = now.millisecondsSinceEpoch.toDouble();
    const limit = Duration(seconds: 2);
    expect(isFreshQiblaReading(now, ms - 2000, limit), isTrue);
    expect(isFreshQiblaReading(now, ms - 2001, limit), isFalse);
    expect(isFreshQiblaReading(now, ms + 2000, limit), isFalse);
  });
}
