import { useEffect, useState } from 'react';
import * as DialogPrimitive from '@radix-ui/react-dialog';
import {
  ArrowUpRight,
  Github,
  HalfMoon,
  Menu,
  MoonSat,
  SunLight,
  Xmark,
} from 'iconoir-react';
import { AnimatePresence, motion } from 'motion/react';
import { useLocale } from '@/context/LocaleContext';
import { useTheme } from '@/context/ThemeContext';
import { type ThemeMode } from '@/data/palettes';
import { type ViewId, viewHref } from '@/hooks/useActiveView';
import { BrandWordmark } from '@/components/ui/brand-wordmark';
import { LiquidGlassSurface } from '@/components/ui/liquid-glass-surface';
import { cn } from '@/lib/utils';

const SILK_EASE: [number, number, number, number] = [0.22, 1, 0.36, 1];
const MODE_ORDER: ThemeMode[] = ['night', 'midnight', 'day'];
const MOBILE_MODE_OPTIONS: { id: ThemeMode; Icon: typeof SunLight }[] = [
  { id: 'night', Icon: HalfMoon },
  { id: 'midnight', Icon: MoonSat },
  { id: 'day', Icon: SunLight },
];

interface NavItem {
  view: Exclude<ViewId, 'home'>;
  label: string;
  count: string;
  color: string;
}

const CHAR_SPRING = {
  type: 'spring' as const,
  stiffness: 300,
  damping: 21,
  mass: 0.75,
};

const UTILITY_SPRING = {
  type: 'spring' as const,
  stiffness: 340,
  damping: 17,
};

function NavTextLink({
  link,
  active,
  onSelect,
}: {
  link: NavItem;
  active: boolean;
  onSelect: (view: ViewId) => void;
}) {
  const [hovered, setHovered] = useState(false);
  const chars = Array.from(link.label);
  const lifted = hovered || active;

  return (
    <a
      href={viewHref(link.view)}
      aria-current={active ? 'page' : undefined}
      onClick={(e) => {
        e.preventDefault();
        onSelect(link.view);
      }}
      onMouseEnter={() => setHovered(true)}
      onMouseLeave={() => setHovered(false)}
      onFocus={() => setHovered(true)}
      onBlur={() => setHovered(false)}
      className="inline-flex min-h-10 items-baseline gap-0.5 rounded-lg px-3 py-1.5 text-[0.9375rem] font-medium text-[var(--text)]"
    >
      <span className="inline-flex overflow-hidden py-0.5 leading-[1.25]">
        {chars.map((char, idx) => (
          <span key={`${char}-${idx}`} className="relative inline-block">
            <motion.span
              animate={{
                y: lifted ? '-120%' : '0%',
                opacity: lifted ? 0 : 1,
              }}
              transition={{ ...CHAR_SPRING, delay: idx * 0.022 }}
              className="inline-block will-change-transform"
            >
              {char}
            </motion.span>
            <motion.span
              aria-hidden="true"
              animate={{
                y: lifted ? '0%' : '120%',
                opacity: lifted ? 1 : 0,
              }}
              transition={{ ...CHAR_SPRING, delay: idx * 0.022 }}
              className="absolute inset-0 inline-block font-semibold will-change-transform"
              style={{ color: link.color }}
            >
              {char}
            </motion.span>
          </span>
        ))}
      </span>
      <motion.sup
        animate={{
          y: lifted ? -5 : 1,
          scale: lifted ? 1.35 : 1,
          opacity: lifted ? 1 : 0.45,
        }}
        transition={{
          type: 'spring',
          stiffness: 320,
          damping: 18,
          delay: chars.length * 0.015,
        }}
        className="inline-block font-mono text-[10px] font-semibold will-change-transform"
        style={{ color: link.color }}
      >
        {link.count}
      </motion.sup>
    </a>
  );
}

interface NavbarProps {
  releaseTag: string;
  activeView: ViewId;
  onNavigate: (view: ViewId) => void;
}

