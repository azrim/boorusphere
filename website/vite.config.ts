import { readFileSync } from 'node:fs';
import path from 'node:path';
import tailwindcss from '@tailwindcss/vite';
import react from '@vitejs/plugin-react';
import { defineConfig } from 'vite';

interface SnapshotAsset {
  name: string;
  browser_download_url: string;
  size: number;
}

// public/release.json is refreshed by the deploy workflow before the build,
// so the version, the no-JS download link and the JSON-LD follow it.
const snapshot = JSON.parse(
  readFileSync(path.resolve(__dirname, 'public/release.json'), 'utf8'),
) as {
  tag_name: string;
  html_url?: string;
  published_at?: string;
  assets?: SnapshotAsset[];
};
const releaseVersion = snapshot.tag_name.replace(/^v/, '');
const arm64Asset = snapshot.assets?.find((a) => a.name.includes('arm64-v8a'));
const releaseSnapshot = {
  tag_name: snapshot.tag_name,
  html_url: snapshot.html_url,
  published_at: snapshot.published_at,
  assets: (snapshot.assets ?? []).map(({ name, browser_download_url, size }) => ({
    name,
    browser_download_url,
    size,
  })),
};

export default defineConfig({
  base: '/',
  define: {
    __RELEASE_SNAPSHOT__: JSON.stringify(releaseSnapshot),
  },
  plugins: [
    react(),
    tailwindcss(),
    {
      name: 'release-placeholders',
      transformIndexHtml: (html) =>
        html
          .replaceAll('%RELEASE_VERSION%', releaseVersion)
          .replaceAll(
            '%RELEASE_ARM64_URL%',
            arm64Asset?.browser_download_url ??
              'https://github.com/azrim/boorusphere/releases/latest',
          ),
    },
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
