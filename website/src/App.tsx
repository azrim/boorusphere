import { useEffect } from 'react';
import { AnimatePresence, MotionConfig, motion } from 'motion/react';
import { VIEW_META, viewPath } from '@/data/routeMeta';
import { LocaleProvider, useLocale } from '@/context/LocaleContext';
import { ThemeProvider } from '@/context/ThemeContext';
import { useActiveView } from '@/hooks/useActiveView';
import { useLatestRelease } from '@/hooks/useLatestRelease';
import { SPRING_FLUID } from '@/lib/motion';
import { BoardsSection } from '@/components/sections/BoardsSection';
import { FaqSection } from '@/components/sections/FaqSection';
import { Features } from '@/components/sections/Features';
import { Footer } from '@/components/sections/Footer';
import { Hero } from '@/components/sections/Hero';
import { InstallSection } from '@/components/sections/InstallSection';
import { Navbar } from '@/components/sections/Navbar';
import { ShowcaseDeck } from '@/components/sections/ShowcaseDeck';
import { ThemeStudio } from '@/components/sections/ThemeStudio';

function PageContent() {
  const { status, release, retry } = useLatestRelease();
  const { view, navigate } = useActiveView();
  const { locale } = useLocale();
  const isHome = view === 'home';

  useEffect(() => {
    const meta = VIEW_META[locale][view];
    document.title = meta.title;
    const url = `https://boorusphere.cv${viewPath(view)}`;
    const set = (selector: string, attr: string, value: string) =>
      document.querySelector(selector)?.setAttribute(attr, value);
    set('meta[name="description"]', 'content', meta.description);
    set('link[rel="canonical"]', 'href', url);
    set('meta[property="og:url"]', 'content', url);
    set('meta[property="og:title"]', 'content', meta.title);
    set('meta[property="og:description"]', 'content', meta.description);
  }, [view, locale]);

  if (isHome) {
    return (
      <div className="flex min-h-screen flex-col text-[var(--text)]">
        <Navbar
          releaseTag={release.tagName}
          activeView={view}
          onNavigate={navigate}
        />
        <main className="flex-1">
          <Hero release={release} onNavigate={navigate} />
        </main>
        <Footer onNavigate={navigate} />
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
            initial={{ opacity: 0, y: 12, scale: 0.992 }}
            animate={{ opacity: 1, y: 0, scale: 1 }}
            exit={{ opacity: 0, y: -8, scale: 0.995 }}
            transition={SPRING_FLUID}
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
