import 'package:flutter/services.dart';

abstract final class NativePlatform {
  static const channel = MethodChannel('kanzul_iman/platform');
  static const compass = EventChannel('kanzul_iman/compass');
}