export function Navbar({ releaseTag, activeView, onNavigate }: NavbarProps) {
  const { locale, setLocale, t } = useLocale();
  const { mode, setMode } = useTheme();
  const [menuOpen, setMenuOpen] = useState(false);
  const [brandHovered, setBrandHovered] = useState(false);
  const [modeHovered, setModeHovered] = useState(false);
  const [scrolled, setScrolled] = useState(false);

  useEffect(() => {
    const onScroll = () => setScrolled(window.scrollY > 12);
    onScroll();
    window.addEventListener('scroll', onScroll, { passive: true });
    return () => window.removeEventListener('scroll', onScroll);
  }, []);

  const cycleMode = () => {
    const idx = MODE_ORDER.indexOf(mode);
    const next = MODE_ORDER[(idx + 1) % MODE_ORDER.length];
    setMode(next);
  };

  const ModeIcon =
    mode === 'day' ? SunLight : mode === 'night' ? HalfMoon : MoonSat;

  const navLinks: NavItem[] = [
    { view: 'screens', label: t.nav.showcase, count: '4', color: '#bf9ff1' },
    { view: 'features', label: t.nav.features, count: '6', color: '#7193ed' },
    { view: 'themes', label: t.nav.themes, count: '10', color: '#ffc700' },
    { view: 'boards', label: t.nav.boards, count: '10', color: '#15ad70' },
    { view: 'install', label: t.nav.install, count: '4', color: '#e15e42' },
    { view: 'faq', label: t.nav.faq, count: '8', color: '#f9c3d6' },
  ];

  const showGlass = activeView !== 'home' && scrolled;

  const navContent = (
    <nav
      aria-label="Primary navigation"
      className="flex h-14 items-center justify-between gap-2 px-3 sm:h-16 sm:px-6 lg:grid lg:grid-cols-[1fr_auto_1fr]"
    >
      <div className="flex items-center gap-4 lg:justify-self-start">
        <a
          href={viewHref('home')}
          aria-current={activeView === 'home' ? 'page' : undefined}
          onClick={(e) => {
            e.preventDefault();
            onNavigate('home');
          }}
          onMouseEnter={() => setBrandHovered(true)}
          onMouseLeave={() => setBrandHovered(false)}
          onFocus={() => setBrandHovered(true)}
          onBlur={() => setBrandHovered(false)}
          className="inline-flex min-h-11 items-center gap-2.5 rounded-xl pr-1"
        >
          <motion.img
            src="/images/logo.png"
            alt=""
            width={26}
            height={31}
            animate={{
              rotate: brandHovered ? -16 : 0,
              y: brandHovered ? -2 : 0,
              scale: brandHovered ? 1.14 : 1,
            }}
            transition={{ type: 'spring', stiffness: 320, damping: 16 }}
            className="h-6 w-auto object-contain will-change-transform"
          />
          <BrandWordmark
            size="nav"
            interactive={true}
            restMonochrome={true}
            groupHovered={brandHovered}
          />
        </a>

        <div className="hidden items-center gap-3 font-mono text-[11px] uppercase tracking-wider text-[var(--muted)] md:flex">
          <span>
            REL <strong className="text-[var(--text)]">{releaseTag}</strong>
          </span>
          <span>
            API <strong className="text-[var(--text)]">24+</strong>
          </span>
        </div>
      </div>

      <div className="hidden items-center gap-1 lg:flex lg:justify-self-center">
        {navLinks.map((link) => (
          <NavTextLink
            key={link.view}
            link={link}
            active={activeView === link.view}
            onSelect={onNavigate}
          />
        ))}
      </div>

      <div className="flex items-center gap-1.5 sm:gap-2 lg:justify-self-end">
        <motion.button
          type="button"
          onClick={() => setLocale(locale === 'en' ? 'id' : 'en')}
          whileHover={{ y: -3, scale: 1.08 }}
          whileTap={{ scale: 0.94 }}
          transition={UTILITY_SPRING}
          aria-label={
            locale === 'en'
              ? 'Switch language to Indonesian'
              : 'Ganti bahasa ke Inggris'
          }
          className="inline-flex min-h-10 min-w-10 cursor-pointer items-center justify-center rounded-xl px-2 font-mono text-xs font-semibold tracking-wide text-[var(--text)] transition-colors hover:text-[var(--accent-text)]"
        >
          <span
            className={cn(
              locale === 'en' ? 'text-[var(--accent-text)]' : 'text-[var(--muted)]',
            )}
          >
            EN
          </span>
          <span className="mx-1 text-[var(--line)]">/</span>
          <span
            className={cn(
              locale === 'id' ? 'text-[var(--accent-text)]' : 'text-[var(--muted)]',
            )}
          >
            ID
          </span>
        </motion.button>

        <motion.button
          type="button"
          onClick={cycleMode}
          onMouseEnter={() => setModeHovered(true)}
          onMouseLeave={() => setModeHovered(false)}
          whileHover={{ y: -3, scale: 1.08 }}
          whileTap={{ scale: 0.94 }}
          transition={UTILITY_SPRING}
          aria-label={`${t.nav.modeLabel}: ${t.nav.modes[mode]}`}
          title={`${t.nav.modeLabel}: ${t.nav.modes[mode]}`}
          className="inline-flex min-h-11 items-center gap-1.5 rounded-xl px-2 text-xs font-medium text-[var(--muted)] transition-colors hover:text-[var(--text)]"
        >
          <motion.span
            animate={{ rotate: modeHovered ? 25 : 0 }}
            transition={UTILITY_SPRING}
            className="inline-flex"
          >
            <ModeIcon aria-hidden="true" className="h-4 w-4" />
          </motion.span>
          <span className="hidden sm:inline">{t.nav.modes[mode]}</span>
        </motion.button>

        <motion.a
          href="https://github.com/azrim/boorusphere"
          target="_blank"
          rel="noopener noreferrer"
          whileHover={{ y: -3, scale: 1.08 }}
          whileTap={{ scale: 0.94 }}
          transition={UTILITY_SPRING}
          aria-label={t.nav.github}
          className="hidden h-11 w-11 items-center justify-center rounded-xl text-[var(--muted)] transition-colors hover:text-[var(--text)] sm:inline-flex"
        >
          <Github aria-hidden="true" className="h-5 w-5" />
        </motion.a>

        <DialogPrimitive.Root open={menuOpen} onOpenChange={setMenuOpen}>
          <DialogPrimitive.Trigger asChild>
            <motion.button
              type="button"
              whileHover={{ scale: 1.05 }}
              whileTap={{ scale: 0.94 }}
              transition={UTILITY_SPRING}
              aria-label={t.nav.menuOpen}
              className="inline-flex h-10 w-10 cursor-pointer items-center justify-center rounded-full bg-[var(--surface-low)] text-[var(--text)] transition-colors hover:bg-[var(--surface-high)] lg:hidden [[data-mode=midnight]_&]:bg-[#141416]"
            >
              <Menu aria-hidden="true" className="h-5 w-5" />
            </motion.button>
          </DialogPrimitive.Trigger>

          <AnimatePresence>
            {menuOpen && (
              <DialogPrimitive.Portal forceMount>
                <DialogPrimitive.Overlay asChild forceMount>
                  <motion.div
                    initial={{ opacity: 0 }}
                    animate={{ opacity: 1 }}
                    exit={{ opacity: 0 }}
                    transition={{ duration: 0.2, ease: SILK_EASE }}
                    className="fixed inset-0 z-50 bg-black/60 backdrop-blur-sm"
                  />
                </DialogPrimitive.Overlay>

                <DialogPrimitive.Content asChild forceMount>
                  <motion.div
                    initial={{ opacity: 0, y: -16, scale: 0.96 }}
                    animate={{ opacity: 1, y: 0, scale: 1 }}
                    exit={{
                      opacity: 0,
                      y: -12,
                      scale: 0.97,
                      transition: { duration: 0.16, ease: SILK_EASE },
                    }}
                    transition={{
                      type: 'spring',
                      stiffness: 340,
                      damping: 26,
                      mass: 0.85,
                    }}
                    className="fixed inset-x-3 top-3 z-50 max-h-[calc(100dvh-1.5rem)] overflow-y-auto rounded-[28px] bg-[var(--surface)] p-4 shadow-2xl focus-visible:outline-none [[data-mode=midnight]_&]:bg-[#0e0e10] [[data-mode=midnight]_&]:ring-1 [[data-mode=midnight]_&]:ring-white/10"
                  >
                    <DialogPrimitive.Title className="sr-only">
                      Boorusphere
                    </DialogPrimitive.Title>
                    <DialogPrimitive.Description className="sr-only">
                      {t.nav.menuOpen}
                    </DialogPrimitive.Description>

                    {/* Sheet header */}
                    <div className="flex items-center justify-between gap-2">
                      <div className="flex items-center gap-2.5">
                        <a
                          href={viewHref('home')}
                          onClick={(e) => {
                            e.preventDefault();
                            setMenuOpen(false);
                            onNavigate('home');
                          }}
                          className="inline-flex min-h-10 items-center gap-2 rounded-xl pr-1"
                        >
                          <img
                            src="/images/logo.png"
                            alt=""
                            width={24}
                            height={29}
                            className="h-5 w-auto object-contain"
                          />
                          <BrandWordmark size="nav" interactive={false} />
                        </a>
                        <span className="rounded-full bg-[var(--surface-low)] px-2.5 py-0.5 font-mono text-[10px] font-semibold text-[var(--muted)] [[data-mode=midnight]_&]:bg-[#141416]">
                          {releaseTag}
                        </span>
                      </div>

                      <DialogPrimitive.Close asChild>
                        <motion.button
                          type="button"
                          whileHover={{ scale: 1.08, rotate: 90 }}
                          whileTap={{ scale: 0.92 }}
                          transition={{ duration: 0.2, ease: SILK_EASE }}
                          aria-label={t.nav.menuClose}
                          className="inline-flex h-10 w-10 shrink-0 cursor-pointer items-center justify-center rounded-full bg-[var(--surface-low)] text-[var(--text)] transition-colors hover:bg-[var(--surface-high)] [[data-mode=midnight]_&]:bg-[#141416]"
                        >
                          <Xmark aria-hidden="true" className="h-5 w-5" />
                        </motion.button>
                      </DialogPrimitive.Close>
                    </div>

                    {/* High-contrast 6 navigation rows */}
                    <div className="mt-3 space-y-1.5">
                      {navLinks.map((link, idx) => {
                        const active = activeView === link.view;
                        return (
                          <motion.a
                            key={link.view}
                            href={viewHref(link.view)}
                            aria-current={active ? 'page' : undefined}
                            initial={{ opacity: 0, y: 10 }}
                            animate={{ opacity: 1, y: 0 }}
                            transition={{
                              duration: 0.24,
                              delay: 0.04 + idx * 0.03,
                              ease: SILK_EASE,
                            }}
                            onClick={(e) => {
                              e.preventDefault();
                              setMenuOpen(false);
                              onNavigate(link.view);
                            }}
                            className={cn(
                              'flex min-h-11 cursor-pointer items-center justify-between rounded-2xl px-3.5 py-2 transition-colors',
                              active
                                ? 'bg-[var(--surface-high)] ring-1 ring-[var(--accent)]/50 [[data-mode=midnight]_&]:bg-[#1c1c20]'
                                : 'bg-[var(--surface-low)] hover:bg-[var(--surface-high)] [[data-mode=midnight]_&]:bg-[#141416]',
                            )}
                          >
                            <span className="flex items-center gap-3">
                              <span
                                aria-hidden="true"
                                className="h-2.5 w-2.5 shrink-0 rounded-full"
                                style={{ backgroundColor: link.color }}
                              />
                              <span className="font-display text-lg font-bold tracking-tight text-[var(--text)]">
                                {link.label}
                              </span>
                            </span>

                            <span className="flex items-center gap-2 font-mono text-xs font-semibold text-[var(--muted)]">
                              <span>{link.count}</span>
                              <ArrowUpRight aria-hidden="true" className="h-4 w-4" />
                            </span>
                          </motion.a>
                        );
                      })}
                    </div>

                    {/* Quick controls: mode selector + locale + GitHub */}
                    <div className="mt-3 flex flex-col gap-2 border-t border-[var(--border)] pt-3">
                      <div className="grid grid-cols-3 gap-1.5 rounded-full bg-[var(--bg)] p-1 [[data-mode=midnight]_&]:bg-black">
                        {MOBILE_MODE_OPTIONS.map(({ id, Icon }) => {
                          const active = mode === id;
                          return (
                            <button
                              key={id}
                              type="button"
                              aria-pressed={active}
                              onClick={() => setMode(id)}
                              className={cn(
                                'inline-flex min-h-9 cursor-pointer items-center justify-center gap-1.5 rounded-full text-xs font-semibold transition-colors',
                                active
                                  ? 'bg-[var(--text)] text-[var(--bg)] shadow-sm'
                                  : 'text-[var(--muted)] hover:text-[var(--text)]',
                              )}
                            >
                              <Icon aria-hidden="true" className="h-3.5 w-3.5" />
                              <span>{t.nav.modes[id]}</span>
                            </button>
                          );
                        })}
                      </div>

                      <div className="grid grid-cols-2 gap-2">
                        <button
                          type="button"
                          onClick={() => setLocale(locale === 'en' ? 'id' : 'en')}
                          className="inline-flex min-h-10 cursor-pointer items-center justify-center gap-1.5 rounded-full bg-[var(--surface-low)] px-3 font-mono text-xs font-semibold text-[var(--text)] transition-colors hover:bg-[var(--surface-high)] [[data-mode=midnight]_&]:bg-[#141416]"
                        >
                          <span
                            className={
                              locale === 'en'
                                ? 'text-[var(--accent-text)]'
                                : 'text-[var(--muted)]'
                            }
                          >
                            EN
                          </span>
                          <span className="text-[var(--line)]">/</span>
                          <span
                            className={
                              locale === 'id'
                                ? 'text-[var(--accent-text)]'
                                : 'text-[var(--muted)]'
                            }
                          >
                            ID
                          </span>
                        </button>

                        <a
                          href="https://github.com/azrim/boorusphere"
                          target="_blank"
                          rel="noopener noreferrer"
                          className="inline-flex min-h-10 items-center justify-center gap-1.5 rounded-full bg-[var(--surface-low)] px-3 text-xs font-semibold text-[var(--text)] transition-colors hover:bg-[var(--surface-high)] [[data-mode=midnight]_&]:bg-[#141416]"
                        >
                          <Github aria-hidden="true" className="h-4 w-4" />
                          <span>{t.nav.github}</span>
                          <ArrowUpRight aria-hidden="true" className="h-3.5 w-3.5 text-[var(--muted)]" />
                        </a>
                      </div>
                    </div>
                  </motion.div>
                </DialogPrimitive.Content>
              </DialogPrimitive.Portal>
            )}
          </AnimatePresence>
        </DialogPrimitive.Root>
      </div>
    </nav>
  );

  return (
    <header className="sticky top-0 z-40 shrink-0 px-3 pt-3 sm:px-6">
      <div className="mx-auto max-w-[84rem]">
        {showGlass ? (
          <LiquidGlassSurface radius={18} borderless className="w-full">
            {navContent}
          </LiquidGlassSurface>
        ) : (
          <div className="w-full rounded-[18px] transition-colors">
            {navContent}
          </div>
        )}
      </div>
    </header>
  );
}
