import 'package:gap/gap.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:verso/core/design/extensions.dart';
import 'package:verso/core/design/tokens/radii.dart';
import 'package:verso/data/local/entities/user_settings.dart';
import 'package:verso/features/auth/widgets/google_web_button_stub.dart'
    if (dart.library.js_interop) 'package:verso/features/auth/widgets/google_web_button_web.dart';

/// Polished Google Sign-In button matching Verso's auth form geometry.
///
/// On Web when GIS is configured, renders the official GIS button (required by
/// `google_sign_in_web`). On Android, iOS, and unconfigured Web builds, renders
/// a Verso-styled "Continue with Google" button.
class GoogleSignInButton extends StatelessWidget {
  const GoogleSignInButton({
    required this.onPressed,
    super.key,
    this.isLoading = false,
    this.enabled = true,
    this.useWebButton = false,
  });

  final VoidCallback onPressed;
  final bool isLoading;
  final bool enabled;
  final bool useWebButton;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isAmoled = context.palette.style == AppearanceStyle.amoled;

    if (useWebButton && !isLoading) {
      return SizedBox(
        height: 54,
        child: Center(
          child: LayoutBuilder(
            builder: (context, constraints) => AbsorbPointer(
              absorbing: !enabled,
              child: Opacity(
                opacity: enabled ? 1 : 0.6,
                child: buildWebGoogleSignInButton(
                  isDark: isDark,
                  width: constraints.maxWidth,
                ),
              ),
            ),
          ),
        ),
      );
    }

    final isInteractive = enabled && !isLoading;
    final backgroundColor = isAmoled
        ? const Color(0xFF0B0F17)
        : isDark
            ? scheme.surfaceContainerHighest.withValues(alpha: 0.45)
            : scheme.surface;
    final borderColor = isAmoled
        ? scheme.outline.withValues(alpha: 0.8)
        : scheme.outline.withValues(alpha: isDark ? 0.35 : 0.7);

    return Material(
      color: backgroundColor,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadii.borderRadiusMD,
        side: BorderSide(color: borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: isInteractive ? onPressed : null,
        borderRadius: AppRadii.borderRadiusMD,
        splashColor: scheme.primary.withValues(alpha: 0.08),
        highlightColor: scheme.primary.withValues(alpha: 0.04),
        child: SizedBox(
          height: 54,
          child: Center(
            child: isLoading
                ? SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      valueColor: AlwaysStoppedAnimation<Color>(scheme.primary),
                    ),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const CustomPaint(
                        size: Size.square(20),
                        painter: _GoogleLogoPainter(),
                      ),
                      const Gap(12),
                      Text(
                        'Continue with Google',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: isInteractive
                              ? scheme.onSurface
                              : scheme.onSurface.withValues(alpha: 0.5),
                          letterSpacing: 0.1,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _GoogleLogoPainter extends CustomPainter {
  const _GoogleLogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24;
    final center = Offset(size.width / 2, size.height / 2);
    final stroke = 4.2 * s;
    final radius = (size.width - stroke) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt;

    // Blue top-right arc + horizontal bar
    paint.color = const Color(0xFF4285F4);
    canvas.drawArc(rect, -0.15, 1.02, false, paint);

    // Green bottom-right to bottom arc
    paint.color = const Color(0xFF34A853);
    canvas.drawArc(rect, 0.85, 1.72, false, paint);

    // Yellow left arc
    paint.color = const Color(0xFFFBBC05);
    canvas.drawArc(rect, 2.55, 1.12, false, paint);

    // Red top arc
    paint.color = const Color(0xFFEA4335);
    canvas.drawArc(rect, 3.65, 1.82, false, paint);

    // Horizontal Blue bar of the 'G'
    final barPaint = Paint()
      ..color = const Color(0xFF4285F4)
      ..style = PaintingStyle.fill;
    canvas.drawRect(
      Rect.fromLTWH(
        center.dx - 0.3 * s,
        center.dy - stroke / 2,
        radius + stroke / 2,
        stroke,
      ),
      barPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
