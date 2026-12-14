import { useCallback, useEffect, useState } from 'react';

export type ViewId =
  | 'home'
  | 'screens'
  | 'features'
  | 'themes'
  | 'boards'
  | 'install'
  | 'faq';

const HASH_TO_VIEW: Record<string, ViewId> = {
  '': 'home',
  '#': 'home',
  '#/': 'home',
  '#top': 'home',
  '#/screens': 'screens',
  '#showcase': 'screens',
  '#/features': 'features',
  '#features': 'features',
  '#/themes': 'themes',
  '#themes': 'themes',
  '#/boards': 'boards',
  '#boards': 'boards',
  '#/install': 'install',
  '#install': 'install',
  '#/faq': 'faq',
  '#faq': 'faq',
};

function parseViewFromHash(hash: string): ViewId {
  const normalized = hash.trim().toLowerCase();
  return HASH_TO_VIEW[normalized] ?? 'home';
}

export function viewHref(view: ViewId): string {
  return view === 'home' ? '#/' : `#/${view}`;
}

export function useActiveView() {
  const [view, setView] = useState<ViewId>(() =>
    typeof window !== 'undefined' ? parseViewFromHash(window.location.hash) : 'home',
  );

  useEffect(() => {
    const onHashChange = () => {
      setView(parseViewFromHash(window.location.hash));
      window.scrollTo({ top: 0, behavior: 'instant' as ScrollBehavior });
    };
    window.addEventListener('hashchange', onHashChange);
    return () => window.removeEventListener('hashchange', onHashChange);
  }, []);

  const navigate = useCallback((next: ViewId) => {
    const targetHash = viewHref(next);
    if (window.location.hash !== targetHash) {
      window.location.hash = targetHash;
    }
    setView(next);
    window.scrollTo({ top: 0, behavior: 'instant' as ScrollBehavior });
  }, []);

  return { view, navigate };
}
