import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:verso/data/local/entities/user_settings.dart';
import 'package:verso/features/settings/providers/theme_resolver.dart';

void main() {
  group('isNightScheduleWindow', () {
    test('handles overnight wrap-around window boundaries (22:00 to 06:30)',
        () {
      bool check(int hour, int minute) => isNightScheduleWindow(
            DateTime(2027, 1, 1, hour, minute),
            dayStartHour: 6,
            dayStartMinute: 30,
            nightStartHour: 22,
            nightStartMinute: 0,
          );

      expect(check(21, 59), isFalse);
      expect(check(22, 0), isTrue);
      expect(check(23, 30), isTrue);
      expect(check(0, 0), isTrue);
      expect(check(6, 29), isTrue);
      expect(check(6, 30), isFalse);
      expect(check(12, 0), isFalse);
    });

    test('handles same-day window boundaries (01:00 to 05:00)', () {
      bool check(int hour, int minute) => isNightScheduleWindow(
            DateTime(2027, 1, 1, hour, minute),
            dayStartHour: 5,
            dayStartMinute: 0,
            nightStartHour: 1,
            nightStartMinute: 0,
          );

      expect(check(0, 59), isFalse);
      expect(check(1, 0), isTrue);
      expect(check(4, 59), isTrue);
      expect(check(5, 0), isFalse);
      expect(check(23, 0), isFalse);
    });

    test('treats equal start and end times as daytime', () {
      for (final hour in [0, 6, 12, 18, 23]) {
        expect(
          isNightScheduleWindow(
            DateTime(2027, 1, 1, hour),
            dayStartHour: 6,
            dayStartMinute: 0,
            nightStartHour: 6,
            nightStartMinute: 0,
          ),
          isFalse,
        );
      }
    });
  });

  group('resolveAppearanceStyle', () {
    test('resolves manual light, dark, and AMOLED modes', () {
      final light = UserSettings(themeMode: AppThemeMode.light);
      final dark = UserSettings(themeMode: AppThemeMode.dark);
      final amoled = UserSettings(
        themeMode: AppThemeMode.dark,
        useAmoledForDark: true,
      );

      expect(
        resolveAppearanceStyle(light, Brightness.dark),
        AppearanceStyle.light,
      );
      expect(
        resolveAppearanceStyle(dark, Brightness.light),
        AppearanceStyle.dark,
      );
      expect(
        resolveAppearanceStyle(amoled, Brightness.light),
        AppearanceStyle.amoled,
      );
    });

    test('resolves system mode based on platform brightness and AMOLED', () {
      final system = UserSettings();
      final systemAmoled = UserSettings(useAmoledForDark: true);

      expect(
        resolveAppearanceStyle(system, Brightness.light),
        AppearanceStyle.light,
      );
      expect(
        resolveAppearanceStyle(system, Brightness.dark),
        AppearanceStyle.dark,
      );
      expect(
        resolveAppearanceStyle(systemAmoled, Brightness.light),
        AppearanceStyle.light,
      );
      expect(
        resolveAppearanceStyle(systemAmoled, Brightness.dark),
        AppearanceStyle.amoled,
      );
    });

    test('prefers schedule over manual themeMode and system brightness', () {
      final scheduled = UserSettings(
        themeMode: AppThemeMode.light,
        scheduleEnabled: true,
        nightStyle: AppearanceStyle.amoled,
      );

      expect(
        resolveAppearanceStyle(
          scheduled,
          Brightness.light,
          now: DateTime(2027, 1, 1, 22),
        ),
        AppearanceStyle.amoled,
      );
      expect(
        resolveAppearanceStyle(
          scheduled,
          Brightness.dark,
          now: DateTime(2027, 1, 1, 6, 30),
        ),
        AppearanceStyle.light,
      );
    });
  });
}
