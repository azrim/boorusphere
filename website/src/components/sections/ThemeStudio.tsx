import { useState } from 'react';
import * as DialogPrimitive from '@radix-ui/react-dialog';
import {
  Check,
  Expand,
  HalfMoon,
  MoonSat,
  Palette,
  SunLight,
  Xmark,
} from 'iconoir-react';
import { AnimatePresence, motion } from 'motion/react';
import { useLocale } from '@/context/LocaleContext';
import { useTheme } from '@/context/ThemeContext';
import { PALETTES, type PaletteId, type ThemeMode } from '@/data/palettes';
import { getThemeScreenshotSrc } from '@/data/themeScreenshots';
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

const MODES: { id: ThemeMode; Icon: typeof SunLight }[] = [
  { id: 'night', Icon: HalfMoon },
  { id: 'midnight', Icon: MoonSat },
  { id: 'day', Icon: SunLight },
];

export function ThemeStudio() {
  const { t } = useLocale();
  const { mode, setMode, palette, setPalette, tokens } = useTheme();
  const [lightboxOpen, setLightboxOpen] = useState(false);
  const [hoveredPalette, setHoveredPalette] = useState<PaletteId | null>(null);
  const phoneTilt = useTilt3D(8, 5);

  const screenshotSrc = getThemeScreenshotSrc(palette, mode);
  const screenshotAlt = `${tokens.palette.label} (${t.nav.modes[mode]})`;

  const tokenSwatches = [
    { label: 'bg', hex: tokens.background },
    { label: 'surface', hex: tokens.surfaceHigh },
    { label: 'accent', hex: tokens.accent },
    { label: 'text', hex: tokens.text },
  ];

  return (
    <section
      id="themes"
      className="pt-6 pb-12 sm:pt-8 sm:pb-16"
    >
      <div className="mx-auto w-full max-w-[84rem] px-4 sm:px-6">
        <div className="grid items-start gap-8 lg:grid-cols-12 lg:gap-10">
          {/* Left column: header, mode pills + live hex strip, 11 borderless palette pills */}
          <div className="min-w-0 lg:col-span-7">
            <div className="overflow-hidden">
              <motion.h2
                initial={{ y: '105%', opacity: 0 }}
                animate={{ y: '0%', opacity: 1 }}
                transition={SPRING_GENTLE}
                className="font-display text-[clamp(2rem,3.5vw,3.2rem)] font-extrabold leading-[1.05] tracking-tight text-route-themes will-change-transform"
              >
                {t.themes.heading}
              </motion.h2>
            </div>

            <motion.p
              initial={{ y: 10, opacity: 0 }}
              animate={{ y: 0, opacity: 1 }}
              transition={{ ...SPRING_GENTLE, delay: 0.05 }}
              className="mt-2.5 max-w-xl text-sm leading-relaxed text-[var(--muted)] sm:text-[15px]"
            >
              {t.themes.lead}
            </motion.p>

            {/* Darkness mode selector + inline live color token readout */}
            <div className="mt-5 flex flex-wrap items-end justify-between gap-4">
              <div>
                <div className="text-xs font-semibold text-[var(--muted)]">
                  {t.themes.modeHeading}
                </div>
                <div className="mt-2 inline-flex flex-wrap gap-2">
                  {MODES.map(({ id, Icon }, idx) => {
                    const active = mode === id;
                    return (
                      <motion.button
                        key={id}
                        type="button"
                        aria-pressed={active}
                        initial={{ opacity: 0, y: 8 }}
                        animate={{ opacity: 1, y: 0 }}
                        whileHover={{ y: -2, scale: 1.03 }}
                        whileTap={{ scale: 0.96 }}
                        transition={{
                          ...SPRING_TACTILE,
                          delay: 0.08 + idx * 0.03,
                        }}
                        onClick={() => setMode(id)}
                        className={cn(
                          'relative inline-flex min-h-11 cursor-pointer items-center gap-1.5 rounded-full px-4 text-xs font-semibold transition-colors sm:text-sm',
                          active
                            ? 'text-on-route-themes'
                            : 'bg-[var(--surface-low)] text-[var(--text)] hover:bg-[var(--surface-highest)] [[data-mode=midnight]_&]:bg-midnight-low',
                        )}
                      >
                        {active && (
                          <motion.span
                            layoutId="theme-mode-pill"
                            transition={SPRING_FLUID}
                            aria-hidden="true"
                            className="pointer-events-none absolute inset-0 rounded-full bg-route-themes shadow-sm"
                          />
                        )}
                        <Icon
                          aria-hidden="true"
                          className="relative z-10 h-3.5 w-3.5"
                        />
                        <span className="relative z-10">
                          {t.nav.modes[id]}
                        </span>
                      </motion.button>
                    );
                  })}
                </div>
              </div>

              <motion.div
                initial={{ opacity: 0, y: 8 }}
                animate={{ opacity: 1, y: 0 }}
                transition={{ ...SPRING_GENTLE, delay: 0.14 }}
                className="flex flex-wrap items-center gap-1.5"
              >
                {tokenSwatches.map((swatch) => (
                  <div
                    key={swatch.label}
                    className="inline-flex items-center gap-1.5 rounded-full bg-[var(--surface-low)] px-2.5 py-1 [[data-mode=midnight]_&]:bg-midnight-low"
                  >
                    <span
                      aria-hidden="true"
                      className="h-2.5 w-2.5 rounded-full ring-1 ring-white/15"
                      style={{ backgroundColor: swatch.hex }}
                    />
                    <span className="text-xs font-semibold text-[var(--muted)]">
                      {swatch.label}
                    </span>
                    <span className="font-mono text-xs tabular-nums text-[var(--text)]">
                      {swatch.hex}
                    </span>
                  </div>
                ))}
              </motion.div>
            </div>

            {/* 11 Curated Palettes - tight 4-column borderless pills */}
            <div className="mt-5">
              <div className="flex items-center gap-1.5 text-xs font-semibold text-[var(--muted)]">
                <Palette aria-hidden="true" className="h-3.5 w-3.5" />
                <span>{t.themes.paletteHeading}</span>
              </div>

              <div
                onMouseLeave={() => setHoveredPalette(null)}
                className="mt-2.5 grid grid-cols-2 gap-2 sm:grid-cols-3 lg:grid-cols-4"
              >
                {PALETTES.map((spec, idx) => {
                  const selected = palette === spec.id;
                  const isHovered = hoveredPalette === spec.id;
                  const sample =
                    mode === 'day' && spec.light ? spec.light : spec.dark;
                  const swatchBg =
                    mode === 'midnight'
                      ? 'var(--surface-midnight)'
                      : sample.background;

                  return (
                    <motion.button
                      key={spec.id}
                      type="button"
                      aria-pressed={selected}
                      initial={{ opacity: 0, y: 12, scale: 0.96 }}
                      animate={{ opacity: 1, y: 0, scale: 1 }}
                      whileHover={{ y: -2, scale: 1.025 }}
                      whileTap={{ scale: 0.97 }}
                      transition={{
                        ...SPRING_TACTILE,
                        delay: 0.12 + idx * 0.02,
                      }}
                      onMouseEnter={() => setHoveredPalette(spec.id)}
                      onFocus={() => setHoveredPalette(spec.id)}
                      onBlur={() => setHoveredPalette(null)}
                      onClick={() => setPalette(spec.id)}
                      className={cn(
                        'relative flex min-h-11 cursor-pointer items-center justify-between gap-1.5 rounded-full px-3 py-1.5 text-left transition-colors',
                        selected
                          ? 'bg-[var(--surface-high)] ring-2 ring-[var(--accent)] [[data-mode=midnight]_&]:bg-midnight-high'
                          : 'bg-[var(--surface-low)] [[data-mode=midnight]_&]:bg-midnight-low',
                      )}
                    >
                      {isHovered && !selected && (
                        <motion.span
                          layoutId="palette-hover-ring"
                          transition={SPRING_TACTILE}
                          aria-hidden="true"
                          className="pointer-events-none absolute inset-0 rounded-full bg-[var(--surface-high)] [[data-mode=midnight]_&]:bg-midnight-high"
                        />
                      )}

                      <div className="relative z-10 flex min-w-0 items-center gap-2">
                        <span
                          aria-hidden="true"
                          className="flex h-5 w-5 shrink-0 items-center justify-center rounded-full ring-1 ring-white/15"
                          style={{ backgroundColor: swatchBg }}
                        >
                          <span
                            className="h-2 w-2 rounded-full"
                            style={{ backgroundColor: sample.primary }}
                          />
                        </span>
                        <span className="truncate text-xs font-semibold text-[var(--text)] sm:text-[13px]">
                          {spec.label}
                        </span>
                      </div>

                      <AnimatePresence mode="wait">
                        {selected && (
                          <motion.span
                            initial={{ scale: 0, opacity: 0 }}
                            animate={{ scale: 1, opacity: 1 }}
                            exit={{ scale: 0, opacity: 0 }}
                            transition={SPRING_TACTILE}
                            className="relative z-10 inline-flex shrink-0"
                          >
                            <Check
                              aria-hidden="true"
                              className="h-3.5 w-3.5 text-[var(--accent-text)]"
                            />
                          </motion.span>
                        )}
                      </AnimatePresence>
                    </motion.button>
                  );
                })}
              </div>

              <div className="mt-3 min-h-[3.5rem]">
                <AnimatePresence mode="wait">
                  {tokens.isDarkOnlyFallback && (
                    <motion.p
                      key="dark-only-note"
                      initial={{ opacity: 0, y: 4 }}
                      animate={{ opacity: 1, y: 0 }}
                      exit={{ opacity: 0, y: -4 }}
                      transition={SPRING_FLUID}
                      className="rounded-2xl bg-[var(--surface-low)] px-3.5 py-2 text-xs text-[var(--muted)] [[data-mode=midnight]_&]:bg-midnight-low"
                    >
                      {t.themes.darkOnlyNote}
                    </motion.p>
                  )}

                  {tokens.isMidnight && (
                    <motion.p
                      key="midnight-note"
                      initial={{ opacity: 0, y: 4 }}
                      animate={{ opacity: 1, y: 0 }}
                      exit={{ opacity: 0, y: -4 }}
                      transition={SPRING_FLUID}
                      className="rounded-2xl bg-[var(--bg)] px-3.5 py-2 text-xs text-[var(--muted)] ring-1 ring-white/10"
                    >
                      {t.themes.midnightNote}
                    </motion.p>
                  )}
                </AnimatePresence>
              </div>
            </div>
          </div>

          {/* Right column: 3D-tilting floating Android phone frame */}
          <motion.div
            initial={{ opacity: 0, y: 28, scale: 0.94 }}
            animate={{ opacity: 1, y: 0, scale: 1 }}
            transition={{ ...SPRING_GENTLE, delay: 0.12 }}
            style={{ perspective: 1200 }}
            className="flex min-w-0 flex-col items-center justify-center lg:col-span-5"
          >
            <motion.button
              type="button"
              onClick={() => setLightboxOpen(true)}
              onMouseMove={phoneTilt.onMouseMove}
              onMouseLeave={phoneTilt.onMouseLeave}
              whileHover={{ y: -4, scale: 1.015 }}
              whileTap={{ scale: 0.98 }}
              transition={SPRING_GENTLE}
              style={{
                rotateX: phoneTilt.rotateX,
                rotateY: phoneTilt.rotateY,
                x: phoneTilt.x,
                y: phoneTilt.y,
                transformStyle: 'preserve-3d',
              }}
              aria-label={`${t.themes.previewExpandLabel}: ${screenshotAlt}`}
              className="group relative cursor-pointer rounded-[30px] bg-phone-bezel p-2 shadow-[var(--shadow-phone)] ring-1 ring-white/15 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--accent)] will-change-transform"
            >
              <div className="relative aspect-[9/16] h-[min(64svh,490px)] w-auto overflow-hidden rounded-[22px] bg-[var(--bg)]">
                <AnimatePresence mode="wait" initial={false}>
                  <motion.img
                    key={screenshotSrc}
                    src={screenshotSrc}
                    alt={screenshotAlt}
                    width={900}
                    height={1600}
                    initial={{ opacity: 0, y: 8, scale: 0.985 }}
                    animate={{ opacity: 1, y: 0, scale: 1 }}
                    exit={{ opacity: 0, y: -6, scale: 1.005 }}
                    transition={SPRING_FLUID}
                    className="h-full w-full object-cover will-change-transform"
                  />
                </AnimatePresence>
              </div>

              <span
                aria-hidden="true"
                className="absolute right-4 top-4 inline-flex h-8 w-8 items-center justify-center rounded-full bg-phone-bezel/90 text-media-ink opacity-80 ring-1 ring-white/15 transition-[transform,opacity] group-hover:scale-105 group-hover:opacity-100"
              >
                <Expand className="h-3.5 w-3.5" />
              </span>
            </motion.button>

            <div className="mt-3 flex flex-wrap items-center justify-center gap-2 text-xs">
              <span className="font-semibold text-[var(--muted)]">
                {t.themes.previewCapturedLabel}
              </span>
              <span className="font-semibold text-route-themes">
                {screenshotAlt}
              </span>
            </div>
          </motion.div>
        </div>
      </div>

      {/* Full-size theme screenshot lightbox (supports outside click & Escape) */}
      <DialogPrimitive.Root open={lightboxOpen} onOpenChange={setLightboxOpen}>
        <AnimatePresence>
          {lightboxOpen && (
            <DialogPrimitive.Portal forceMount>
              <DialogPrimitive.Overlay asChild forceMount>
                <motion.div
                  initial={{ opacity: 0 }}
                  animate={{ opacity: 1 }}
                  exit={{ opacity: 0 }}
                  transition={{ duration: 0.22, ease: SILK_EASE }}
                  className="fixed inset-0 z-50 bg-black/75 backdrop-blur-sm"
                />
              </DialogPrimitive.Overlay>

              <div className="pointer-events-none fixed inset-0 z-50 flex items-center justify-center p-4">
                <DialogPrimitive.Content asChild forceMount>
                  <motion.div
                    initial={{ opacity: 0, scale: 0.9, y: 24 }}
                    animate={{ opacity: 1, scale: 1, y: 0 }}
                    exit={{
                      opacity: 0,
                      scale: 0.93,
                      y: 16,
                      transition: { duration: 0.18, ease: SILK_EASE },
                    }}
                    transition={MODAL_SPRING}
                    className="pointer-events-auto relative max-h-[92vh] w-full max-w-md overflow-y-auto rounded-[24px] p-4 shadow-2xl surface-panel border-0 [[data-mode=midnight]_&]:border [[data-mode=midnight]_&]:border-[var(--border)] [[data-mode=midnight]_&]:shadow-none focus-visible:outline-none sm:p-6"
                  >
                    <div className="flex items-start justify-between gap-4 border-b border-[var(--border)] pb-3">
                      <div>
                        <DialogPrimitive.Title className="font-display text-xl font-extrabold text-[var(--text)]">
                          {tokens.palette.label}
                        </DialogPrimitive.Title>
                        <DialogPrimitive.Description className="mt-0.5 text-sm text-[var(--muted)]">
                          {t.nav.modes[mode]}, {t.themes.previewCapturedLabel}
                        </DialogPrimitive.Description>
                      </div>

                      <DialogPrimitive.Close asChild>
                        <motion.button
                          type="button"
                          whileHover={{ scale: 1.12, rotate: 90 }}
                          whileTap={{ scale: 0.9 }}
                          transition={SPRING_TACTILE}
                          aria-label={t.themes.previewCloseLightbox}
                          className="inline-flex h-11 w-11 shrink-0 cursor-pointer items-center justify-center rounded-xl text-[var(--text)] hover:bg-[var(--surface-high)]"
                        >
                          <Xmark aria-hidden="true" className="h-5 w-5" />
                        </motion.button>
                      </DialogPrimitive.Close>
                    </div>

                    <div className="mt-4 flex justify-center rounded-2xl bg-[var(--bg)] p-2">
                      <img
                        src={screenshotSrc}
                        alt={screenshotAlt}
                        width={900}
                        height={1600}
                        className="max-h-[70vh] w-auto rounded-xl object-contain"
                      />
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
