import { type PaletteId, type ThemeMode } from '@/data/palettes';

export function getThemeScreenshotSrc(
  paletteId: PaletteId,
  mode: ThemeMode,
): string {
  return `/images/themes/${mode}-${paletteId}.webp`;
}
