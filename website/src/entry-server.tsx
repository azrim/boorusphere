import { StrictMode } from 'react';
import { renderToString } from 'react-dom/server';
import { App } from '@/App';
import { type ViewId } from '@/data/routeMeta';

export { VIEW_IDS } from '@/data/routeMeta';

/** The markup the build writes into a route's `#root` (see scripts/prerender.mjs). */
export function render(view: ViewId): string {
  return renderToString(
    <StrictMode>
      <App initialView={view} />
    </StrictMode>,
  );
}
