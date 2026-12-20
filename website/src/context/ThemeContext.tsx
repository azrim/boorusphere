import React, { createContext, useContext, useEffect, useMemo, useState } from 'react';
import {
  type PaletteId,
  type ResolvedThemeTokens,
  type ThemeMode,
  PALETTES,
  resolveThemeTokens,
} from '@/data/palettes';

interface ThemeContextValue {
  mode: ThemeMode;
  setMode: (mode: ThemeMode) => void;
  palette: PaletteId;
  setPalette: (palette: PaletteId) => void;
  tokens: ResolvedThemeTokens;
}

const ThemeContext = createContext<ThemeContextValue | null>(null);

const MODE_KEY = 'boorusphere-mode';
const PALETTE_KEY = 'boorusphere-palette';

function readStoredMode(): ThemeMode {
  try {
    const val = localStorage.getItem(MODE_KEY);
    if (val === 'day' || val === 'night' || val === 'midnight') return val;
  } catch {
    // Ignore storage access errors.
  }
  return systemMode();
}

/** A first visit follows the system appearance, as the app does by default. */
function systemMode(): ThemeMode {
  return typeof window !== 'undefined' &&
    window.matchMedia('(prefers-color-scheme: light)').matches
    ? 'day'
    : 'night';
}

function readStoredPalette(): PaletteId {
  try {
    const val = localStorage.getItem(PALETTE_KEY);
    if (val && PALETTES.some((p) => p.id === val)) {
      return val as PaletteId;
    }
  } catch {
    // Ignore storage access errors.
  }
  return 'default';
}

export function ThemeProvider({ children }: { children: React.ReactNode }) {
  const [mode, setModeState] = useState<ThemeMode>(readStoredMode);
  const [palette, setPaletteState] = useState<PaletteId>(readStoredPalette);

  const tokens = useMemo(() => resolveThemeTokens(palette, mode), [palette, mode]);

  const setMode = (next: ThemeMode) => {
    setModeState(next);
    try {
      localStorage.setItem(MODE_KEY, next);
    } catch {
      // Ignore storage access errors.
    }
  };

  const setPalette = (next: PaletteId) => {
    setPaletteState(next);
    try {
      localStorage.setItem(PALETTE_KEY, next);
    } catch {
      // Ignore storage access errors.
    }
  };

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
    [mode, palette, tokens],
  );

  return <ThemeContext.Provider value={value}>{children}</ThemeContext.Provider>;
}

export function useTheme(): ThemeContextValue {
  const ctx = useContext(ThemeContext);
  if (!ctx) throw new Error('useTheme must be used inside ThemeProvider');
  return ctx;
}
