import { useEffect, useRef, useState } from 'react';
import { Check, Copy, Github } from 'iconoir-react';
import { AnimatePresence, motion } from 'motion/react';
import { useLocale } from '@/context/LocaleContext';
import { type ViewId, viewHref } from '@/hooks/useActiveView';
import { SPRING_FLUID, SPRING_TACTILE, useMagnetic } from '@/lib/motion';
import { BrandWordmark } from '@/components/ui/brand-wordmark';
import { cn } from '@/lib/utils';

interface FooterProps {
  onNavigate: (view: ViewId) => void;
}

export function Footer({ onNavigate }: FooterProps) {
  const { t } = useLocale();
  const [copied, setCopied] = useState(false);
  const resetTimerRef = useRef<number | null>(null);
  const copyMagnetic = useMagnetic(5, 3);
  const githubMagnetic = useMagnetic(5, 3);

  useEffect(() => {
    return () => {
      if (resetTimerRef.current !== null) {
        window.clearTimeout(resetTimerRef.current);
      }
    };
  }, []);

  const handleCopyDomain = async () => {
    try {
      await navigator.clipboard.writeText('https://boorusphere.cv');
      setCopied(true);
      if (resetTimerRef.current !== null) {
        window.clearTimeout(resetTimerRef.current);
      }
      resetTimerRef.current = window.setTimeout(() => {
        setCopied(false);
        resetTimerRef.current = null;
      }, 2000);
    } catch {
      // Clipboard API unavailable in restricted contexts.
    }
  };

  const footerLinks = [
    {
      label: t.footer.links.github,
      href: 'https://github.com/azrim/boorusphere',
    },
    {
      label: t.footer.links.releases,
      href: 'https://github.com/azrim/boorusphere/releases',
    },
    {
      label: t.footer.links.changelog,
      href: 'https://github.com/azrim/boorusphere/blob/main/CHANGELOG.md',
    },
    {
      label: t.footer.links.issues,
      href: 'https://github.com/azrim/boorusphere/issues',
    },
    {
      label: t.footer.links.sponsors,
      href: 'https://github.com/sponsors/azrim',
    },
    {
      label: t.footer.links.license,
      href: 'https://github.com/azrim/boorusphere/blob/main/LICENSE.md',
    },
    {
      label: t.footer.links.translate,
      href: 'https://github.com/azrim/boorusphere/tree/main/i18n',
    },
  ];

  return (
    <footer className="px-4 pt-6 pb-8 sm:px-6 sm:pb-12">
      <div className="mx-auto max-w-[84rem] overflow-hidden rounded-[24px] border border-[var(--border)] bg-[var(--bg)] pt-12 sm:pt-16">
        <div className="px-6 text-center">
          <p className="text-sm text-[var(--muted)]">{t.footer.prompt}</p>

          <div className="mt-3 flex items-center justify-center gap-2.5">
            <motion.a
              href={viewHref('install')}
              onClick={(e) => {
                e.preventDefault();
                onNavigate('install');
              }}
              whileHover={{ y: -2 }}
              transition={SPRING_TACTILE}
              className="whitespace-nowrap font-display text-xl font-extrabold tracking-tight text-[var(--text)] transition-colors hover:text-route-screens sm:text-3xl"
            >
              boorusphere.cv
            </motion.a>
            <motion.button
              type="button"
              onClick={handleCopyDomain}
              onMouseMove={copyMagnetic.onMouseMove}
              onMouseLeave={copyMagnetic.onMouseLeave}
              style={{ x: copyMagnetic.x, y: copyMagnetic.y }}
              whileHover={{ scale: 1.06 }}
              whileTap={{ scale: 0.93 }}
              transition={SPRING_TACTILE}
              aria-label={copied ? t.footer.copiedLabel : t.footer.copyAction}
              title={copied ? t.footer.copiedLabel : t.footer.copyAction}
              className={cn(
                'inline-flex h-11 w-11 shrink-0 cursor-pointer items-center justify-center rounded-full border transition-colors focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-route-boards',
                copied
                  ? 'border-route-boards/45 bg-route-boards/15 text-route-boards'
                  : 'border-[var(--border)] text-[var(--muted)] hover:border-[var(--line)] hover:text-[var(--text)]',
              )}
            >
              <AnimatePresence mode="wait" initial={false}>
                {copied ? (
                  <motion.span
                    key="copied-icon"
                    initial={{ scale: 0.6, opacity: 0 }}
                    animate={{ scale: 1, opacity: 1 }}
                    exit={{ scale: 0.6, opacity: 0 }}
                    transition={SPRING_TACTILE}
                    className="inline-flex"
                  >
                    <Check aria-hidden="true" className="h-4 w-4" />
                  </motion.span>
                ) : (
                  <motion.span
                    key="copy-icon"
                    initial={{ scale: 0.6, opacity: 0 }}
                    animate={{ scale: 1, opacity: 1 }}
                    exit={{ scale: 0.6, opacity: 0 }}
                    transition={SPRING_TACTILE}
                    className="inline-flex"
                  >
                    <Copy aria-hidden="true" className="h-4 w-4" />
                  </motion.span>
                )}
              </AnimatePresence>
            </motion.button>
          </div>

          <div
            role="status"
            aria-live="polite"
            className="mt-1.5 flex h-5 items-center justify-center"
          >
            <AnimatePresence mode="wait" initial={false}>
              {copied && (
                <motion.span
                  key="copied-feedback"
                  initial={{ opacity: 0, y: 4 }}
                  animate={{ opacity: 1, y: 0 }}
                  exit={{ opacity: 0, y: -3 }}
                  transition={SPRING_FLUID}
                  className="font-mono text-xs font-semibold text-route-boards"
                >
                  {t.footer.copiedLabel}
                </motion.span>
              )}
            </AnimatePresence>
          </div>

          <nav
            aria-label="Footer links"
            className="mt-6 flex flex-wrap items-center justify-center gap-x-5 gap-y-2 text-sm text-[var(--muted)]"
          >
            {footerLinks.map((link) => (
              <motion.a
                key={link.href}
                href={link.href}
                target="_blank"
                rel="noopener noreferrer"
                whileHover={{ y: -2 }}
                transition={SPRING_TACTILE}
                className="inline-flex min-h-11 items-center transition-colors hover:text-[var(--text)]"
              >
                {link.label}
              </motion.a>
            ))}
          </nav>

          <div className="mt-5 flex items-center justify-center">
            <motion.a
              href="https://github.com/azrim/boorusphere"
              target="_blank"
              rel="noopener noreferrer"
              aria-label="GitHub"
              onMouseMove={githubMagnetic.onMouseMove}
              onMouseLeave={githubMagnetic.onMouseLeave}
              style={{ x: githubMagnetic.x, y: githubMagnetic.y }}
              whileHover={{ scale: 1.06 }}
              whileTap={{ scale: 0.93 }}
              transition={SPRING_TACTILE}
              className="inline-flex h-11 w-11 items-center justify-center rounded-full text-[var(--muted)] transition-colors hover:bg-[var(--surface)] hover:text-[var(--text)]"
            >
              <Github aria-hidden="true" className="h-5 w-5" />
            </motion.a>
          </div>

          <p className="mx-auto mt-6 max-w-xl text-xs leading-relaxed text-[var(--muted)]">
            {t.footer.license} {t.footer.disclaimer}
          </p>
        </div>

        {/* Giant bottom-cropped multicolored interactive wordmark */}
        <div className="mt-10 overflow-hidden px-3 sm:mt-14 sm:px-6">
          <div className="translate-y-[18%]">
            <BrandWordmark size="footer" interactive={true} />
          </div>
        </div>
      </div>
    </footer>
  );
}
