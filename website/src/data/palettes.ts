export type ThemeMode = 'night' | 'day' | 'midnight';

export type PaletteId =
  | 'default'
  | 'dracula'
  | 'catppuccin'
  | 'nord'
  | 'solarized'
  | 'gruvbox'
  | 'oneDark'
  | 'monokai'
  | 'github'
  | 'tokyoNight'
  | 'ayu';

export interface PaletteRamp {
  background: string;
  containerLow: string;
  container: string;
  containerHigh: string;
  containerHighest: string;
  border: string;
  line: string;
  text: string;
  muted: string;
  primary: string;
  secondary: string;
  tertiary: string;
  error: string;
}

export interface PaletteSpec {
  id: PaletteId;
  label: string;
  dark: PaletteRamp;
  light: PaletteRamp | null;
}

export const PALETTES: PaletteSpec[] = [
  {
    id: 'default',
    label: 'Boorusphere',
    dark: {
      background: '#121213',
      containerLow: '#18181A',
      container: '#1B1B1D',
      containerHigh: '#232326',
      containerHighest: '#2F2F33',
      border: '#2B2B2C',
      line: '#48484C',
      text: '#F1F1F4',
      muted: '#A8A8AD',
      primary: '#BF9FF1',
      secondary: '#7193ED',
      tertiary: '#F9C3D6',
      error: '#E15E42',
    },
    light: {
      background: '#F6F6F4',
      containerLow: '#EEEEEC',
      container: '#ECECE9',
      containerHigh: '#E4E4E0',
      containerHighest: '#D9D9D4',
      border: '#D4D4CE',
      line: '#8F8F8A',
      text: '#121213',
      muted: '#525256',
      primary: '#644AC9',
      secondary: '#3F65D4',
      tertiary: '#A3144D',
      error: '#C83D25',
    },
  },
  {
    id: 'dracula',
    label: 'Dracula',
    dark: {
      background: '#282A36',
      containerLow: '#21222C',
      container: '#343746',
      containerHigh: '#424450',
      containerHighest: '#44475A',
      border: '#44475A',
      line: '#6272A4',
      text: '#F8F8F2',
      muted: '#6272A4',
      primary: '#BD93F9',
      secondary: '#FF79C6',
      tertiary: '#8BE9FD',
      error: '#FF5555',
    },
    light: {
      background: '#FFFBEB',
      containerLow: '#EFEDDC',
      container: '#ECE9DF',
      containerHigh: '#DEDCCF',
      containerHighest: '#CFCFDE',
      border: '#CFCFDE',
      line: '#6C664B',
      text: '#1F1F1F',
      muted: '#5F5A45',
      primary: '#644AC9',
      secondary: '#A3144D',
      tertiary: '#036A96',
      error: '#CB3A2A',
    },
  },
  {
    id: 'catppuccin',
    label: 'Catppuccin',
    dark: {
      background: '#1E1E2E',
      containerLow: '#181825',
      container: '#313244',
      containerHigh: '#45475A',
      containerHighest: '#585B70',
      border: '#45475A',
      line: '#6C7086',
      text: '#CDD6F4',
      muted: '#A6ADC8',
      primary: '#CBA6F7',
      secondary: '#F5C2E7',
      tertiary: '#89B4FA',
      error: '#F38BA8',
    },
    light: {
      background: '#EFF1F5',
      containerLow: '#E6E9EF',
      container: '#DCE0E8',
      containerHigh: '#CCD0DA',
      containerHighest: '#BCC0CC',
      border: '#CCD0DA',
      line: '#9CA0B0',
      text: '#4C4F69',
      muted: '#5C5F77',
      primary: '#8839EF',
      secondary: '#EA76CB',
      tertiary: '#1E66F5',
      error: '#D20F39',
    },
  },
  {
    id: 'nord',
    label: 'Nord',
    dark: {
      background: '#2E3440',
      containerLow: '#3B4252',
      container: '#3B4252',
      containerHigh: '#434C5E',
      containerHighest: '#4C566A',
      border: '#434C5E',
      line: '#4C566A',
      text: '#ECEFF4',
      muted: '#A7B1C2',
      primary: '#88C0D0',
      secondary: '#B48EAD',
      tertiary: '#8FBCBB',
      error: '#BF616A',
    },
    light: null,
  },
  {
    id: 'solarized',
    label: 'Solarized',
    dark: {
      background: '#002B36',
      containerLow: '#073642',
      container: '#073642',
      containerHigh: '#17414C',
      containerHighest: '#21505A',
      border: '#17414C',
      line: '#586E75',
      text: '#EEE8D5',
      muted: '#93A1A1',
      primary: '#268BD2',
      secondary: '#2AA198',
      tertiary: '#B58900',
      error: '#DC322F',
    },
    light: null,
  },
  {
    id: 'gruvbox',
    label: 'Gruvbox',
    dark: {
      background: '#282828',
      containerLow: '#1D2021',
      container: '#3C3836',
      containerHigh: '#504945',
      containerHighest: '#665C54',
      border: '#504945',
      line: '#665C54',
      text: '#EBDBB2',
      muted: '#B5A78F',
      primary: '#FABD2F',
      secondary: '#83A598',
      tertiary: '#D3869B',
      error: '#FB4934',
    },
    light: null,
  },
  {
    id: 'oneDark',
    label: 'One Dark',
    dark: {
      background: '#282C34',
      containerLow: '#21252B',
      container: '#2C313A',
      containerHigh: '#333842',
      containerHighest: '#3E4451',
      border: '#3E4451',
      line: '#4B5263',
      text: '#ABB2BF',
      muted: '#9AA1AD',
      primary: '#61AFEF',
      secondary: '#C678DD',
      tertiary: '#56B6C2',
      error: '#E06C75',
    },
    light: {
      background: '#FAFAFA',
      containerLow: '#F0F0F1',
      container: '#EAEAEB',
      containerHigh: '#DBDBDC',
      containerHighest: '#D0D0D1',
      border: '#DBDBDC',
      line: '#A0A1A7',
      text: '#383A42',
      muted: '#696C77',
      primary: '#4078F2',
      secondary: '#A626A4',
      tertiary: '#0184BC',
      error: '#E45649',
    },
  },
  {
    id: 'monokai',
    label: 'Monokai',
    dark: {
      background: '#272822',
      containerLow: '#272822',
      container: '#3E3D32',
      containerHigh: '#49483E',
      containerHighest: '#545346',
      border: '#49483E',
      line: '#75715E',
      text: '#F8F8F2',
      muted: '#A9A99A',
      primary: '#A6E22E',
      secondary: '#FD971F',
      tertiary: '#66D9EF',
      error: '#F92672',
    },
    light: null,
  },
  {
    id: 'github',
    label: 'GitHub',
    dark: {
      background: '#0D1117',
      containerLow: '#010409',
      container: '#161B22',
      containerHigh: '#21262D',
      containerHighest: '#30363D',
      border: '#30363D',
      line: '#484F58',
      text: '#E6EDF3',
      muted: '#7D8590',
      primary: '#58A6FF',
      secondary: '#BC8CFF',
      tertiary: '#3FB950',
      error: '#F85149',
    },
    light: {
      background: '#FFFFFF',
      containerLow: '#F6F8FA',
      container: '#F6F8FA',
      containerHigh: '#EAEEF2',
      containerHighest: '#D8DEE4',
      border: '#D0D7DE',
      line: '#AFB8C1',
      text: '#1F2328',
      muted: '#656D76',
      primary: '#0969DA',
      secondary: '#8250DF',
      tertiary: '#1A7F37',
      error: '#CF222E',
    },
  },
  {
    id: 'tokyoNight',
    label: 'Tokyo Night',
    dark: {
      background: '#1A1B26',
      containerLow: '#16161E',
      container: '#1F2335',
      containerHigh: '#292E42',
      containerHighest: '#414868',
      border: '#292E42',
      line: '#3B4261',
      text: '#C0CAF5',
      muted: '#565F89',
      primary: '#7AA2F7',
      secondary: '#BB9AF7',
      tertiary: '#7DCFFF',
      error: '#F7768E',
    },
    light: {
      background: '#E1E2E7',
      containerLow: '#D0D5E3',
      container: '#D0D5E3',
      containerHigh: '#C4C8DA',
      containerHighest: '#B4B9D1',
      border: '#C4C8DA',
      line: '#A4AAC7',
      text: '#3760BF',
      muted: '#848CB5',
      primary: '#2E7DE9',
      secondary: '#9854F1',
      tertiary: '#007197',
      error: '#F52A65',
    },
  },
  {
    id: 'ayu',
    label: 'Ayu',
    dark: {
      background: '#0F1419',
      containerLow: '#181E26',
      container: '#212733',
      containerHigh: '#2D3542',
      containerHighest: '#384451',
      border: '#2D3542',
      line: '#3E4B59',
      text: '#BFBDB6',
      muted: '#626A73',
      primary: '#E6B450',
      secondary: '#59C2FF',
      tertiary: '#D2A6FF',
      error: '#F07178',
    },
    light: {
      background: '#FAFAFA',
      containerLow: '#F3F4F5',
      container: '#EDEEF0',
      containerHigh: '#E4E6E8',
      containerHighest: '#D8DBDE',
      border: '#E4E6E8',
      line: '#C7CCD1',
      text: '#5C6773',
      muted: '#828C99',
      primary: '#FF6A00',
      secondary: '#41A6D9',
      tertiary: '#A37ACC',
      error: '#F07178',
    },
  },
];

