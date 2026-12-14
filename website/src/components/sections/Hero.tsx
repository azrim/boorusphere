import { useEffect, useState } from 'react';
import {
  ColorFilter,
  Download,
  Expand,
  HalfMoon,
  LayoutLeft,
  Server,
  Xmark,
} from 'iconoir-react';
import { AnimatePresence, motion } from 'motion/react';
import { useLocale } from '@/context/LocaleContext';
import { useTheme } from '@/context/ThemeContext';
import { SUPPORTED_ENGINES } from '@/data/boards';
import { PALETTES, type ThemeMode } from '@/data/palettes';
import { type ViewId, viewHref } from '@/hooks/useActiveView';
import { type ReleaseInfo } from '@/hooks/useLatestRelease';
import { BrandWordmark, SPECTRUM_COLORS } from '@/components/ui/brand-wordmark';
import { FluidPillButton } from '@/components/ui/fluid-pill-button';
import { SketchArrow } from '@/components/ui/sketch-arrow';

type DockMode = 'overview' | 'palette' | 'darkness' | 'grid' | 'engines';

const MODE_SEQUENCE: ThemeMode[] = ['night', 'midnight', 'day'];

const SILK_EASE: [number, number, number, number] = [0.22, 1, 0.36, 1];

const MODE_COLORS: Record<Exclude<DockMode, 'overview'>, string> = {
  palette: '#7193ed',
  darkness: '#ffc700',
  grid: '#e15e42',
  engines: '#15ad70',
};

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
  const [gridDensity, setGridDensity] = useState<2 | 3 | 4>(3);
  const [engineIdx, setEngineIdx] = useState(0);

  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      const target = e.target as HTMLElement | null;
      if (
        target &&
        (target.tagName === 'INPUT' ||
          target.tagName === 'TEXTAREA' ||
          target.isContentEditable)
      ) {
        return;
      }
      if (e.key === '1') handleDockClick('palette');
      if (e.key === '2') handleDockClick('darkness');
      if (e.key === '3') handleDockClick('grid');
      if (e.key === '4') handleDockClick('engines');
      if (e.key === 'Escape' && dockMode !== 'overview') {
        setDockMode('overview');
      }
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  });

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

  const activeEngine = SUPPORTED_ENGINES[engineIdx];
  const isActive = dockMode !== 'overview';
  const activeColor = isActive ? MODE_COLORS[dockMode] : '#7193ed';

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
        : SPECTRUM_COLORS;

  const readoutText =
    dockMode === 'palette'
      ? `palette: ${tokens.palette.label.toLowerCase()}; accent: ${tokens.accent};`
      : dockMode === 'darkness'
        ? `mode: ${mode}; surface: ${tokens.background};`
        : dockMode === 'grid'
          ? `grid-columns: ${gridDensity}; gap: ${gridDensity === 2 ? '16px' : gridDensity === 3 ? '10px' : '6px'};`
          : dockMode === 'engines'
            ? `parser: ${activeEngine.name.toLowerCase()}; scan: auto;`
            : `release: ${release.tagName}; abi: arm64-v8a;`;

  const dockIcons = {
    palette: ColorFilter,
    darkness: HalfMoon,
    grid: LayoutLeft,
    engines: Server,
  };

  return (
    <section
      id="top"
      className="relative flex min-h-0 flex-1 flex-col justify-between px-4 py-4 sm:px-6 sm:py-8"
    >
      <div className="mx-auto flex w-full max-w-[84rem] flex-1 flex-col items-center justify-center text-center">
        <div className="mb-3 flex min-h-7 items-center justify-center overflow-hidden sm:mb-4">
          <AnimatePresence mode="wait">
            {dockMode === 'grid' ? (
              <motion.div
                key="grid-meter"
                initial={{ opacity: 0, y: 6 }}
                animate={{ opacity: 1, y: 0 }}
                exit={{ opacity: 0, y: -6 }}
                transition={{ duration: 0.24, ease: SILK_EASE }}
                className="flex items-center gap-2"
              >
                {[1, 2, 3].map((n, idx) => (
                  <div key={n} className="flex items-center gap-2">
                    <span className="h-5 w-8 rounded border border-[var(--border)] bg-[var(--surface-highest)]" />
                    {idx < 2 && (
                      <motion.span
                        animate={{
                          paddingInline:
                            gridDensity === 2
                              ? 14
                              : gridDensity === 3
                                ? 8
                                : 4,
                        }}
                        transition={{ duration: 0.34, ease: SILK_EASE }}
                        className="hatch-band py-0.5 font-mono text-[11px] font-semibold text-[#e15e42]"
                      >
                        {gridDensity === 2
                          ? '16dp'
                          : gridDensity === 3
                            ? '10dp'
                            : '6dp'}
                      </motion.span>
                    )}
                  </div>
                ))}
              </motion.div>
            ) : (
              <motion.div
                key={readoutText}
                initial={{ opacity: 0, y: 6 }}
                animate={{ opacity: 1, y: 0 }}
                exit={{ opacity: 0, y: -6 }}
                transition={{ duration: 0.24, ease: SILK_EASE }}
                className="font-mono text-xs text-[var(--muted)]"
              >
                {readoutText}
              </motion.div>
            )}
          </AnimatePresence>
        </div>

        <motion.h1
          initial={{ opacity: 0, y: 14 }}
          animate={{ opacity: 1, y: 0 }}
          transition={{ duration: 0.34, ease: SILK_EASE }}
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
          transition={{ duration: 0.34, delay: 0.06, ease: SILK_EASE }}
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
            bgColor="#7193ed"
            hoverFillColor="#95b0f6"
            textColor="#121213"
            icon={<Download aria-hidden="true" className="h-4 w-4" />}
            iconHoverOffset={{ y: 2, scale: 1.1 }}
            label={`${t.hero.primaryCta} · ${release.tagName}`}
          />

          <FluidPillButton
            href={viewHref('screens')}
            onClick={(e) => {
              e.preventDefault();
              onNavigate('screens');
            }}
            bgColor="#f9c3d6"
            hoverFillColor="#fcdbe7"
            textColor="#121213"
            icon={<Expand aria-hidden="true" className="h-4 w-4" />}
            iconHoverOffset={{ scale: 1.16, rotate: 6 }}
            label={t.hero.secondaryCta}
          />
        </div>

        <div className="mt-5 hidden flex-wrap items-center justify-center gap-x-6 gap-y-2 font-mono text-xs text-[var(--muted)] sm:flex">
          <span>{t.hero.facts.android}</span>
          <span>{t.hero.facts.engines}</span>
          <span>{t.hero.facts.license}</span>
          <span>{t.hero.facts.privacy}</span>
        </div>
      </div>

      {/* Bottom interactive token dock + handwritten annotation */}
      <div className="mx-auto mt-3 flex w-full max-w-[84rem] shrink-0 flex-col items-center justify-center gap-3 sm:mt-6">
        <div className="flex flex-col items-center gap-3 md:flex-row md:items-center md:gap-5">
          <motion.div
            animate={{ color: activeColor }}
            transition={{ duration: 0.35, ease: SILK_EASE }}
            className="hidden items-center gap-2 lg:flex"
          >
            <span className="font-hand text-base leading-tight">
              {t.hero.dockNote}
            </span>
            <SketchArrow variant="up-right" className="h-9 w-12" />
          </motion.div>

          <div className="hidden shrink-0 items-center overflow-hidden rounded-xl bg-[var(--surface)] px-4 py-2.5 text-left font-mono text-xs text-[var(--text)] [[data-mode=midnight]_&]:bg-[#141416] sm:block sm:w-[310px]">
            <div className="mb-1.5 flex items-center gap-1.5">
              <span className="h-2 w-2 rounded-full bg-[#e15e42]" />
              <span className="h-2 w-2 rounded-full bg-[#ffc700]" />
              <span className="h-2 w-2 rounded-full bg-[#15ad70]" />
            </div>
            <div className="min-h-4 overflow-hidden whitespace-nowrap">
              <AnimatePresence mode="wait">
                <motion.code
                  key={readoutText}
                  initial={{ opacity: 0, y: 6 }}
                  animate={{ opacity: 1, y: 0 }}
                  exit={{ opacity: 0, y: -6 }}
                  transition={{ duration: 0.24, ease: SILK_EASE }}
                  className="inline-block truncate"
                >
                  {readoutText}
                </motion.code>
              </AnimatePresence>
            </div>
          </div>

          <div
            role="toolbar"
            aria-label={t.hero.dockNote}
            className="inline-flex items-center justify-center rounded-full bg-[var(--surface)] p-1.5 [[data-mode=midnight]_&]:bg-[#141416]"
          >
            <motion.div
              animate={{
                width: isActive ? 40 : 0,
                opacity: isActive ? 1 : 0,
                marginRight: isActive ? 4 : 0,
              }}
              transition={{ duration: 0.36, ease: SILK_EASE }}
              className="overflow-hidden"
            >
              <motion.button
                type="button"
                tabIndex={isActive ? 0 : -1}
                aria-hidden={!isActive}
                whileHover={{ scale: 1.12, rotate: 90 }}
                whileTap={{ scale: 0.9 }}
                transition={{ duration: 0.28, ease: SILK_EASE }}
                onClick={() => setDockMode('overview')}
                aria-label={t.hero.dockClose}
                className="inline-flex h-10 w-10 items-center justify-center rounded-full bg-[var(--surface-highest)] text-[var(--text)]"
              >
                <Xmark aria-hidden="true" className="h-4 w-4" />
              </motion.button>
            </motion.div>

            <div className="inline-flex items-center gap-1">
              {t.hero.dockModes.map((item) => {
                const Icon = dockIcons[item.id];
                const active = dockMode === item.id;
                const isHovered = hoveredDockId === item.id;
                const pillColor = MODE_COLORS[item.id];
                return (
                  <div key={item.id} className="relative flex items-center">
                    <AnimatePresence>
                      {isHovered && !active && (
                        <motion.span
                          initial={{ opacity: 0, y: 6, scale: 0.92 }}
                          animate={{ opacity: 1, y: 0, scale: 1 }}
                          exit={{ opacity: 0, y: 4, scale: 0.94 }}
                          transition={{ duration: 0.22, ease: SILK_EASE }}
                          className="pointer-events-none absolute -top-9 left-1/2 -translate-x-1/2 whitespace-nowrap rounded-full bg-[var(--surface-highest)] px-2.5 py-1 text-[10px] font-bold tracking-wider"
                          style={{ color: pillColor }}
                        >
                          {item.label}
                        </motion.span>
                      )}
                    </AnimatePresence>

                    <motion.button
                      type="button"
                      title={item.hint}
                      aria-pressed={active}
                      onMouseEnter={() => setHoveredDockId(item.id)}
                      onMouseLeave={() => setHoveredDockId(null)}
                      onFocus={() => setHoveredDockId(item.id)}
                      onBlur={() => setHoveredDockId(null)}
                      whileTap={{ scale: 0.94 }}
                      animate={{
                        y: isHovered && !active ? -2 : 0,
                        backgroundColor: active
                          ? pillColor
                          : isHovered
                            ? `${pillColor}2B`
                            : 'rgba(0,0,0,0)',
                        color: active ? '#121213' : pillColor,
                        paddingLeft: active ? 16 : 10,
                        paddingRight: active ? 18 : 10,
                      }}
                      transition={{ duration: 0.34, ease: SILK_EASE }}
                      onClick={() => handleDockClick(item.id)}
                      className="inline-flex h-10 min-w-10 items-center justify-center rounded-full text-xs font-bold tracking-wider"
                    >
                      <motion.span
                        animate={{
                          y: isHovered && !active ? -1.5 : 0,
                          scale: isHovered && !active ? 1.24 : active ? 1.06 : 1,
                          rotate: isHovered && !active ? -10 : 0,
                        }}
                        transition={{ duration: 0.28, ease: SILK_EASE }}
                        className="inline-flex shrink-0"
                      >
                        <Icon aria-hidden="true" className="h-4 w-4" />
                      </motion.span>
                      <motion.span
                        animate={{
                          width: active ? 'auto' : 0,
                          opacity: active ? 1 : 0,
                          marginLeft: active ? 8 : 0,
                        }}
                        transition={{ duration: 0.38, ease: SILK_EASE }}
                        className="inline-block overflow-hidden whitespace-nowrap"
                      >
                        {item.label}
                      </motion.span>
                    </motion.button>
                  </div>
                );
              })}
            </div>
          </div>
        </div>
      </div>
    </section>
  );
}
