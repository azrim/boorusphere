import React, { createContext, useContext, useEffect, useMemo } from 'react';
import {
  type PaletteId,
  type ResolvedThemeTokens,
  type ThemeMode,
  PALETTES,
  resolveThemeTokens,
} from '@/data/palettes';
import { createStoredValue } from '@/lib/storedValue';

interface ThemeContextValue {
  mode: ThemeMode;
  setMode: (mode: ThemeMode) => void;
  palette: PaletteId;
  setPalette: (palette: PaletteId) => void;
  tokens: ResolvedThemeTokens;
}

const ThemeContext = createContext<ThemeContextValue | null>(null);

/** A first visit follows the system appearance, as the app does by default. */
function systemMode(): ThemeMode {
  return typeof window !== 'undefined' &&
    window.matchMedia('(prefers-color-scheme: light)').matches
    ? 'day'
    : 'night';
}

const modeStore = createStoredValue<ThemeMode>(
  'boorusphere-mode',
  (raw) =>
    raw === 'day' || raw === 'night' || raw === 'midnight' ? raw : systemMode(),
  'night',
);

const paletteStore = createStoredValue<PaletteId>(
  'boorusphere-palette',
  (raw) =>
    raw && PALETTES.some((p) => p.id === raw) ? (raw as PaletteId) : 'default',
  'default',
);

export function ThemeProvider({ children }: { children: React.ReactNode }) {
  const mode = modeStore.useValue();
  const palette = paletteStore.useValue();
  const setMode = modeStore.set;
  const setPalette = paletteStore.set;

  const tokens = useMemo(() => resolveThemeTokens(palette, mode), [palette, mode]);

  useEffect(() => {
    const root = document.documentElement;
    root.dataset.mode = tokens.mode;
    root.dataset.palette = tokens.palette.id;
    root.style.colorScheme = tokens.mode === 'day' ? 'light' : 'dark';

    root.style.setProperty('--bg', tokens.background);
    root.style.setProperty('--surface-low', tokens.surfaceLow);
    root.style.setProperty('--surface', tokens.surface);
    root.style.setProperty('--surface-high', tokens.surfaceHigh);
    root.style.setProperty('--surface-highest', tokens.surfaceHighest);
    root.style.setProperty('--border', tokens.border);
    root.style.setProperty('--line', tokens.line);
    root.style.setProperty('--text', tokens.text);
    root.style.setProperty('--muted', tokens.muted);
    root.style.setProperty('--accent', tokens.accent);
    root.style.setProperty('--on-accent', tokens.onAccent);
    root.style.setProperty('--accent-text', tokens.accentText);
    root.style.setProperty('--accent-soft', tokens.accentSoft);
    root.style.setProperty('--secondary', tokens.secondary);
    root.style.setProperty('--tertiary', tokens.tertiary);
    root.style.setProperty('--error', tokens.error);
  }, [tokens]);

  const value = useMemo(
    () => ({ mode, setMode, palette, setPalette, tokens }),
    [mode, palette, tokens, setMode, setPalette],
  );

  return <ThemeContext.Provider value={value}>{children}</ThemeContext.Provider>;
}

export function useTheme(): ThemeContextValue {
  const ctx = useContext(ThemeContext);
  if (!ctx) throw new Error('useTheme must be used inside ThemeProvider');
  return ctx;
}
