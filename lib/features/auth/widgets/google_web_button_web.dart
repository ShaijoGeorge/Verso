import 'package:flutter/widgets.dart';
import 'package:google_sign_in_web/web_only.dart' as web_only;

Widget buildWebGoogleSignInButton({
  required bool isDark,
  double? width,
}) {
  return web_only.renderButton(
    configuration: web_only.GSIButtonConfiguration(
      theme: isDark
          ? web_only.GSIButtonTheme.filledBlack
          : web_only.GSIButtonTheme.outline,
      size: web_only.GSIButtonSize.large,
      text: web_only.GSIButtonText.continueWith,
      shape: web_only.GSIButtonShape.rectangular,
      logoAlignment: web_only.GSIButtonLogoAlignment.center,
      minimumWidth: width?.clamp(200, 400).toDouble(),
    ),
  );
}
