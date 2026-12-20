// Plain data with relative imports only: vite.config.ts reads it at build
// time to write one static HTML file per route.
import type { Locale } from './i18n';

export type ViewId =
  | 'home'
  | 'screens'
  | 'features'
  | 'themes'
  | 'boards'
  | 'install'
  | 'faq';

export const VIEW_IDS: ViewId[] = [
  'home',
  'screens',
  'features',
  'themes',
  'boards',
  'install',
  'faq',
];

/** The path each view is served at, with a trailing slash for GitHub Pages. */
export function viewPath(view: ViewId): string {
  return view === 'home' ? '/' : `/${view}/`;
}

export const VIEW_META: Record<
  Locale,
  Record<ViewId, { title: string; description: string }>
> = {
  en: {
    home: {
      title: 'Boorusphere - Android Booru Client for Danbooru, Gelbooru, e621 & More',
      description:
        'Boorusphere is an open-source Android booru client for Danbooru, Gelbooru, Safebooru, Moebooru, e621, and more with tag blocking and AMOLED themes.',
    },
    screens: {
      title: 'Selected Screens | Boorusphere Android Booru Client',
      description:
        'Inspect real Android screenshots of Boorusphere across the staggered feed grid, full-screen gesture viewer, drawer, and batch tag actions.',
    },
    features: {
      title: 'Features & Tags Blocker | Boorusphere Android Booru Client',
      description:
        'Explore automatic booru scanning, shared 2 GB media cache, passphrase backups, PBKDF2 PIN lock, and interactive Tags Blocker expressions.',
    },
    themes: {
      title: 'Curated Themes & Midnight AMOLED | Boorusphere',
      description:
        'Preview Day, Night, and pure #000000 Midnight AMOLED modes with ten curated editor palettes including Dracula, Catppuccin, Nord, and Tokyo Night.',
    },
    boards: {
      title: 'Supported Booru Boards & Engines (Danbooru, Gelbooru, e621) | Boorusphere',
      description:
        'Browse 10 built-in presets and 8 booru parser engines including Danbooru, Gelbooru, Safebooru, Moebooru, e621, Shimmie, Szurubooru, and Philomena.',
    },
    install: {
      title: 'Download Boorusphere APK for Android | Boorusphere',
      description:
        'Download signed Android release APKs (arm64-v8a, armeabi-v7a, x86_64, universal) directly from GitHub Releases and verify versionCode offsets.',
    },
    faq: {
      title: 'Frequently Asked Questions | Boorusphere',
      description:
        'Answers on APK variants, versionCode updates, board API keys, empty search filters, download folders, backups, and on-device privacy.',
    },
  },
  id: {
    home: {
      title: 'Boorusphere - Klien Booru Android untuk Danbooru, Gelbooru, e621 & Lainnya',
      description:
        'Boorusphere adalah klien booru Android open-source untuk Danbooru, Gelbooru, Safebooru, Moebooru, e621, dan lainnya dengan pemblokir tag serta tema AMOLED.',
    },
    screens: {
      title: 'Tangkapan Layar | Klien Booru Android Boorusphere',
      description:
        'Lihat tangkapan layar Android asli Boorusphere untuk grid timeline, viewer layar penuh dengan gestur, drawer, dan aksi batch tag.',
    },
    features: {
      title: 'Fitur & Pemblokir Tag | Boorusphere',
      description:
        'Pelajari pemindaian board otomatis, cache media 2 GB, cadangan terenkripsi, kunci PIN PBKDF2, dan uji ekspresi Tags Blocker secara langsung.',
    },
    themes: {
      title: 'Sepuluh Tema Kurasi & Midnight AMOLED | Boorusphere',
      description:
        'Pratinjau mode Terang, Gelap, dan Midnight AMOLED hitam murni #000000 beserta sepuluh palet editor seperti Dracula, Catppuccin, Nord, dan Tokyo Night.',
    },
    boards: {
      title: 'Board & Engine Didukung (Danbooru, Gelbooru, e621) | Boorusphere',
      description:
        'Jelajahi 10 preset bawaan dan 8 keluarga parser termasuk Danbooru, Gelbooru, Safebooru, Moebooru, e621, Shimmie, Szurubooru, dan Philomena.',
    },
    install: {
      title: 'Unduh APK Boorusphere untuk Android | Boorusphere',
      description:
        'Unduh APK rilis resmi bertanda tangan sertifikat resmi (arm64-v8a, armeabi-v7a, x86_64, universal) langsung dari GitHub Releases.',
    },
    faq: {
      title: 'Pertanyaan Umum (FAQ) | Boorusphere',
      description:
        'Jawaban soal varian APK, aturan versionCode saat update, API key board, filter hasil kosong, folder unduhan, cadangan, dan privasi lokal.',
    },
  },
};