interface Rgb {
  r: number;
  g: number;
  b: number;
}

function hexToRgb(hex: string): Rgb {
  const clean = hex.replace('#', '');
  const num = parseInt(clean, 16);
  return {
    r: (num >> 16) & 255,
    g: (num >> 8) & 255,
    b: num & 255,
  };
}

function rgbToHex({ r, g, b }: Rgb): string {
  const toHex = (v: number) =>
    Math.max(0, Math.min(255, Math.round(v)))
      .toString(16)
      .padStart(2, '0');
  return `#${toHex(r)}${toHex(g)}${toHex(b)}`.toUpperCase();
}

function relativeLuminance(rgb: Rgb): number {
  const linear = [rgb.r, rgb.g, rgb.b].map((c) => {
    const s = c / 255;
    return s <= 0.03928 ? s / 12.92 : Math.pow((s + 0.055) / 1.055, 2.4);
  });
  return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2];
}

export function contrastRatio(hexA: string, hexB: string): number {
  const lumA = relativeLuminance(hexToRgb(hexA));
  const lumB = relativeLuminance(hexToRgb(hexB));
  const lighter = Math.max(lumA, lumB);
  const darker = Math.min(lumA, lumB);
  return (lighter + 0.05) / (darker + 0.05);
}

function mixHex(hexA: string, hexB: string, t: number): string {
  const a = hexToRgb(hexA);
  const b = hexToRgb(hexB);
  return rgbToHex({
    r: a.r + (b.r - a.r) * t,
    g: a.g + (b.g - a.g) * t,
    b: a.b + (b.b - a.b) * t,
  });
}

