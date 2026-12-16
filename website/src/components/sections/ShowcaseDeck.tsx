import { useCallback, useEffect, useState } from 'react';
import * as DialogPrimitive from '@radix-ui/react-dialog';
import { Expand, NavArrowLeft, NavArrowRight, Xmark } from 'iconoir-react';
import { AnimatePresence, motion } from 'motion/react';
import { useLocale } from '@/context/LocaleContext';
import { useTheme } from '@/context/ThemeContext';
import { type SiteCopy } from '@/data/i18n';
import {
  SILK_EASE,
  SPRING_FLUID,
  SPRING_GENTLE,
  SPRING_TACTILE,
  useTilt3D,
} from '@/lib/motion';
import { cn } from '@/lib/utils';

const MODAL_SPRING = {
  type: 'spring' as const,
  stiffness: 320,
  damping: 26,
  mass: 0.85,
};

const DECK_STYLES = {
  lavender: {
    bg: 'var(--card-lavender)',
    deep: 'var(--card-lavender-ink)',
  },
  periwinkle: {
    bg: 'var(--card-periwinkle)',
    deep: 'var(--card-periwinkle-ink)',
  },
  pink: {
    bg: 'var(--card-pink)',
    deep: 'var(--card-pink-ink)',
  },
};

function useIsDesktop(): boolean {
  const [isDesktop, setIsDesktop] = useState(() =>
    typeof window !== 'undefined'
      ? window.matchMedia('(min-width: 768px)').matches
      : true,
  );

  useEffect(() => {
    const mq = window.matchMedia('(min-width: 768px)');
    setIsDesktop(mq.matches);
    const onChange = (e: MediaQueryListEvent) => setIsDesktop(e.matches);
    mq.addEventListener('change', onChange);
    return () => mq.removeEventListener('change', onChange);
  }, []);

  return isDesktop;
}

type DeckCardSpec = SiteCopy['showcase']['deckCards'][number];

function ShowcaseDeckCard({
  card,
  index,
  isDesktop,
  ariaLabel,
  onClick,
}: {
  card: DeckCardSpec;
  index: number;
  isDesktop: boolean;
  ariaLabel: string;
  onClick: () => void;
}) {
  const [hovered, setHovered] = useState(false);
  const tilt = useTilt3D(7, 5);
  const style = DECK_STYLES[card.tone];
  const isCenter = index === 1;
  const isLeft = index === 0;

  const restY = isDesktop ? (isCenter ? -14 : isLeft ? 10 : 12) : 0;
  const restRotate = isDesktop
    ? isCenter
      ? 1.25
      : isLeft
        ? -4.5
        : 3.75
    : 0;
  const initialX = isDesktop ? (isCenter ? 0 : isLeft ? 56 : -56) : 0;
  const dealDelay = isCenter ? 0.04 : isLeft ? 0.14 : 0.22;

  return (
    <div style={{ perspective: 1100 }} className={cn(isCenter && 'z-10')}>
      <motion.div
        role="button"
        tabIndex={0}
        aria-label={ariaLabel}
        onClick={onClick}
        onKeyDown={(e) => {
          if (e.key === 'Enter' || e.key === ' ') {
            e.preventDefault();
            onClick();
          }
        }}
        onMouseEnter={() => setHovered(true)}
        onMouseMove={tilt.onMouseMove}
        onMouseLeave={() => {
          setHovered(false);
          tilt.onMouseLeave();
        }}
        onFocus={() => setHovered(true)}
        onBlur={() => {
          setHovered(false);
          tilt.onMouseLeave();
        }}
        initial={{
          opacity: 0,
          x: initialX,
          y: isCenter ? 44 : 40,
          scale: 0.9,
          rotate: 0,
        }}
        animate={{
          opacity: 1,
          x: 0,
          y: restY,
          scale: 1,
          rotate: restRotate,
        }}
        whileHover={{
          y: isDesktop ? -22 : -4,
          rotate: 0,
          scale: isDesktop ? 1.035 : 1.015,
          zIndex: 20,
          transition: SPRING_GENTLE,
        }}
        whileTap={{
          scale: 0.96,
          y: isDesktop ? -10 : 0,
          transition: SPRING_TACTILE,
        }}
        transition={{
          ...SPRING_GENTLE,
          delay: dealDelay,
        }}
        style={{
          backgroundColor: style.bg,
          color: 'var(--card-ink)',
          rotateX: tilt.rotateX,
          rotateY: tilt.rotateY,
          transformStyle: 'preserve-3d',
        }}
        className="group relative flex cursor-pointer flex-col justify-between rounded-[24px] p-5 text-left will-change-transform md:min-h-[25rem]"
      >
        <div className="flex items-center justify-end">
          <motion.span
            aria-hidden="true"
            animate={
              hovered
                ? { x: 2, y: -2, scale: 1.12 }
                : { x: 0, y: 0, scale: 1 }
            }
            transition={SPRING_TACTILE}
            className="inline-flex h-8 w-8 items-center justify-center rounded-full border border-current/25"
            style={{ color: style.deep }}
          >
            <Expand className="h-3.5 w-3.5" />
          </motion.span>
        </div>

        <div className="my-4 flex justify-center overflow-hidden rounded-2xl bg-card-ink/10 p-2">
          <img
            src={card.src}
            alt={card.title}
            width={1080}
            height={2400}
            fetchPriority={isCenter ? 'high' : undefined}
            loading={isCenter ? undefined : 'lazy'}
            className="h-52 w-auto rounded-xl object-cover shadow-md sm:h-60"
          />
        </div>

        <div>
          <span className="font-display text-2xl font-extrabold tracking-tight text-card-ink">
            {card.title}
          </span>
          <p className="mt-1.5 text-sm leading-snug text-card-ink/90">
            {card.description}
          </p>
          <div className="mt-3 flex flex-wrap gap-1.5">
            {card.tags.map((tag) => (
              <span
                key={tag}
                className="rounded-full border px-3 py-1 text-xs font-semibold"
                style={{
                  borderColor: style.deep,
                  color: style.deep,
                }}
              >
                {tag}
              </span>
            ))}
          </div>
        </div>
      </motion.div>
    </div>
  );
}

