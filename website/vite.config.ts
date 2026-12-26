import { readFileSync } from 'node:fs';
import path from 'node:path';
import tailwindcss from '@tailwindcss/vite';
import react from '@vitejs/plugin-react';
import { type Plugin, defineConfig } from 'vite';
import { VIEW_IDS, VIEW_META, type ViewId, viewPath } from './src/data/routeMeta';
import { readRelease } from './src/data/release';

const releaseSnapshot = readRelease(
  JSON.parse(readFileSync(path.resolve(__dirname, 'public/release.json'), 'utf8')),
  process.env.EXPECTED_RELEASE_TAG,
);

const SITE = 'https://boorusphere.cv';

function escapeAttr(value: string): string {
  return value
    .replace(/&/g, '&amp;')
    .replace(/"/g, '&quot;')
    .replace(/</g, '&lt;');
}

/** Rewrites the head of the built index.html for one route. */
function pageFor(html: string, view: ViewId): string {
  const { title, description } = VIEW_META.en[view];
  const url = `${SITE}${viewPath(view)}`;
  const t = escapeAttr(title);
  const d = escapeAttr(description);
  const setContent = (src: string, attr: string, value: string) =>
    src.replace(
      new RegExp(`(<meta\\s+${attr}\\s+content=")[^"]*(")`),
      `$1${value}$2`,
    );
  let page = html.replace(/<title>[^<]*<\/title>/, `<title>${t}</title>`);
  page = setContent(page, 'name="description"', d);
  page = setContent(page, 'property="og:url"', url);
  page = setContent(page, 'property="og:title"', t);
  page = setContent(page, 'property="og:description"', d);
  page = setContent(page, 'name="twitter:title"', t);
  page = setContent(page, 'name="twitter:description"', d);
  page = page.replace(
    /(<link rel="canonical" href=")[^"]*(")/,
    `$1${url}$2`,
  );
  if (view !== 'faq') {
    page = page.replace(
      /\s*<script type="application\/ld\+json" data-route="faq">[\s\S]*?<\/script>/,
      '',
    );
  }
  return page;
}

/**
 * GitHub Pages serves files, not an SPA fallback, so every route gets its
 * own index.html with its title, description, canonical URL and cards.
 */
function routePages(): Plugin {
  return {
    name: 'route-pages',
    enforce: 'post',
    generateBundle(_, bundle) {
      const entry = bundle['index.html'];
      if (!entry || entry.type !== 'asset') return;
      const html = String(entry.source);
      for (const view of VIEW_IDS) {
        const page = pageFor(html, view);
        if (view === 'home') {
          entry.source = page;
        } else {
          this.emitFile({
            type: 'asset',
            fileName: `${view}/index.html`,
            source: page,
          });
        }
      }
      this.emitFile({
        type: 'asset',
        fileName: 'sitemap.xml',
        source: [
          '<?xml version="1.0" encoding="UTF-8"?>',
          '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">',
          ...VIEW_IDS.map((v) => `  <url><loc>${SITE}${viewPath(v)}</loc></url>`),
          '</urlset>',
          '',
        ].join('\n'),
      });
    },
  };
}

export default defineConfig({
  base: '/',
  define: {
    __LOCAL_RELEASE__: process.env.RELEASE_REFRESHED !== 'true',
    __RELEASE_SNAPSHOT__: JSON.stringify(releaseSnapshot),
  },
  plugins: [
    react(),
    tailwindcss(),
    {
      name: 'release-placeholders',
      transformIndexHtml: (html) =>
        html
          .replaceAll('%RELEASE_VERSION%', releaseSnapshot.version),
    },
    routePages(),
  ],
  resolve: {
    alias: {
      '@': path.resolve(__dirname, './src'),
    },
  },
  build: {
    rollupOptions: {
      output: {
        manualChunks(id) {
          if (id.includes('node_modules/motion')) {
            return 'motion-vendor';
          }
          if (id.includes('node_modules/react')) {
            return 'react-vendor';
          }
        },
      },
    },
  },
});