function isDarkColor(hex: string): boolean {
  return relativeLuminance(hexToRgb(hex)) < 0.2;
}

/**
 * Mirrors Boorusphere's contrast lifting from contrast.dart:
 * lifts fg toward the opposing extreme of the surfaces until it clears minRatio
 * against every surface in the list.
 */
export function readableOnSurfaces(
  fg: string,
  surfaces: string[],
  minRatio = 4.5,
): string {
  const darkPage = isDarkColor(surfaces[0]);
  const target = darkPage ? '#FFFFFF' : '#000000';
  let current = fg;
  for (let i = 0; i <= 24; i++) {
    const passesAll = surfaces.every((s) => contrastRatio(current, s) >= minRatio);
    if (passesAll) return current;
    current = mixHex(fg, target, i / 24);
  }
  return target;
}

export function readableOn(bg: string): string {
  return contrastRatio('#FFFFFF', bg) >= contrastRatio('#111111', bg)
    ? '#FFFFFF'
    : '#111111';
}

export interface ResolvedThemeTokens {
  mode: ThemeMode;
  palette: PaletteSpec;
  isDarkOnlyFallback: boolean;
  isMidnight: boolean;
  background: string;
  surfaceLow: string;
  surface: string;
  surfaceHigh: string;
  surfaceHighest: string;
  border: string;
  line: string;
  text: string;
  muted: string;
  accent: string;
  onAccent: string;
  accentText: string;
  accentSoft: string;
  secondary: string;
  tertiary: string;
  error: string;
  gradientColors: [string, string, string];
}

