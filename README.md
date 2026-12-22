# Quran · Kanzul Iman

Flutter app for Android and iOS. The Android target updates the existing
`com.urdu.quran.kanzul.iman` app in place.

## Code layout

- `lib/app/` contains the app shell and shared theme.
- `lib/screens/` contains navigation destinations.
- `lib/widgets/` contains reusable reader, settings, and navigation UI.
- `lib/models/` and `lib/services/` contain data models, reader state, and platform access.
- `assets/native/` contains the Quran database seed and Tasbih sound used by both targets.

## Arabic reading

Choose العربية at first launch or in Settings → App language. Entering Arabic
turns off Quran translations. Select one in Settings → الترجمة to display it
alongside the Arabic text. Reopening the app keeps that choice.

Arabic uses Tafsir Ibn Kathir (resource 14) for both verse lookup and offline
chapter downloads, independently of the translation choice. The other app
languages keep their translation-based tafsir selection. See the
[resource catalog](https://api.qurancdn.com/api/v4/resources/tafsirs) and
[verse endpoint](https://api-docs.quran.foundation/docs/content_apis_versioned/4.0.0/list-ayah-tafsirs/).

## Android

Before building a fresh checkout, place the Firebase configuration for
`com.urdu.quran.kanzul.iman` in `android/app/google-services.json`. This file
is excluded from version control.

Run `flutter pub get`, then `flutter run -d <android-device>`. The Android
bridge uses the existing package's `quran.db` and named preference files. It
copies the bundled database only for a fresh install.

The production candidate starts at `2.0.2+22`. Use the existing Play listing
and its registered upload key. An ignored `android/key.properties` can supply
`storeFile` (absolute or relative to `android/`), `storePassword`, `keyAlias`,
and `keyPassword` for `flutter build appbundle`.

Before rollout, test a Play-signed update from 2.0.1 with bookmarks, both
Surah and Para positions, non-default settings, and a Tasbih count. Flutter
3.50 targets Android API 24 and newer. The native release also supports API 23.


## iOS

The Runner target uses bundle ID `com.urdu.quran.kanzul.iman` and iOS 15 or later.
It creates its own local Quran database on first launch and stores bookmarks,
last read, reading preferences, and Tasbih counts on the device.

With full Xcode and an iOS simulator runtime installed, open
`ios/Runner.xcworkspace` or run `flutter run -d <ios-simulator>`.
For a physical device or App Store build, select your Apple development team
under Runner → Signing & Capabilities. Confirm the bundle ID against your
Apple Developer account before distributing. To enable Firebase push or
promotions on iOS, register this bundle ID with Firebase and configure APNs
for push.

## Qibla Vision

Open **Qibla** from Home. Choose **Use location**, hold the phone flat, and
follow the turn indicator when the signal permits it. **Accuracy details**
shows the location and heading estimates separately, with calibration help
and optional alignment vibration. **Verify on a map** uses the geographic
bearing without the phone heading. **Enter coordinates** provides the same
offline bearing when location permission, location services, or sensors are
unavailable. Qibla labels are available in English, Arabic, and Urdu based on
the device language.

**Live AR** appears when supported. It opens after a current location fix and asks for camera permission only
after selection. The Kaaba model requires a good signal. On iOS a fair
signal can show an explicitly approximate turn prompt. Raise the rear camera
towards the horizon. The camera scene hides the simplified Kaaba model when
tracking or sensor confidence drops. **Compass** returns to the existing
Flutter route. The model is an in-app rendering on a virtual directional ray.
Maqam Ibrahim 360° is deferred until a panorama with verified capture
position, orientation, and distribution rights, or an identified reconstruction,
is available.

### Bearing and confidence

- The shared Dart service uses the Vincenty WGS84 inverse initial azimuth in
  degrees clockwise from true north. The configurable default, 21.422487° N
  39.826206° E, comes from the supplied feature brief and is within a few
  metres of public mapped positions. It is an approximate reference for the
  Kaaba structure. [GeoNames](https://www.geonames.org/448646)
  [German Archaeological Institute gazetteer](https://gazetteer.dainst.org/doc/1008211.html)
- Bearing fixtures were calculated independently with GeographicLib 2.1.
  Exact poles lack a usable local north reference for the finder. Coincident
  positions and inverse iterations that fail to converge, typically near
  antipodal points, produce a no-bearing state. Close to the Kaaba, the
  interface suppresses live guidance and points users to local markers.
  [GeographicLib conventions](https://geographiclib.sourceforge.io/html/python/interface.html)
- Compass location fixes expire after two minutes. Compass headings expire
  after two seconds. Good signal requires reported heading uncertainty of
  at most 5° and location uncertainty of at most 100 m. Fair signal allows
  up to 15° and 1 km and suppresses alignment confirmation. Alignment requires
  fresh stable samples within a 3° display window for at least one second.
  These are interface thresholds. Reported estimates may miss magnetic
  interference, device bias, or visual tracking drift.
- iOS uses Core Location true heading and ARKit world tracking with gravity
  and heading alignment. The camera forward vector comes from the tracked
  camera transform. Android uses the rotation-vector sensor with
  GeomagneticField declination. Android ARCore compares its local camera
  pose to the independently projected rear optical axis, dropping the model
  if the heading estimate goes stale or the alignment diverges.
  [ARKit world alignment](https://developer.apple.com/documentation/arkit/arconfiguration/worldalignment-swift.enum/gravityandheading)
  [Android optional ARCore setup](https://developers.google.com/ar/develop/java/enable-arcore)

### Permissions and privacy

Location and heading data are processed in memory while the finder is open.
The app does not store or send coordinates, camera frames, or compass readings.
Location access is foreground-only; camera access is optional. The offline
compass works independently of ARCore. Android Live AR uses Google Play
Services for AR and may need a supported device, install, or update. The app
uses local AR tracking without Cloud Anchors or the Geospatial API.
[Google Play Services for AR privacy notice](https://developers.google.com/ar/develop/privacy-requirements)

### Validation

Run `flutter analyze --no-pub`, `flutter test --no-pub`, and
`flutter build apk --debug --no-pub`. Build the iOS Runner for a generic iOS
device with Xcode to verify native compilation. Dart tests cover independent
city bearings, wraparound, near-pole and date-line cases, invalid inputs,
and loss of widget alignment when readings expire.

Before release, use one ARKit iPhone and two ARCore Android models with
different sensor hardware. Record model, OS, date, environment, reference
method, observed angular differences, and tracking failures for each row.

| Check | Expected result |
| --- | --- |
| Outdoor reference | Establish true north independently using a surveyed line or georeferenced landmarks. Compare the compass and rear-camera marker against the resulting Qibla line. |
| Portrait, landscape, pitch and roll | Sweep through the reference in both directions. Left and right stay correct, the model enters from the correct side, and a near-vertical rear optical axis suppresses guidance. |
| Interference and low tracking | Add and remove a magnetic case, move near steel, cover the camera, or point it at a featureless wall. Uncertain or interrupted tracking removes the marker and clears alignment. Verify recovery in an open area. |
| Permissions and support | Deny location and enter coordinates. Deny camera and use the compass. Test an unsupported Android device with no ARCore install and a supported device that needs an ARCore update. |
| Lifecycle and airplane mode | Switch repeatedly between AR and compass, lock and resume, then try offline with a fresh fix. Verify that tracking reacquires before displaying guidance and that the rear camera is released on exit. |
| Accessibility and performance | Check VoiceOver/TalkBack, RTL, large text, reduced motion, and haptics off. Record frame pacing and thermal behavior over a representative session. |

Physical-device accuracy and frame pacing remain unmeasured.

## Reader font credit

Noore Huda uses the supplied `NooreHuda.ttf` by Abu Saad (Noor-e-Hidayat).
The original font file retains its embedded copyright and licence notices.