export function ShowcaseDeck() {
  const { t } = useLocale();
  const { mode } = useTheme();
  const isDesktop = useIsDesktop();
  const [showWide, setShowWide] = useState(false);
  const [activeScreenId, setActiveScreenId] = useState<string | null>(null);
  const [hoveredScreenId, setHoveredScreenId] = useState<string | null>(null);
  const [slideDir, setSlideDir] = useState<1 | -1>(1);

  const screens = t.showcase.screens;
  const activeIndex = activeScreenId
    ? screens.findIndex((s) => s.id === activeScreenId)
    : -1;
  const activeScreen = activeIndex >= 0 ? screens[activeIndex] : null;

  const stepScreen = useCallback(
    (delta: 1 | -1) => {
      if (activeIndex < 0) return;
      setSlideDir(delta);
      const nextIndex = (activeIndex + delta + screens.length) % screens.length;
      setActiveScreenId(screens[nextIndex].id);
    },
    [activeIndex, screens],
  );

  useEffect(() => {
    if (!activeScreen) return;
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'ArrowRight') {
        e.preventDefault();
        stepScreen(1);
      } else if (e.key === 'ArrowLeft') {
        e.preventDefault();
        stepScreen(-1);
      }
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [activeScreen, stepScreen]);

  const wideSrc =
    mode === 'day' ? '/images/showcase-light.png' : '/images/showcase-dark.png';
  const wideAlt =
    mode === 'day' ? t.showcase.wideAltLight : t.showcase.wideAltDark;

  return (
    <section
      id="showcase"
      className="scroll-mt-24 pt-10 pb-16 sm:pt-14 sm:pb-24"
    >
      <div className="mx-auto max-w-[84rem] px-4 sm:px-6">
        {/* Choreographed fanned 3-card showcase deck */}
        <div className="mx-auto grid max-w-5xl grid-cols-1 gap-6 pt-4 md:grid-cols-3 md:gap-4">
          {t.showcase.deckCards.map((card, index) => (
            <ShowcaseDeckCard
              key={card.id}
              card={card}
              index={index}
              isDesktop={isDesktop}
              ariaLabel={`${card.title}: ${t.showcase.allScreensLabel}`}
              onClick={() => {
                setSlideDir(1);
                setActiveScreenId(card.id);
              }}
            />
          ))}
        </div>

        {/* Masked heading & staggered pills below the fanned deck */}
        <div className="mt-14 text-center">
          <div className="overflow-hidden">
            <motion.h2
              initial={{ y: '105%', opacity: 0 }}
              animate={{ y: '0%', opacity: 1 }}
              transition={{ ...SPRING_GENTLE, delay: 0.22 }}
              className="type-section text-route-screens will-change-transform"
            >
              {t.showcase.heading}
            </motion.h2>
          </div>

          <motion.p
            initial={{ y: 14, opacity: 0 }}
            animate={{ y: 0, opacity: 1 }}
            transition={{ ...SPRING_GENTLE, delay: 0.28 }}
            className="mx-auto mt-3 max-w-xl text-base text-[var(--muted)]"
          >
            {t.showcase.lead}
          </motion.p>

          <div
            onMouseLeave={() => setHoveredScreenId(null)}
            className="mt-6 flex flex-wrap items-center justify-center gap-2.5"
          >
            {screens.map((screen, idx) => {
              const isHovered = hoveredScreenId === screen.id;
              return (
                <motion.button
                  key={screen.id}
                  type="button"
                  initial={{ opacity: 0, y: 12 }}
                  animate={{ opacity: 1, y: 0 }}
                  whileHover={{ y: -2, scale: 1.03 }}
                  whileTap={{ scale: 0.96 }}
                  transition={{
                    ...SPRING_TACTILE,
                    delay: 0.3 + idx * 0.035,
                  }}
                  onMouseEnter={() => setHoveredScreenId(screen.id)}
                  onFocus={() => setHoveredScreenId(screen.id)}
                  onBlur={() => setHoveredScreenId(null)}
                  onClick={() => {
                    setSlideDir(1);
                    setActiveScreenId(screen.id);
                  }}
                  className="relative min-h-11 rounded-full border border-[var(--border)] bg-[var(--surface)] px-4 text-xs font-semibold text-[var(--text)] transition-colors hover:border-route-screens hover:text-route-screens"
                >
                  {isHovered && (
                    <motion.span
                      layoutId="screens-pill-hover"
                      transition={SPRING_TACTILE}
                      aria-hidden="true"
                      className="pointer-events-none absolute inset-0 rounded-full bg-[var(--surface-high)]"
                    />
                  )}
                  <span className="relative z-10">{screen.title}</span>
                </motion.button>
              );
            })}

            <motion.button
              type="button"
              aria-expanded={showWide}
              initial={{ opacity: 0, y: 12 }}
              animate={{ opacity: 1, y: 0 }}
              whileHover={{ y: -2, scale: 1.03 }}
              whileTap={{ scale: 0.96 }}
              transition={{
                ...SPRING_TACTILE,
                delay: 0.3 + screens.length * 0.035,
              }}
              onClick={() => setShowWide((prev) => !prev)}
              className="min-h-11 rounded-full border border-[var(--border)] bg-[var(--surface-high)] px-4 text-xs font-semibold text-[var(--text)] transition-colors hover:border-route-screens"
            >
              {showWide ? t.showcase.wideToggleHide : t.showcase.wideToggleShow}
            </motion.button>
          </div>
        </div>

        <AnimatePresence>
          {showWide && (
            <motion.div
              key="wide-showcase-panel"
              initial={{ opacity: 0, y: 20, scale: 0.97 }}
              animate={{ opacity: 1, y: 0, scale: 1 }}
              exit={{ opacity: 0, y: 12, scale: 0.98 }}
              transition={SPRING_FLUID}
              className="surface-panel mt-8 overflow-hidden rounded-[24px] p-3"
            >
              <img
                src={wideSrc}
                alt={wideAlt}
                width={2200}
                height={1200}
                className="h-auto w-full rounded-2xl object-cover"
              />
            </motion.div>
          )}
        </AnimatePresence>
      </div>

      {/* Animated Lightbox Dialog */}
      <DialogPrimitive.Root
        open={activeScreen !== null}
        onOpenChange={(open) => {
          if (!open) setActiveScreenId(null);
        }}
      >
        <AnimatePresence>
          {activeScreen && (
            <DialogPrimitive.Portal forceMount>
              <DialogPrimitive.Overlay asChild forceMount>
                <motion.div
                  initial={{ opacity: 0 }}
                  animate={{ opacity: 1 }}
                  exit={{ opacity: 0 }}
                  transition={{ duration: 0.24, ease: SILK_EASE }}
                  className="fixed inset-0 z-50 bg-black/75 backdrop-blur-sm"
                />
              </DialogPrimitive.Overlay>

              <div className="pointer-events-none fixed inset-0 z-50 flex items-center justify-center p-4">
                <DialogPrimitive.Content asChild forceMount>
                  <motion.div
                    initial={{ opacity: 0, scale: 0.88, y: 28 }}
                    animate={{ opacity: 1, scale: 1, y: 0 }}
                    exit={{
                      opacity: 0,
                      scale: 0.92,
                      y: 18,
                      transition: { duration: 0.2, ease: SILK_EASE },
                    }}
                    transition={MODAL_SPRING}
                    className="pointer-events-auto relative max-h-[92vh] w-full max-w-lg overflow-y-auto rounded-[24px] p-4 shadow-2xl surface-panel border-0 [[data-mode=midnight]_&]:border [[data-mode=midnight]_&]:border-[var(--border)] [[data-mode=midnight]_&]:shadow-none sm:p-6 focus-visible:outline-none"
                  >
                    <div className="flex items-start justify-between gap-4 border-b border-[var(--border)] pb-3">
                      <div className="min-w-0 flex-1">
                        <AnimatePresence mode="wait" initial={false}>
                          <motion.div
                            key={activeScreen.id}
                            initial={{ opacity: 0, y: 6 }}
                            animate={{ opacity: 1, y: 0 }}
                            exit={{ opacity: 0, y: -6 }}
                            transition={SPRING_FLUID}
                          >
                            <DialogPrimitive.Title className="font-display text-xl font-extrabold text-[var(--text)]">
                              {activeScreen.title}
                            </DialogPrimitive.Title>
                            <DialogPrimitive.Description className="mt-1 text-sm text-[var(--muted)]">
                              {activeScreen.caption}
                            </DialogPrimitive.Description>
                          </motion.div>
                        </AnimatePresence>
                      </div>

                      <DialogPrimitive.Close asChild>
                        <motion.button
                          type="button"
                          whileHover={{ scale: 1.12, rotate: 90 }}
                          whileTap={{ scale: 0.9 }}
                          transition={SPRING_TACTILE}
                          aria-label={t.showcase.closeLightbox}
                          className="inline-flex h-11 w-11 shrink-0 items-center justify-center rounded-xl text-[var(--text)] hover:bg-[var(--surface-high)]"
                        >
                          <Xmark aria-hidden="true" className="h-5 w-5" />
                        </motion.button>
                      </DialogPrimitive.Close>
                    </div>

                    <div className="relative mt-4 flex items-center justify-center overflow-hidden rounded-2xl bg-[var(--bg)] p-2">
                      <motion.button
                        type="button"
                        whileHover={{ scale: 1.1, x: -2 }}
                        whileTap={{ scale: 0.92 }}
                        transition={SPRING_TACTILE}
                        onClick={() => stepScreen(-1)}
                        aria-label="Previous screen"
                        className="absolute left-3 z-10 inline-flex h-11 w-11 items-center justify-center rounded-full bg-[var(--surface-high)] text-[var(--text)] shadow-md"
                      >
                        <NavArrowLeft aria-hidden="true" className="h-5 w-5" />
                      </motion.button>

                      <AnimatePresence mode="wait" custom={slideDir} initial={false}>
                        <motion.img
                          key={activeScreen.id}
                          custom={slideDir}
                          src={activeScreen.src}
                          alt={activeScreen.title}
                          width={1080}
                          height={2400}
                          initial={{
                            opacity: 0,
                            x: slideDir * 36,
                            scale: 0.96,
                          }}
                          animate={{
                            opacity: 1,
                            x: 0,
                            scale: 1,
                          }}
                          exit={{
                            opacity: 0,
                            x: slideDir * -36,
                            scale: 0.96,
                          }}
                          transition={SPRING_FLUID}
                          className="max-h-[62vh] w-auto rounded-xl object-contain will-change-transform"
                        />
                      </AnimatePresence>

                      <motion.button
                        type="button"
                        whileHover={{ scale: 1.1, x: 2 }}
                        whileTap={{ scale: 0.92 }}
                        transition={SPRING_TACTILE}
                        onClick={() => stepScreen(1)}
                        aria-label="Next screen"
                        className="absolute right-3 z-10 inline-flex h-11 w-11 items-center justify-center rounded-full bg-[var(--surface-high)] text-[var(--text)] shadow-md"
                      >
                        <NavArrowRight aria-hidden="true" className="h-5 w-5" />
                      </motion.button>
                    </div>

                    <div className="mt-4 flex items-center justify-center gap-2.5">
                      {screens.map((s, idx) => {
                        const isCurrent = s.id === activeScreen.id;
                        return (
                          <button
                            key={s.id}
                            type="button"
                            aria-label={s.title}
                            aria-current={isCurrent ? 'true' : undefined}
                            onClick={() => {
                              setSlideDir(idx >= activeIndex ? 1 : -1);
                              setActiveScreenId(s.id);
                            }}
                            className="inline-flex h-11 items-center justify-center px-1.5"
                          >
                            <span
                              className={cn(
                                'block h-2 w-2 rounded-full transition-[transform,background-color] duration-200',
                                isCurrent
                                  ? 'scale-150 bg-route-screens'
                                  : 'bg-[var(--border)] hover:bg-[var(--muted)]',
                              )}
                            />
                          </button>
                        );
                      })}
                    </div>
                  </motion.div>
                </DialogPrimitive.Content>
              </div>
            </DialogPrimitive.Portal>
          )}
        </AnimatePresence>
      </DialogPrimitive.Root>
    </section>
  );
}