export function resolveThemeTokens(
  paletteId: PaletteId,
  mode: ThemeMode,
): ResolvedThemeTokens {
  const spec = PALETTES.find((p) => p.id === paletteId) ?? PALETTES[0];
  const isMidnight = mode === 'midnight';
  const isDay = mode === 'day';

  let ramp: PaletteRamp;
  let isDarkOnlyFallback = false;

  if (isDay) {
    if (spec.light) {
      ramp = spec.light;
    } else {
      // Neutral Surround Rule: dark-only editor palettes use neutral light page + seeded accent.
      isDarkOnlyFallback = true;
      const defaultLight = PALETTES[0].light!;
      ramp = {
        ...defaultLight,
        primary: readableOnSurfaces(spec.dark.primary, [
          defaultLight.background,
          defaultLight.containerHigh,
        ]),
        secondary: readableOnSurfaces(spec.dark.secondary, [
          defaultLight.background,
          defaultLight.containerHigh,
        ]),
        tertiary: readableOnSurfaces(spec.dark.tertiary, [
          defaultLight.background,
          defaultLight.containerHigh,
        ]),
      };
    }
  } else {
    ramp = spec.dark;
  }

  const background = isMidnight ? '#000000' : ramp.background;
  const surfaceLow = isMidnight ? '#000000' : ramp.containerLow;
  const surface = isMidnight ? '#000000' : ramp.container;
  const surfaceHigh = isMidnight ? '#000000' : ramp.containerHigh;
  const surfaceHighest = isMidnight ? '#141418' : ramp.containerHighest;

  const surfaces = [background, surfaceLow, surface, surfaceHigh, surfaceHighest];

  const text = readableOnSurfaces(ramp.text, surfaces, 4.5);
  const muted = readableOnSurfaces(ramp.muted, surfaces, 4.5);
  const accent = readableOnSurfaces(ramp.primary, [background], 3.2);
  const accentText = readableOnSurfaces(ramp.primary, surfaces, 4.5);
  const onAccent = readableOn(accent);
  const accentSoft = mixHex(background, accent, isDay ? 0.14 : 0.22);
  const border = readableOnSurfaces(ramp.border, surfaces, isMidnight ? 1.85 : 1.45);
  const line = readableOnSurfaces(ramp.line, surfaces, 3.2);

  const secondary = readableOnSurfaces(ramp.secondary, surfaces, 4.5);
  const tertiary = readableOnSurfaces(ramp.tertiary, surfaces, 4.5);
  const error = readableOnSurfaces(ramp.error, surfaces, 4.5);

  // Subtle ambient colors for ShaderGradient backdrop (low contrast against page bg)
  const gradientBase = background;
  const gradientMid = mixHex(background, surfaceHigh, 0.75);
  const gradientHighlight = mixHex(background, accent, isDay ? 0.16 : 0.24);

  return {
    mode,
    palette: spec,
    isDarkOnlyFallback,
    isMidnight,
    background,
    surfaceLow,
    surface,
    surfaceHigh,
    surfaceHighest,
    border,
    line,
    text,
    muted,
    accent,
    onAccent,
    accentText,
    accentSoft,
    secondary,
    tertiary,
    error,
    gradientColors: [gradientBase, gradientMid, gradientHighlight],
  };
}
