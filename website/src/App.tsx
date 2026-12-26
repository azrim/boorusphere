import { lazy, Suspense, useEffect } from 'react';
import { AnimatePresence, MotionConfig, motion } from 'motion/react';
import { VIEW_META, viewPath } from '@/data/routeMeta';
import { LocaleProvider, useLocale } from '@/context/LocaleContext';
import { ThemeProvider } from '@/context/ThemeContext';
import { type ViewId, useActiveView } from '@/hooks/useActiveView';
import { useLatestRelease } from '@/hooks/useLatestRelease';
import { SPRING_FLUID } from '@/lib/motion';
import { Footer } from '@/components/sections/Footer';
import { Navbar } from '@/components/sections/Navbar';

const Hero = lazy(() => import('@/components/sections/Hero').then(m => ({ default: m.Hero })));
const ShowcaseDeck = lazy(() => import('@/components/sections/ShowcaseDeck').then(m => ({ default: m.ShowcaseDeck })));
const Features = lazy(() => import('@/components/sections/Features').then(m => ({ default: m.Features })));
const ThemeStudio = lazy(() => import('@/components/sections/ThemeStudio').then(m => ({ default: m.ThemeStudio })));
const BoardsSection = lazy(() => import('@/components/sections/BoardsSection').then(m => ({ default: m.BoardsSection })));
const InstallSection = lazy(() => import('@/components/sections/InstallSection').then(m => ({ default: m.InstallSection })));
const FaqSection = lazy(() => import('@/components/sections/FaqSection').then(m => ({ default: m.FaqSection })));

function PageContent({ initialView }: { initialView?: ViewId }) {
  const { status, release, retry } = useLatestRelease();
  const { view, navigate } = useActiveView(initialView);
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

  return (
    <div className="flex min-h-screen flex-col text-[var(--text)]">
      <Navbar
        releaseTag={release.tagName}
        activeView={view}
        onNavigate={navigate}
      />
      <main className="flex-1">
        <Suspense fallback={<div role="status" className="p-6 text-center">{VIEW_META[locale][view].title}</div>}>
          {isHome ? <Hero release={release} onNavigate={navigate} /> : (
            <AnimatePresence mode="wait" initial={false}>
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
          )}
        </Suspense>
      </main>
      <Footer onNavigate={navigate} />
    </div>
  );
}

/**
 * `initialView` is the route a prerender renders. The outer AnimatePresence
 * with initial={false} renders every motion element at its resting state on
 * first paint, so the prerendered HTML is visible before scripts load and
 * hydration replays no entrance animations.
 */
export function App({ initialView }: { initialView?: ViewId }) {
  return (
    <MotionConfig reducedMotion="user">
      <AnimatePresence initial={false}>
        <ThemeProvider key="app">
          <LocaleProvider>
            <PageContent initialView={initialView} />
          </LocaleProvider>
        </ThemeProvider>
      </AnimatePresence>
    </MotionConfig>
  );
}

export default App;
