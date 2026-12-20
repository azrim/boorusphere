import { type KeyboardEvent, useState } from 'react';
import {
  ColorFilter,
  Download,
  Expand,
  HalfMoon,
  LayoutLeft,
  Server,
  Xmark,
} from 'iconoir-react';
import { AnimatePresence, LayoutGroup, motion } from 'motion/react';
import { useLocale } from '@/context/LocaleContext';
import { useTheme } from '@/context/ThemeContext';
import { SUPPORTED_ENGINES } from '@/data/boards';
import { PALETTES, type ThemeMode } from '@/data/palettes';
import { getThemeScreenshotSrc } from '@/data/themeScreenshots';
import { type ViewId, viewHref } from '@/hooks/useActiveView';
import { type ReleaseInfo } from '@/hooks/useLatestRelease';
import {
  SPRING_FLUID,
  SPRING_GENTLE,
  SPRING_TACTILE,
  useMagnetic,
} from '@/lib/motion';
import { BrandWordmark } from '@/components/ui/brand-wordmark';
import { FluidPillButton } from '@/components/ui/fluid-pill-button';
import { cn } from '@/lib/utils';

type DockMode = 'overview' | 'palette' | 'darkness' | 'grid' | 'engines';

const MODE_SEQUENCE: ThemeMode[] = ['night', 'midnight', 'day'];

const MODE_COLORS: Record<
  Exclude<DockMode, 'overview'>,
  { bg: string; fg: string }
> = {
  palette: { bg: 'var(--route-features)', fg: 'var(--on-route-features)' },
  darkness: { bg: 'var(--route-themes)', fg: 'var(--on-route-themes)' },
  grid: { bg: 'var(--route-install)', fg: 'var(--on-route-install)' },
  engines: { bg: 'var(--route-boards)', fg: 'var(--on-route-boards)' },
};

/** The 3.2.1 grid the phone shows until a dock mode picks another screen. */
const HOME_CAPTURE = '/images/screen-1.webp';

interface HeroProps {
  release: ReleaseInfo;
  onNavigate: (view: ViewId) => void;
}

