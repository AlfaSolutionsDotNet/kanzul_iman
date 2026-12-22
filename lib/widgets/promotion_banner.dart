import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_language.dart';

import '../models/record.dart';
import '../services/native_platform.dart';
import 'screen_actions.dart';

class PromotionBanner extends StatefulWidget {
  const PromotionBanner({super.key});

  @override
  State<PromotionBanner> createState() => _PromotionBannerState();
}

class _PromotionBannerState extends State<PromotionBanner> {
  Record? promotion;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final cached = await NativePlatform.channel.invokeMethod<Record>(
        'promotion',
      );
      if (!mounted) return;
      setState(() => promotion = cached);
      final refreshed = await NativePlatform.channel.invokeMethod<Record>(
        'refreshPromotion',
      );
      if (mounted) setState(() => promotion = refreshed);
    } on PlatformException catch (error) {
      debugPrint('Promotion unavailable: ${error.message}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = promotion;
    if (data == null || field(data, 'enabled') != '1') {
      return const SizedBox.shrink();
    }
    final image = Uri.tryParse(field(data, 'image'));
    final link = Uri.tryParse(field(data, 'link'));
    if (image?.scheme != 'https' || link?.scheme != 'https') {
      return const SizedBox.shrink();
    }
    return InkWell(
      onTap: () => openLink(context, link.toString()),
      child: Image.network(
        image.toString(),
        fit: BoxFit.fitWidth,
        semanticLabel: context.ui('Open app promotion'),
        errorBuilder: (_, _, _) => const SizedBox.shrink(),
      ),
    );
  }
}
