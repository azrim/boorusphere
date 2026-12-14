import React, { createContext, useContext, useEffect, useMemo, useState } from 'react';
import { COPY, type Locale, type SiteCopy } from '@/data/i18n';

interface LocaleContextValue {
  locale: Locale;
  setLocale: (locale: Locale) => void;
  t: SiteCopy;
}

const LocaleContext = createContext<LocaleContextValue | null>(null);

const LANG_KEY = 'boorusphere-lang';

function readStoredLocale(): Locale {
  try {
    const val = localStorage.getItem(LANG_KEY);
    if (val === 'en' || val === 'id') return val;
  } catch {
    // Ignore storage access errors.
  }
  return 'en';
}

export function LocaleProvider({ children }: { children: React.ReactNode }) {
  const [locale, setLocaleState] = useState<Locale>(readStoredLocale);

  const setLocale = (next: Locale) => {
    setLocaleState(next);
    try {
      localStorage.setItem(LANG_KEY, next);
    } catch {
      // Ignore storage access errors.
    }
  };

  useEffect(() => {
    document.documentElement.lang = locale;
  }, [locale]);

  const value = useMemo(
    () => ({ locale, setLocale, t: COPY[locale] }),
    [locale],
  );

  return <LocaleContext.Provider value={value}>{children}</LocaleContext.Provider>;
}

export function useLocale(): LocaleContextValue {
  const ctx = useContext(LocaleContext);
  if (!ctx) throw new Error('useLocale must be used inside LocaleProvider');
  return ctx;
}
