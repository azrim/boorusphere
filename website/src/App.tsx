import { useEffect } from 'react';
import { AnimatePresence, MotionConfig, motion } from 'motion/react';
import { LocaleProvider } from '@/context/LocaleContext';
import { ThemeProvider } from '@/context/ThemeContext';
import { useActiveView } from '@/hooks/useActiveView';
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

function PageContent() {
  const { status, release, retry } = useLatestRelease();
  const { view, navigate } = useActiveView();
  const isHome = view === 'home';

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
