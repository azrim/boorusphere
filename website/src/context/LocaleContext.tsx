import React, { createContext, useContext, useEffect, useMemo } from 'react';
import { COPY, type Locale, type SiteCopy } from '@/data/i18n';
import { createStoredValue } from '@/lib/storedValue';

interface LocaleContextValue {
  locale: Locale;
  setLocale: (locale: Locale) => void;
  t: SiteCopy;
}

const LocaleContext = createContext<LocaleContextValue | null>(null);

const localeStore = createStoredValue<Locale>(
  'boorusphere-lang',
  (raw) => (raw === 'id' ? 'id' : 'en'),
  'en',
);

export function LocaleProvider({ children }: { children: React.ReactNode }) {
  const locale = localeStore.useValue();
  const setLocale = localeStore.set;

  useEffect(() => {
    document.documentElement.lang = locale;
  }, [locale]);

  const value = useMemo(
    () => ({ locale, setLocale, t: COPY[locale] }),
    [locale, setLocale],
  );

  return <LocaleContext.Provider value={value}>{children}</LocaleContext.Provider>;
}

export function useLocale(): LocaleContextValue {
  const ctx = useContext(LocaleContext);
  if (!ctx) throw new Error('useLocale must be used inside LocaleProvider');
  return ctx;
}
