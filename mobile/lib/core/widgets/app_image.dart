import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../config/app_config.dart';
import '../theme/tokens.dart';

/// Food photography with caching, a fixed-size placeholder (no layout shift) and a branded
/// fallback when an image cannot load.
class AppNetworkImage extends StatelessWidget {
  const AppNetworkImage({
    super.key,
    required this.url,
    this.fit = BoxFit.cover,
    this.borderRadius = BorderRadius.zero,
    this.semanticLabel,
    this.memCacheWidth,
  });

  final String url;
  final BoxFit fit;
  final BorderRadius borderRadius;

  /// Describe the image only when it adds information beyond the visible text.
  final String? semanticLabel;

  /// Decode at roughly the displayed size to keep memory low in long lists.
  final int? memCacheWidth;

  /// Widget tests set this so no image is fetched (there is no network or cache plugin there).
  @visibleForTesting
  static bool debugUseFallback = false;

  @override
  Widget build(BuildContext context) {
    final image = debugUseFallback
        ? const _ImageFallback()
        : CachedNetworkImage(
            imageUrl: AppConfig.resolveUrl(url),
            fit: fit,
            memCacheWidth: memCacheWidth,
            fadeInDuration: const Duration(milliseconds: 180),
            placeholder: (_, _) => const ColoredBox(color: QbColors.skeleton),
            errorWidget: (_, _, _) => const _ImageFallback(),
          );
    final clipped = ClipRRect(borderRadius: borderRadius, child: image);
    return semanticLabel == null
        ? ExcludeSemantics(child: clipped)
        : Semantics(label: semanticLabel, image: true, child: clipped);
  }
}

class _ImageFallback extends StatelessWidget {
  const _ImageFallback();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [QbColors.tangerineSoft, Color(0xFFFFD3BF)],
        ),
      ),
      child: Center(
        child: Icon(
          Icons.restaurant_rounded,
          color: QbColors.tangerineDeep,
          size: 32,
        ),
      ),
    );
  }
}
