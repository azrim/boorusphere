import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:flutter/material.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'ui_setting.freezed.dart';

/// Color palette presets for theme accent colors
enum ColorPalette {
  system(null, 'System'),
  dracula(Color.fromARGB(255, 189, 147, 249), 'Dracula'),
  catppuccin(Color.fromARGB(255, 198, 160, 246), 'Catppuccin'),
  nord(Color.fromARGB(255, 136, 192, 208), 'Nord'),
  solarized(Color.fromARGB(255, 211, 54, 130), 'Solarized'),
  gruvbox(Color.fromARGB(255, 204, 153, 117), 'Gruvbox'),
  oneDark(Color.fromARGB(255, 97, 175, 239), 'One Dark'),
  monokai(Color.fromARGB(255, 249, 38, 114), 'Monokai'),
  github(Color.fromARGB(255, 3, 131, 240), 'GitHub'),
  tokyoNight(Color.fromARGB(255, 122, 162, 247), 'Tokyo Night'),
  ayu(Color.fromARGB(255, 230, 180, 80), 'Ayu'),
  materialYou(Color.fromARGB(255, 149, 30, 229), 'Material You');

  const ColorPalette(this.accentColor, this.displayName);

  final Color? accentColor;
  final String displayName;

  static ColorPalette fromName(String name) {
    if (name == 'catpuccin') return ColorPalette.catppuccin;
    return ColorPalette.values.firstWhere(
      (it) => it.name == name,
      orElse: () => ColorPalette.system,
    );
  }
}

/// How the timeline walks through a result set.
enum FeedMode {
  /// Numbered pages swapped in place by the pagination control.
  paged,

  /// One growing list, extended by scrolling to the bottom.
  infinite,
}

@freezed
abstract class UiSetting with _$UiSetting {
  const factory UiSetting({
    @Default(true) bool blur,
    @Default(true) bool haptics,
    @Default(1) int grid,
    AppLocale? locale,
    @Default(ThemeMode.system) ThemeMode themeMode,
    @Default(false) bool midnightMode,
    @Default(false) bool imeIncognito,
    @Default(ColorPalette.system) ColorPalette colorPalette,
    // Paged keeps the reader oriented in a result set; infinite is for
    // browsing. Stored by name so a reordered enum keeps its meaning.
    @Default(FeedMode.paged) FeedMode feedMode,
    // Opt-in privacy lock: keeping screenshots enabled by default ensures
    // accessibility and sharing work out of the box.
    @Default(false) bool flagSecure,
  }) = _UiSetting;
}
