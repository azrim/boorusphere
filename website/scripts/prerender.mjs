// Writes each route's server-rendered markup into its dist/<route>/index.html
// so the page paints before the scripts load. Runs after both Vite builds.
import { readFileSync, rmSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('..', import.meta.url));
const ssrDir = `${root}dist-ssr`;
const { render, VIEW_IDS } = await import(`file://${ssrDir}/entry-server.js`);

const EMPTY_ROOT = '<div id="root"></div>';

for (const view of VIEW_IDS) {
  const file =
    view === 'home' ? `${root}dist/index.html` : `${root}dist/${view}/index.html`;
  const html = readFileSync(file, 'utf8');
  if (!html.includes(EMPTY_ROOT)) {
    throw new Error(`${file} has no empty #root to fill`);
  }
  const markup = await render(view);
  writeFileSync(file, html.replace(EMPTY_ROOT, () => `<div id="root">${markup}</div>`));
  console.log(`prerendered ${view}`);
}

rmSync(ssrDir, { recursive: true, force: true });
