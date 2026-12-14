import { useEffect } from 'react';
import { AnimatePresence, MotionConfig, motion } from 'motion/react';
import { type Locale } from '@/data/i18n';
import { LocaleProvider, useLocale } from '@/context/LocaleContext';
import { ThemeProvider } from '@/context/ThemeContext';
import { type ViewId, useActiveView } from '@/hooks/useActiveView';
import { useLatestRelease } from '@/hooks/useLatestRelease';
import { BoardsSection } from '@/components/sections/BoardsSection';
import { FaqSection } from '@/components/sections/FaqSection';
import { Features } from '@/components/sections/Features';
import { Footer } from '@/components/sections/Footer';
import { Hero } from '@/components/sections/Hero';
import { InstallSection } from '@/components/sections/InstallSection';
import { Navbar } from '@/components/sections/Navbar';
import { ShowcaseDeck } from '@/components/sections/ShowcaseDeck';
import { ThemeStudio } from '@/components/sections/ThemeStudio';

const VIEW_META: Record<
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

function PageContent() {
  const { status, release, retry } = useLatestRelease();
  const { view, navigate } = useActiveView();
  const { locale } = useLocale();
  const isHome = view === 'home';

  useEffect(() => {
    const meta = VIEW_META[locale][view];
    document.title = meta.title;
    const descEl = document.querySelector('meta[name="description"]');
    if (descEl) {
      descEl.setAttribute('content', meta.description);
    }
  }, [view, locale]);

  useEffect(() => {
    const html = document.documentElement;
    const body = document.body;
    if (isHome) {
      html.style.overflow = 'hidden';
      body.style.overflow = 'hidden';
    } else {
      html.style.overflow = '';
      body.style.overflow = '';
    }
    return () => {
      html.style.overflow = '';
      body.style.overflow = '';
    };
  }, [isHome]);

  if (isHome) {
    return (
      <div className="flex h-[100dvh] flex-col overflow-hidden text-[var(--text)]">
        <Navbar
          releaseTag={release.tagName}
          activeView={view}
          onNavigate={navigate}
        />
        <main className="flex min-h-0 flex-1 flex-col overflow-hidden">
          <Hero release={release} onNavigate={navigate} />
        </main>
      </div>
    );
  }

  return (
    <div className="flex min-h-screen flex-col text-[var(--text)]">
      <Navbar
        releaseTag={release.tagName}
        activeView={view}
        onNavigate={navigate}
      />
      <main className="flex-1">
        <AnimatePresence mode="wait">
          <motion.div
            key={view}
            initial={{ opacity: 0, y: 12 }}
            animate={{ opacity: 1, y: 0 }}
            exit={{ opacity: 0, y: -8 }}
            transition={{ duration: 0.22, ease: [0.16, 1, 0.3, 1] }}
          >
            {view === 'screens' && <ShowcaseDeck />}
            {view === 'features' && <Features />}
            {view === 'themes' && <ThemeStudio />}
            {view === 'boards' && <BoardsSection />}
            {view === 'install' && (
              <InstallSection
                status={status}
                release={release}
                onRetry={retry}
              />
            )}
            {view === 'faq' && <FaqSection />}
          </motion.div>
        </AnimatePresence>
      </main>
      <Footer onNavigate={navigate} />
    </div>
  );
}

export function App() {
  return (
    <MotionConfig reducedMotion="user">
      <ThemeProvider>
        <LocaleProvider>
          <PageContent />
        </LocaleProvider>
      </ThemeProvider>
    </MotionConfig>
  );
}

export default App;