export function Hero({ release, onNavigate }: HeroProps) {
  const { t } = useLocale();
  const { mode, setMode, palette, setPalette, tokens } = useTheme();
  const [dockMode, setDockMode] = useState<DockMode>('overview');
  const [hoveredDockId, setHoveredDockId] = useState<Exclude<
    DockMode,
    'overview'
  > | null>(null);
  const [secondaryHovered, setSecondaryHovered] = useState(false);
  const [gridDensity, setGridDensity] = useState<2 | 3 | 4>(3);
  const [engineIdx, setEngineIdx] = useState(0);
  const secondaryMagnetic = useMagnetic(7, 4);

  function handleDockClick(next: 'palette' | 'darkness' | 'grid' | 'engines') {
    if (next === 'palette') {
      if (dockMode === 'palette') {
        const idx = PALETTES.findIndex((p) => p.id === palette);
        const nextPalette = PALETTES[(idx + 1) % PALETTES.length];
        setPalette(nextPalette.id);
      } else {
        setDockMode('palette');
      }
      return;
    }

    if (next === 'darkness') {
      if (dockMode === 'darkness') {
        const idx = MODE_SEQUENCE.indexOf(mode);
        setMode(MODE_SEQUENCE[(idx + 1) % MODE_SEQUENCE.length]);
      } else {
        setDockMode('darkness');
      }
      return;
    }

    if (next === 'grid') {
      if (dockMode === 'grid') {
        setGridDensity((prev) => (prev === 2 ? 3 : prev === 3 ? 4 : 2));
      } else {
        setDockMode('grid');
      }
      return;
    }

    if (next === 'engines') {
      if (dockMode === 'engines') {
        setEngineIdx((prev) => (prev + 1) % SUPPORTED_ENGINES.length);
      } else {
        setDockMode('engines');
      }
    }
  }

  /** Digit shortcuts only apply while focus is inside the dock toolbar. */
  function handleDockKeyDown(e: KeyboardEvent<HTMLDivElement>) {
    const shortcuts = {
      '1': 'palette',
      '2': 'darkness',
      '3': 'grid',
      '4': 'engines',
    } as const;
    const next = shortcuts[e.key as keyof typeof shortcuts];
    if (next) {
      e.preventDefault();
      handleDockClick(next);
    } else if (e.key === 'Escape' && dockMode !== 'overview') {
      setDockMode('overview');
    }
  }

  const activeEngine = SUPPORTED_ENGINES[engineIdx];
  const isActive = dockMode !== 'overview';

  const wordmarkColors =
    dockMode === 'palette'
      ? [
          tokens.accent,
          tokens.secondary,
          tokens.tertiary,
          tokens.accentText,
          tokens.error,
        ]
      : dockMode === 'darkness'
        ? [tokens.text, tokens.accentText, tokens.muted]
        : undefined;

  const readoutText =
    dockMode === 'palette'
      ? `palette: ${tokens.palette.label.toLowerCase()}; accent: ${tokens.accent};`
      : dockMode === 'darkness'
        ? `mode: ${mode}; surface: ${tokens.background};`
        : dockMode === 'grid'
          ? `grid-columns: ${gridDensity}; gap: ${gridDensity === 2 ? '16dp' : gridDensity === 3 ? '10dp' : '6dp'};`
          : dockMode === 'engines'
            ? `parser: ${activeEngine.name.toLowerCase()}; scan: auto;`
            : `release: ${release.tagName}; abi: arm64-v8a;`;

  const showsTheme = dockMode === 'palette' || dockMode === 'darkness';
  const phone = showsTheme
    ? {
        src: getThemeScreenshotSrc(palette, mode),
        alt: t.hero.themeCaptureAlt
          .replace('{palette}', tokens.palette.label)
          .replace('{mode}', t.nav.modes[mode]),
      }
    : dockMode === 'engines'
      ? { src: '/images/screen-2.webp', alt: t.showcase.screens[1].caption }
      : { src: HOME_CAPTURE, alt: t.hero.captureAlt };

  const dockIcons = {
    palette: ColorFilter,
    darkness: HalfMoon,
    grid: LayoutLeft,
    engines: Server,
  };

  return (
    <section id="top" className="overflow-x-clip px-4 sm:px-6">
      {/* The stage leaves the top of the phone in the first viewport. */}
      <div className="flex min-h-[calc(100svh-4.5rem-9.5rem)] flex-col justify-between py-4 sm:min-h-[calc(100svh-5rem-12rem)] sm:py-8">
      <div className="mx-auto flex w-full max-w-[84rem] flex-1 flex-col items-center justify-center text-center">
        <motion.h1
          initial={{ opacity: 0, y: 14 }}
          animate={{ opacity: 1, y: 0 }}
          transition={SPRING_GENTLE}
          aria-label="Boorusphere"
          className="flex justify-center"
        >
          <BrandWordmark
            size="hero"
            overrideColors={wordmarkColors}
            letterGapPx={
              dockMode === 'grid'
                ? gridDensity === 2
                  ? 8
                  : gridDensity === 3
                    ? 3
                    : 0
                : 0
            }
            dimLetters={dockMode === 'darkness' && mode === 'midnight'}
          />
        </motion.h1>

        <motion.p
          initial={{ opacity: 0, y: 10 }}
          animate={{ opacity: 1, y: 0 }}
          transition={{ ...SPRING_GENTLE, delay: 0.05 }}
          className="mt-4 max-w-xl text-sm leading-relaxed text-[var(--text)] sm:mt-6 sm:text-lg"
        >
          {t.hero.subtitle}
        </motion.p>

        <div className="mt-5 flex flex-wrap items-center justify-center gap-3 sm:mt-7">
          <FluidPillButton
            href={viewHref('install')}
            onClick={(e) => {
              e.preventDefault();
              onNavigate('install');
            }}
            bgColor="var(--route-features)"
            hoverFillColor="var(--cta-primary-hover)"
            textColor="var(--on-route-features)"
            icon={<Download aria-hidden="true" className="h-4 w-4" />}
            iconHoverOffset={{ y: 2, scale: 1.1 }}
            label={t.hero.primaryCta}
          />

          <motion.a
            href={viewHref('screens')}
            onClick={(e) => {
              e.preventDefault();
              onNavigate('screens');
            }}
            onMouseEnter={() => setSecondaryHovered(true)}
            onMouseMove={secondaryMagnetic.onMouseMove}
            onMouseLeave={() => {
              setSecondaryHovered(false);
              secondaryMagnetic.onMouseLeave();
            }}
            onFocus={() => setSecondaryHovered(true)}
            onBlur={() => {
              setSecondaryHovered(false);
              secondaryMagnetic.onMouseLeave();
            }}
            style={{ x: secondaryMagnetic.x, y: secondaryMagnetic.y }}
            whileHover={{ scale: 1.03 }}
            whileTap={{ scale: 0.96 }}
            transition={SPRING_TACTILE}
            className="inline-flex min-h-12 items-center justify-center gap-2 whitespace-nowrap rounded-full border border-[var(--line)] bg-transparent px-6 py-3 text-xs font-semibold text-[var(--text)] transition-colors hover:bg-[var(--surface-high)] sm:text-sm"
          >
            <motion.span
              animate={
                secondaryHovered
                  ? { scale: 1.15, rotate: 6 }
                  : { scale: 1, rotate: 0 }
              }
              transition={SPRING_TACTILE}
              className="inline-flex shrink-0"
            >
              <Expand aria-hidden="true" className="h-4 w-4" />
            </motion.span>
            <span>{t.hero.secondaryCta}</span>
          </motion.a>
        </div>

        <div className="mt-5 hidden flex-wrap items-center justify-center gap-x-6 gap-y-2 text-xs text-[var(--muted)] sm:flex">
          <span>{t.hero.facts.android}</span>
          <span>{t.hero.facts.engines}</span>
          <span>{t.hero.facts.license}</span>
          <span>{t.hero.facts.privacy}</span>
        </div>
      </div>

      {/* Bottom interactive token dock + live readout */}
      <LayoutGroup id="hero-dock-group">
        <div className="mx-auto mt-3 flex w-full max-w-[84rem] shrink-0 flex-col items-center justify-center gap-2.5 sm:mt-6">
          <div className="flex flex-col items-center gap-3 md:flex-row md:items-center md:gap-4">
            <motion.div
              layout="position"
              transition={SPRING_FLUID}
              className="hidden shrink-0 items-center overflow-hidden rounded-full bg-[var(--surface)] px-4 py-2.5 text-left font-mono text-xs tabular-nums text-[var(--text)] [[data-mode=midnight]_&]:bg-midnight-low [[data-mode=midnight]_&]:border [[data-mode=midnight]_&]:border-[var(--border)] sm:flex sm:w-[310px]"
            >
              <AnimatePresence mode="wait" initial={false}>
                {dockMode === 'grid' ? (
                  <motion.div
                    key={`grid-${gridDensity}`}
                    initial={{ opacity: 0, y: 4 }}
                    animate={{ opacity: 1, y: 0 }}
                    exit={{ opacity: 0, y: -4 }}
                    transition={SPRING_FLUID}
                    className="flex w-full items-center justify-between gap-2"
                  >
                    <code className="truncate">{readoutText}</code>
                    <span
                      aria-hidden="true"
                      className="inline-flex shrink-0 items-center gap-1"
                    >
                      {Array.from({ length: gridDensity }).map((_, idx) => (
                        <span
                          key={idx}
                          className="h-3 w-2 rounded-xs bg-route-install"
                        />
                      ))}
                    </span>
                  </motion.div>
                ) : (
                  <motion.code
                    key={readoutText}
                    initial={{ opacity: 0, y: 4 }}
                    animate={{ opacity: 1, y: 0 }}
                    exit={{ opacity: 0, y: -4 }}
                    transition={SPRING_FLUID}
                    className="inline-block w-full truncate"
                  >
                    {readoutText}
                  </motion.code>
                )}
              </AnimatePresence>
            </motion.div>

            <motion.div
              layout
              transition={SPRING_FLUID}
              role="toolbar"
              aria-label={t.hero.dockNote}
              onKeyDown={handleDockKeyDown}
              onMouseLeave={() => setHoveredDockId(null)}
              className="relative inline-flex items-center justify-center gap-1 rounded-full bg-[var(--surface)] p-1.5 [[data-mode=midnight]_&]:bg-midnight-low [[data-mode=midnight]_&]:border [[data-mode=midnight]_&]:border-[var(--border)]"
            >
              <AnimatePresence mode="popLayout" initial={false}>
                {isActive && (
                  <motion.button
                    key="dock-reset"
                    type="button"
                    initial={{ opacity: 0, scale: 0.7 }}
                    animate={{ opacity: 1, scale: 1 }}
                    exit={{ opacity: 0, scale: 0.7 }}
                    whileHover={{ scale: 1.08, rotate: 90 }}
                    whileTap={{ scale: 0.92 }}
                    transition={SPRING_FLUID}
                    onClick={() => setDockMode('overview')}
                    aria-label={t.hero.dockClose}
                    className="inline-flex h-11 w-11 shrink-0 items-center justify-center rounded-full bg-[var(--surface-highest)] text-[var(--text)]"
                  >
                    <Xmark aria-hidden="true" className="h-4 w-4" />
                  </motion.button>
                )}
              </AnimatePresence>

              <div className="inline-flex items-center gap-1">
                {t.hero.dockModes.map((item) => {
                  const Icon = dockIcons[item.id];
                  const active = dockMode === item.id;
                  const isHovered = hoveredDockId === item.id;
                  const pillPalette = MODE_COLORS[item.id];
                  return (
                    <div key={item.id} className="relative flex items-center">
                      <AnimatePresence initial={false}>
                        {isHovered && !active && (
                          <motion.span
                            initial={{ opacity: 0, y: 6, scale: 0.92 }}
                            animate={{ opacity: 1, y: 0, scale: 1 }}
                            exit={{ opacity: 0, y: 4, scale: 0.94 }}
                            transition={SPRING_TACTILE}
                            className="pointer-events-none absolute -top-10 left-1/2 -translate-x-1/2 whitespace-nowrap rounded-full bg-[var(--surface-highest)] px-2.5 py-1 text-xs font-semibold"
                            style={{ color: pillPalette.bg }}
                          >
                            {item.label}
                          </motion.span>
                        )}
                      </AnimatePresence>

                      <motion.button
                        layout
                        type="button"
                        title={item.hint}
                        aria-label={item.label}
                        aria-pressed={active}
                        onMouseEnter={() => setHoveredDockId(item.id)}
                        onFocus={() => setHoveredDockId(item.id)}
                        onBlur={() => setHoveredDockId(null)}
                        whileHover={{ y: -2 }}
                        whileTap={{ scale: 0.94 }}
                        transition={SPRING_FLUID}
                        onClick={() => handleDockClick(item.id)}
                        style={{
                          color: active ? pillPalette.fg : pillPalette.bg,
                        }}
                        className={cn(
                          'relative inline-flex h-11 min-w-11 items-center justify-center gap-1.5 rounded-full px-3 text-xs font-semibold transition-colors',
                          !active && 'hover:bg-[var(--surface-high)]',
                        )}
                      >
                        {active && (
                          <motion.span
                            layoutId="hero-dock-active"
                            transition={SPRING_FLUID}
                            aria-hidden="true"
                            className="pointer-events-none absolute inset-0 rounded-full"
                            style={{ backgroundColor: pillPalette.bg }}
                          />
                        )}
                        <Icon
                          aria-hidden="true"
                          className="relative z-10 h-4 w-4 shrink-0"
                        />
                        {active && (
                          <motion.span
                            layout="position"
                            initial={{ opacity: 0 }}
                            animate={{ opacity: 1 }}
                            transition={SPRING_FLUID}
                            className="relative z-10 whitespace-nowrap"
                          >
                            {item.label}
                          </motion.span>
                        )}
                      </motion.button>
                    </div>
                  );
                })}
              </div>
            </motion.div>
          </div>
        </div>
      </LayoutGroup>
      </div>

      <div className="mx-auto mt-6 flex w-full max-w-[84rem] justify-center pb-6 sm:mt-10 sm:pb-10">
        <div className="w-[min(78vw,19rem)] rounded-[30px] bg-phone-bezel p-2 shadow-[var(--shadow-phone)] ring-1 ring-white/15 sm:w-[22rem]">
          <div className="relative aspect-[9/16] overflow-hidden rounded-[22px] bg-[var(--bg)]">
            <AnimatePresence initial={false}>
              <motion.img
                key={phone.src}
                src={phone.src}
                alt={phone.alt}
                width={720}
                height={1280}
                fetchPriority={phone.src === HOME_CAPTURE ? 'high' : undefined}
                decoding="async"
                initial={{ opacity: 0 }}
                animate={{ opacity: 1 }}
                exit={{ opacity: 0 }}
                transition={{ duration: 0.25 }}
                className="absolute inset-0 h-full w-full object-cover object-top"
              />
            </AnimatePresence>
          </div>
        </div>
      </div>
    </section>
  );
}
