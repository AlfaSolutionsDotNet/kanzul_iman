import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app/kanzul_iman_app.dart';
import 'services/native_platform.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  if (defaultTargetPlatform == TargetPlatform.android && kReleaseMode) {
    FlutterError.onError = (details) {
      FlutterError.presentError(details);
      unawaited(_reportDartError(details.exception, details.stack));
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      unawaited(_reportDartError(error, stack));
      return false;
    };
  }
  runApp(const KanzulImanApp());
}

Future<void> _reportDartError(Object error, StackTrace? stack) async {
  try {
    await NativePlatform.channel.invokeMethod<void>('reportDartError', {
      'error': error.toString(),
      'stack': stack?.toString(),
    });
  } on PlatformException {
    // The original error is still reported by Flutter.
  } on MissingPluginException {
    // The Android activity may have already detached.
  }
}
