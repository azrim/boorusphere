import 'dart:math' as math;

import 'package:boorusphere/presentation/provider/app_theme.dart';
import 'package:boorusphere/presentation/provider/settings/entity/ui_setting.dart';
import 'package:boorusphere/presentation/theme/color_palettes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The palettes that carry their own colours instead of a seed.
const _curated = [
  ColorPalette.dracula,
  ColorPalette.catppuccin,
  ColorPalette.nord,
  ColorPalette.solarized,
  ColorPalette.gruvbox,
  ColorPalette.oneDark,
  ColorPalette.monokai,
  ColorPalette.github,
  ColorPalette.tokyoNight,
  ColorPalette.ayu,
];

/// Themes that ship one polarity only. Their day scheme is generated from the
/// accent instead of pretending to be a light variant.
const _darkOnly = [
  ColorPalette.nord,
  ColorPalette.monokai,
  ColorPalette.solarized,
  ColorPalette.gruvbox,
];

/// Every (palette, brightness) pair that has curated colours.
Iterable<(ColorPalette, Brightness)> get _variants sync* {
  for (final palette in _curated) {
    for (final brightness in Brightness.values) {
      if (brightness == Brightness.light && _darkOnly.contains(palette)) {
        continue;
      }
      yield (palette, brightness);
    }
  }
}

