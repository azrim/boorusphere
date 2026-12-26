import { StrictMode } from 'react';
import { prerender } from 'react-dom/static';
import { App } from '@/App';
import { type ViewId } from '@/data/routeMeta';

export { VIEW_IDS } from '@/data/routeMeta';

/** The markup the build writes into a route's `#root` (see scripts/prerender.mjs). */
export async function render(view: ViewId): Promise<string> {
  const { prelude } = await prerender(
    <StrictMode>
      <App initialView={view} />
    </StrictMode>,
    {
      // A static page must not rely on a script to reveal streamed sections.
      progressiveChunkSize: Number.MAX_SAFE_INTEGER,
      onError(error) {
        throw error;
      },
    },
  );
  return new Response(prelude).text();
}
