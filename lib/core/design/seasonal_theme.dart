/// Configuration for a seasonal banner image shown on the Home screen.
class SeasonalBannerConfig {
  const SeasonalBannerConfig({
    required this.assetPath,
    required this.semanticLabel,
  });

  final String assetPath;
  final String semanticLabel;
}

/// Seasonal helpers and banner mapping for Verso.
abstract final class SeasonalTheme {
  static bool isDecember([DateTime? now]) =>
      (now ?? DateTime.now()).month == DateTime.december;

  /// Returns the active seasonal home banner for [now], or `null` outside
  /// configured seasons.
  ///
  /// To add another seasonal banner, drop a 4:1 image (e.g. 1584x396) in
  /// `assets/` and return its [SeasonalBannerConfig] here.
  static SeasonalBannerConfig? activeHomeBanner([DateTime? now]) {
    if (isDecember(now)) {
      return const SeasonalBannerConfig(
        assetPath: 'assets/christmas_banner.png',
        semanticLabel: 'Merry Christmas banner',
      );
    }
    return null;
  }
}