double _luminance(Color color) {
  double channel(double value) {
    return value <= 0.03928
        ? value / 12.92
        : math.pow((value + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * channel(color.r) +
      0.7152 * channel(color.g) +
      0.0722 * channel(color.b);
}

double _contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  final lighter = math.max(la, lb);
  final darker = math.min(la, lb);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  group('Color palettes', () {
    test('only the generated palettes have no curated colours', () {
      expect(paletteColorsFor(ColorPalette.system, Brightness.dark), isNull);
      expect(
        paletteColorsFor(ColorPalette.materialYou, Brightness.dark),
        isNull,
      );

      for (final (palette, brightness) in _variants) {
        expect(
          paletteColorsFor(palette, brightness),
          isNotNull,
          reason: '${palette.name} has no ${brightness.name} palette',
        );
      }

      for (final palette in _darkOnly) {
        expect(
          paletteColorsFor(palette, Brightness.light),
          isNull,
          reason: '${palette.name} only ships a dark variant',
        );
      }
    });

    test('each palette paints its own page instead of a shared ramp', () {
      for (final brightness in Brightness.values) {
        final palettes = _variants
            .where((it) => it.$2 == brightness)
            .map((it) => it.$1)
            .toList();
        // Two themes may both sit on a near-white page; what has to be their
        // own is the ramp, so the pair is what gets compared.
        final ramps = palettes.map((it) {
          final colors = paletteColorsFor(it, brightness)!;
          return '${colors.background.toARGB32()}-${colors.container.toARGB32()}';
        }).toSet();

        expect(
          ramps.length,
          palettes.length,
          reason: 'two ${brightness.name} palettes share a ramp',
        );
      }
    });

    test('the elevated steps move away from the page in order', () {
      for (final (palette, brightness) in _variants) {
        final colors = paletteColorsFor(palette, brightness)!;
        final where = '${palette.name}/${brightness.name}';
        final ramp = [
          colors.container,
          colors.containerHigh,
          colors.containerHighest,
        ];

        for (var i = 1; i < ramp.length; i++) {
          expect(
            _contrast(ramp[i], colors.background),
            greaterThan(_contrast(ramp[i - 1], colors.background)),
            reason: 'step $i does not lift off the page, $where',
          );
        }
        expect(
          colors.containerLow,
          isNot(colors.containerHighest),
          reason: 'the low and highest steps collapse, $where',
        );
      }
    });

    test('body and secondary text stay readable on every surface tone', () {
      for (final (palette, brightness) in _variants) {
        final colors = paletteColorsFor(palette, brightness)!;
        final where = '${palette.name}/${brightness.name}';
        final scheme = colors.toScheme(brightness);
        final tones = {
          'page': scheme.surface,
          'low step': scheme.surfaceContainerLow,
          'panel': scheme.surfaceContainer,
          'block': scheme.surfaceContainerHigh,
          'selection': scheme.surfaceContainerHighest,
        };

        for (final MapEntry(key: name, value: tone) in tones.entries) {
          expect(
            _contrast(scheme.onSurface, tone),
            greaterThanOrEqualTo(4.5),
            reason: 'shipped text on the $name, $where',
          );
          expect(
            _contrast(scheme.onSurfaceVariant, tone),
            greaterThanOrEqualTo(4.5),
            reason: 'shipped muted on the $name, $where',
          );
        }
      }
    });

    test('every label reads on its accent and its container', () {
      for (final (palette, brightness) in _variants) {
        final scheme = paletteColorsFor(
          palette,
          brightness,
        )!.toScheme(brightness);
        final where = '${palette.name}/${brightness.name}';
        final pairs = [
          ('onPrimary', scheme.onPrimary, scheme.primary),
          ('onSecondary', scheme.onSecondary, scheme.secondary),
          ('onTertiary', scheme.onTertiary, scheme.tertiary),
          ('onError', scheme.onError, scheme.error),
          (
            'onPrimaryContainer',
            scheme.onPrimaryContainer,
            scheme.primaryContainer,
          ),
          (
            'onSecondaryContainer',
            scheme.onSecondaryContainer,
            scheme.secondaryContainer,
          ),
          (
            'onTertiaryContainer',
            scheme.onTertiaryContainer,
            scheme.tertiaryContainer,
          ),
          ('onErrorContainer', scheme.onErrorContainer, scheme.errorContainer),
        ];

        for (final (role, ink, fill) in pairs) {
          expect(
            _contrast(ink, fill),
            greaterThanOrEqualTo(4.5),
            reason: '$role on its fill, $where',
          );
        }
      }
    });

    test('the hairline reads as a line on every tone it outlines', () {
      for (final (palette, brightness) in _variants) {
        final colors = paletteColorsFor(palette, brightness)!;
        final scheme = colors.toScheme(brightness);
        final where = '${palette.name}/${brightness.name}';
        final tones = [
          scheme.surface,
          scheme.surfaceContainer,
          scheme.surfaceContainerHigh,
          scheme.surfaceContainerHighest,
        ];

        for (final tone in tones) {
          expect(
            _contrast(scheme.outlineVariant, tone),
            greaterThanOrEqualTo(1.5),
            reason: 'hairline over $tone, $where',
          );
        }
        expect(
          scheme.outline,
          isNot(scheme.outlineVariant),
          reason: 'one line tone for both roles, $where',
        );
      }
    });

    test('every shipped accent reads against the page', () {
      for (final (palette, brightness) in _variants) {
        final colors = paletteColorsFor(palette, brightness)!;
        final scheme = colors.toScheme(brightness);
        final where = '${palette.name}/${brightness.name}';

        for (final accent in [
          scheme.primary,
          scheme.secondary,
          scheme.tertiary,
          scheme.error,
        ]) {
          expect(
            _contrast(accent, scheme.surface),
            greaterThanOrEqualTo(4.5),
            reason: 'accent $accent on the page, $where',
          );
        }
      }
    });

    test('the scheme carries the palette through every surface role', () {
      for (final (palette, brightness) in _variants) {
        final colors = paletteColorsFor(palette, brightness)!;
        final scheme = colors.toScheme(brightness);
        final where = '${palette.name}/${brightness.name}';

        expect(scheme.brightness, brightness);
        expect(scheme.surface, colors.background);
        expect(scheme.surfaceContainerLow, colors.containerLow);
        expect(scheme.surfaceContainer, colors.container);
        expect(scheme.surfaceContainerHigh, colors.containerHigh);
        expect(scheme.surfaceContainerHighest, colors.containerHighest);
        expect(scheme.outline, colors.line, reason: 'strong line, $where');
        // Bright is the page's own end of the ramp, not the block tone: in a
        // light theme it must not darken below the page it belongs to.
        expect(
          _luminance(scheme.surfaceBright),
          greaterThanOrEqualTo(_luminance(scheme.surface)),
          reason: 'bright sits below the page it brightens, $where',
        );
      }
    });

    test('a picked palette reaches the built theme unchanged', () {
      final dracula = paletteColorsFor(ColorPalette.dracula, Brightness.dark)!;
      final theme = AppThemeData.from(colorPalette: ColorPalette.dracula).night;

      expect(theme.colorScheme.surface, dracula.background);
      expect(theme.scaffoldBackgroundColor, dracula.background);
      expect(theme.colorScheme.primary, dracula.primary);

      final alucard = paletteColorsFor(ColorPalette.dracula, Brightness.light)!;
      expect(
        AppThemeData.from(
          colorPalette: ColorPalette.dracula,
        ).day.colorScheme.surface,
        alucard.background,
      );
    });

    test('a dark-only theme seeds its day scheme from its accent', () {
      final nord = paletteColorsFor(ColorPalette.nord, Brightness.dark)!;
      final theme = AppThemeData.from(colorPalette: ColorPalette.nord);

      expect(theme.night.colorScheme.surface, nord.background);
      expect(theme.day.colorScheme.surface, isNot(nord.background));
      expect(theme.day.colorScheme.brightness, Brightness.light);
    });

    test('midnight keeps the palette accents on black', () {
      final theme = AppThemeData.from(colorPalette: ColorPalette.nord).midnight;
      final nord = paletteColorsFor(ColorPalette.nord, Brightness.dark)!;

      expect(theme.colorScheme.surface, Colors.black);
      expect(theme.colorScheme.primary, nord.primary);
    });

    test('catppuccin displayName is spelled right and migrates legacy key', () {
      expect(ColorPalette.catppuccin.displayName, 'Catppuccin');
      expect(ColorPalette.fromName('catpuccin'), ColorPalette.catppuccin);
    });
  });
}
