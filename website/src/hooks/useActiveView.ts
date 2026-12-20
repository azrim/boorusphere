import { useCallback, useEffect, useState } from 'react';
import { VIEW_IDS, type ViewId, viewPath } from '@/data/routeMeta';

export type { ViewId };

/** Hash links from the hash-routed site, kept so old shares still land. */
const LEGACY_HASHES: Record<string, ViewId> = {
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

function parseViewFromPath(pathname: string): ViewId {
  const segment = pathname.replace(/^\/+|\/+$/g, '').toLowerCase();
  return VIEW_IDS.find((id) => id === segment) ?? 'home';
}

/** Reads the view, rewriting a legacy hash URL to its path first. */
function readView(): ViewId {
  const legacy = LEGACY_HASHES[window.location.hash.trim().toLowerCase()];
  if (legacy) {
    window.history.replaceState(null, '', viewPath(legacy));
    return legacy;
  }
  return parseViewFromPath(window.location.pathname);
}

export function viewHref(view: ViewId): string {
  return viewPath(view);
}

export function useActiveView() {
  const [view, setView] = useState<ViewId>(() =>
    typeof window !== 'undefined' ? readView() : 'home',
  );

  useEffect(() => {
    const onPopState = () => setView(readView());
    window.addEventListener('popstate', onPopState);
    return () => window.removeEventListener('popstate', onPopState);
  }, []);

  const navigate = useCallback((next: ViewId) => {
    const target = viewPath(next);
    if (window.location.pathname !== target) {
      window.history.pushState(null, '', target);
    }
    setView(next);
    window.scrollTo({ top: 0, behavior: 'instant' as ScrollBehavior });
  }, []);

  return { view, navigate };
}
