import { useEffect, useRef, useState } from 'react';
import { Check, Copy, Github } from 'iconoir-react';
import { AnimatePresence, motion } from 'motion/react';
import { useLocale } from '@/context/LocaleContext';
import { type ViewId, viewHref } from '@/hooks/useActiveView';
import { BrandWordmark } from '@/components/ui/brand-wordmark';
import { cn } from '@/lib/utils';

const SILK_EASE: [number, number, number, number] = [0.22, 1, 0.36, 1];

interface FooterProps {
  onNavigate: (view: ViewId) => void;
}

export function Footer({ onNavigate }: FooterProps) {
  const { t } = useLocale();
  const [copied, setCopied] = useState(false);
  const resetTimerRef = useRef<number | null>(null);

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
            <a
              href={viewHref('install')}
              onClick={(e) => {
                e.preventDefault();
                onNavigate('install');
              }}
              className="whitespace-nowrap font-display text-xl font-extrabold tracking-tight text-[var(--text)] transition-colors hover:text-route-screens sm:text-3xl"
            >
              boorusphere.cv
            </a>
            <button
              type="button"
              onClick={handleCopyDomain}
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
                    transition={{ duration: 0.14, ease: SILK_EASE }}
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
                    transition={{ duration: 0.14, ease: SILK_EASE }}
                    className="inline-flex"
                  >
                    <Copy aria-hidden="true" className="h-4 w-4" />
                  </motion.span>
                )}
              </AnimatePresence>
            </button>
          </div>

          <div
            role="status"
            aria-live="polite"
            className="mt-1.5 flex h-5 items-center justify-center"
          >
            <AnimatePresence mode="wait">
              {copied && (
                <motion.span
                  key="copied-feedback"
                  initial={{ opacity: 0, y: 4 }}
                  animate={{ opacity: 1, y: 0 }}
                  exit={{ opacity: 0, y: -3 }}
                  transition={{ duration: 0.16, ease: SILK_EASE }}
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
              <a
                key={link.href}
                href={link.href}
                target="_blank"
                rel="noopener noreferrer"
                className="inline-flex min-h-11 items-center transition-colors hover:text-[var(--text)]"
              >
                {link.label}
              </a>
            ))}
          </nav>

          <div className="mt-5 flex items-center justify-center">
            <a
              href="https://github.com/azrim/boorusphere"
              target="_blank"
              rel="noopener noreferrer"
              aria-label="GitHub"
              className="inline-flex h-11 w-11 items-center justify-center rounded-full text-[var(--muted)] transition-colors hover:bg-[var(--surface)] hover:text-[var(--text)]"
            >
              <Github aria-hidden="true" className="h-5 w-5" />
            </a>
          </div>

          <p className="mx-auto mt-6 max-w-xl text-xs leading-relaxed text-[var(--muted)]">
            {t.footer.license} {t.footer.disclaimer}
          </p>
        </div>

        {/* Giant bottom-cropped multicolored wordmark */}
        <div className="mt-10 overflow-hidden px-3 sm:mt-14 sm:px-6">
          <div className="translate-y-[18%]">
            <BrandWordmark size="footer" />
          </div>
        </div>
      </div>
    </footer>
  );
}
