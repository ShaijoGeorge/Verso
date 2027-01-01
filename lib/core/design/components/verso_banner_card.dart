import 'package:material_ui/material_ui.dart';
import 'package:verso/core/design/extensions.dart';
import 'package:verso/core/design/tokens/radii.dart';
import 'package:verso/core/design/tokens/shadows.dart';
import 'package:verso/data/local/entities/user_settings.dart';

/// A reusable rounded image banner card for seasonal or promotional artwork.
///
/// Defaults to a 4:1 aspect ratio (matching 1584x396 banner assets) so future
/// same-sized images can be dropped in seamlessly.
class VersoBannerCard extends StatelessWidget {
  const VersoBannerCard({
    required this.assetPath,
    super.key,
    this.aspectRatio = defaultAspectRatio,
    this.borderRadius,
    this.semanticLabel,
    this.onTap,
  });

  /// Default width-to-height ratio (4:1, e.g. 1584x396).
  static const double defaultAspectRatio = 4;

  final String assetPath;
  final double aspectRatio;
  final BorderRadiusGeometry? borderRadius;
  final String? semanticLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isLight = Theme.of(context).brightness == Brightness.light;
    final isAmoled = context.palette.style == AppearanceStyle.amoled;
    final resolvedRadius = borderRadius ?? AppRadii.borderRadiusXL;

    final image = AspectRatio(
      aspectRatio: aspectRatio,
      child: Image.asset(
        assetPath,
        fit: BoxFit.cover,
        semanticLabel: semanticLabel,
        excludeFromSemantics: semanticLabel == null,
      ),
    );

    final content = onTap == null
        ? image
        : Stack(
            fit: StackFit.passthrough,
            children: [
              image,
              Positioned.fill(
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: onTap,
                    splashColor: scheme.primary.withValues(alpha: 0.08),
                    highlightColor: scheme.primary.withValues(alpha: 0.04),
                  ),
                ),
              ),
            ],
          );

    final borderColor = isAmoled
        ? scheme.outline.withValues(alpha: 0.85)
        : scheme.outline.withValues(alpha: isLight ? 0.65 : 0.25);

    final shadows = isAmoled
        ? [
            BoxShadow(
              color: scheme.secondary.withValues(alpha: 0.1),
              blurRadius: 18,
              offset: const Offset(0, 4),
            ),
          ]
        : isLight
            ? [
                ...AppShadows.lg,
                BoxShadow(
                  color: scheme.secondary.withValues(alpha: 0.1),
                  blurRadius: 22,
                  offset: const Offset(0, 6),
                ),
              ]
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.42),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.24),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ];

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: resolvedRadius,
        boxShadow: shadows,
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: resolvedRadius,
        border: Border.all(color: borderColor),
      ),
      child: ClipRRect(
        borderRadius: resolvedRadius,
        child: content,
      ),
    );
  }
}
