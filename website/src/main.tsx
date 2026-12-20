import { StrictMode } from 'react';
import { createRoot, hydrateRoot } from 'react-dom/client';
import { App } from '@/App';
import { legacyHashTarget } from '@/hooks/useActiveView';
import '@/index.css';

const legacy = legacyHashTarget();

if (legacy) {
  // An old #/route link: load that route's own prerendered page instead.
  window.location.replace(legacy);
} else {
  const root = document.getElementById('root')!;
  const app = (
    <StrictMode>
      <App />
    </StrictMode>
  );
  if (root.hasChildNodes()) {
    hydrateRoot(root, app);
  } else {
    createRoot(root).render(app);
  }
}
