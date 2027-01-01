import 'package:flutter_test/flutter_test.dart';
import 'package:verso/core/design/seasonal_theme.dart';

void main() {
  group('SeasonalTheme', () {
    test('detects December activation and year-end cutoff boundaries', () {
      expect(
        SeasonalTheme.isDecember(DateTime(2026, 11, 30, 23, 59, 59)),
        isFalse,
      );
      expect(SeasonalTheme.isDecember(DateTime(2026, 12)), isTrue);
      expect(
        SeasonalTheme.isDecember(DateTime(2026, 12, 31, 23, 59, 59)),
        isTrue,
      );
      expect(SeasonalTheme.isDecember(DateTime(2027)), isFalse);
    });

    test('returns Christmas banner only in December', () {
      final banner = SeasonalTheme.activeHomeBanner(DateTime(2026, 12, 25));
      expect(banner, isNotNull);
      expect(banner!.assetPath, 'assets/christmas_banner.png');
      expect(banner.semanticLabel, 'Merry Christmas banner');

      for (var month = 1; month <= 11; month++) {
        expect(
          SeasonalTheme.activeHomeBanner(DateTime(2027, month, 15)),
          isNull,
        );
      }
    });
  });
}
