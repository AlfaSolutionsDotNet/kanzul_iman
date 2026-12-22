import 'dart:math' as math;

double normalizeBearing(double degrees) => degrees % 360;
double bearingOffset(double target, double heading) =>
    (target - heading + 180) % 360 - 180;

const kaabaLatitude = 21.422487;
const kaabaLongitude = 39.826206;

const _radians = math.pi / 180;

/// WGS84 inverse initial azimuth using Vincenty's iteration. Returns null
/// where the direction is undefined or the inverse fails to converge.
double? qiblaBearing(
  double latitude,
  double longitude, {
  double targetLatitude = kaabaLatitude,
  double targetLongitude = kaabaLongitude,
}) {
  if (!latitude.isFinite ||
      !longitude.isFinite ||
      !targetLatitude.isFinite ||
      !targetLongitude.isFinite ||
      latitude.abs() >= 90 ||
      targetLatitude.abs() >= 90) {
    return null;
  }

  const f = 1 / 298.257223563;
  final u1 = math.atan((1 - f) * math.tan(latitude * _radians));
  final u2 = math.atan((1 - f) * math.tan(targetLatitude * _radians));
  final sinU1 = math.sin(u1), cosU1 = math.cos(u1);
  final sinU2 = math.sin(u2), cosU2 = math.cos(u2);
  final l = bearingOffset(targetLongitude % 360, longitude % 360) * _radians;
  var lambda = l;

  for (var iteration = 0; iteration < 200; iteration++) {
    final sinLambda = math.sin(lambda), cosLambda = math.cos(lambda);
    final east = cosU2 * sinLambda;
    final north = cosU1 * sinU2 - sinU1 * cosU2 * cosLambda;
    final sinSigma = math.sqrt(east * east + north * north);
    if (sinSigma < 1e-12) return null;
    final cosSigma = sinU1 * sinU2 + cosU1 * cosU2 * cosLambda;
    final sigma = math.atan2(sinSigma, cosSigma);
    final sinAlpha = cosU1 * east / sinSigma;
    final cosSquaredAlpha = 1 - sinAlpha * sinAlpha;
    final cosTwoSigmaM = cosSquaredAlpha < 1e-15
        ? 0.0
        : cosSigma - 2 * sinU1 * sinU2 / cosSquaredAlpha;
    final c = f / 16 * cosSquaredAlpha * (4 + f * (4 - 3 * cosSquaredAlpha));
    final next =
        l +
        (1 - c) *
            f *
            sinAlpha *
            (sigma +
                c *
                    sinSigma *
                    (cosTwoSigmaM +
                        c * cosSigma * (-1 + 2 * cosTwoSigmaM * cosTwoSigmaM)));
    if ((next - lambda).abs() < 1e-12) {
      return normalizeBearing(math.atan2(east, north) / _radians);
    }
    lambda = next;
  }
  return null;
}

enum QiblaSignal { good, fair, poor }

bool isFreshQiblaReading(DateTime now, double? epochMillis, Duration limit) {
  if (epochMillis == null || !epochMillis.isFinite) return false;
  final age = now.millisecondsSinceEpoch - epochMillis;
  return age >= -1000 && age <= limit.inMilliseconds;
}

QiblaSignal qiblaSignal({
  required double? headingAccuracy,
  required double? locationAccuracy,
  required bool headingFresh,
  required bool locationFresh,
}) {
  if (!headingFresh ||
      !locationFresh ||
      headingAccuracy == null ||
      !headingAccuracy.isFinite ||
      headingAccuracy < 0 ||
      headingAccuracy > 15 ||
      locationAccuracy == null ||
      !locationAccuracy.isFinite ||
      locationAccuracy < 0 ||
      locationAccuracy > 1000) {
    return QiblaSignal.poor;
  }
  return headingAccuracy <= 5 && locationAccuracy <= 100
      ? QiblaSignal.good
      : QiblaSignal.fair;
}
