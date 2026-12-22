import 'package:material_ui/material_ui.dart';

import '../app/app_language.dart';

import '../services/native_platform.dart';

void message(BuildContext context, String text) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
}

Future<void> runAction(
  BuildContext context,
  Future<void> Function() action,
) async {
  try {
    await action();
  } catch (error, stack) {
    debugPrint('$error\n$stack');
    if (context.mounted) {
      message(
        context,
        context.ui('Could not complete that action. Try again.'),
      );
    }
  }
}

Future<void> openLink(BuildContext context, String url) => runAction(
  context,
  () => NativePlatform.channel.invokeMethod<void>('openLink', {'url': url}),
);

Future<void> shareText(BuildContext context, String text) => runAction(
  context,
  () => NativePlatform.channel.invokeMethod<void>('share', {'text': text}),
);
