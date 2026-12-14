import { useState } from 'react';
import { NavArrowDown } from 'iconoir-react';
import { AnimatePresence, motion } from 'motion/react';
import { useLocale } from '@/context/LocaleContext';
import { SketchArrow } from '@/components/ui/sketch-arrow';
import { cn } from '@/lib/utils';

const SILK_EASE: [number, number, number, number] = [0.22, 1, 0.36, 1];

export function FaqSection() {
  const { t } = useLocale();
  const [openIndex, setOpenIndex] = useState<number | null>(null);

  const items = t.faq.items;
  const midpoint = Math.ceil(items.length / 2);
  const columns = [
    items.slice(0, midpoint).map((item, offset) => ({
      item,
      index: offset,
    })),
    items.slice(midpoint).map((item, offset) => ({
      item,
      index: midpoint + offset,
    })),
  ];

  const itemCountLabel = String(items.length).padStart(2, '0');

  return (
    <section
      id="faq"
      className="min-h-[calc(100svh-5rem)] pt-6 pb-10 sm:pt-8 sm:pb-12"
    >
      <div className="mx-auto w-full max-w-[84rem] px-4 sm:px-6">
        {/* Compact editorial header + question count pill */}
        <div className="flex flex-col gap-3 sm:flex-row sm:items-end sm:justify-between">
          <div>
            <motion.div
              initial={{ opacity: 0, x: -10 }}
              animate={{ opacity: 1, x: 0 }}
              transition={{ duration: 0.34, ease: SILK_EASE }}
              className="mb-1 inline-flex items-center gap-2 text-[#f9c3d6]"
            >
              <span className="font-hand text-lg leading-none sm:text-xl">
                {t.faq.handNote}
              </span>
              <SketchArrow
                variant="down-right"
                className="h-5 w-7 translate-y-0.5"
              />
            </motion.div>

            <div className="overflow-hidden">
              <motion.h2
                initial={{ y: '105%', opacity: 0 }}
                animate={{ y: '0%', opacity: 1 }}
                transition={{ duration: 0.44, ease: SILK_EASE }}
                className="font-display text-[clamp(2rem,3.4vw,3.1rem)] font-bold leading-[1.05] tracking-tight text-[#f9c3d6] will-change-transform"
              >
                {t.faq.heading}
              </motion.h2>
            </div>

            <motion.p
              initial={{ y: 10, opacity: 0 }}
              animate={{ y: 0, opacity: 1 }}
              transition={{ duration: 0.34, delay: 0.06, ease: SILK_EASE }}
              className="mt-1.5 max-w-xl text-sm leading-relaxed text-[var(--muted)] sm:text-[15px]"
            >
              {t.faq.lead}
            </motion.p>
          </div>

          <motion.span
            initial={{ opacity: 0, y: 10 }}
            animate={{ opacity: 1, y: 0 }}
            transition={{ duration: 0.34, delay: 0.08, ease: SILK_EASE }}
            className="inline-flex min-h-9 self-start rounded-full bg-[var(--surface-low)] px-3.5 py-2 font-mono text-xs font-semibold text-[#f9c3d6] sm:self-auto [[data-mode=midnight]_&]:bg-[#141416]"
          >
            {itemCountLabel} · FAQ
          </motion.span>
        </div>

        {/* Independent 2-column borderless accordion cards */}
        <div className="mt-6 grid items-start gap-2.5 md:grid-cols-2 md:gap-4">
          {columns.map((col, colIdx) => (
            <div key={colIdx} className="flex flex-col gap-2.5">
              {col.map(({ item, index }) => {
                const isOpen = openIndex === index;
                const triggerId = `faq-trigger-${index}`;
                const panelId = `faq-panel-${index}`;
                const numLabel = String(index + 1).padStart(2, '0');

                return (
                  <motion.div
                    key={item.q}
                    initial={{ opacity: 0, y: 16, scale: 0.97 }}
                    animate={{ opacity: 1, y: 0, scale: 1 }}
                    whileHover={{ y: -2 }}
                    transition={{
                      duration: 0.28,
                      delay: 0.1 + index * 0.03,
                      ease: SILK_EASE,
                    }}
                    className={cn(
                      'rounded-[20px] transition-colors',
                      isOpen
                        ? 'bg-[var(--surface-high)] ring-1 ring-[#f9c3d6]/55 [[data-mode=midnight]_&]:bg-[#1c1c20]'
                        : 'bg-[var(--surface-low)] hover:bg-[var(--surface-high)] [[data-mode=midnight]_&]:bg-[#141416]',
                    )}
                  >
                    <button
                      type="button"
                      id={triggerId}
                      aria-expanded={isOpen}
                      aria-controls={panelId}
                      onClick={() =>
                        setOpenIndex((prev) => (prev === index ? null : index))
                      }
                      className="flex w-full cursor-pointer items-center justify-between gap-3 rounded-[20px] px-4 py-3.5 text-left focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#f9c3d6]"
                    >
                      <span className="flex min-w-0 items-baseline gap-3">
                        <span className="shrink-0 font-mono text-xs font-semibold text-[#f9c3d6]">
                          {numLabel}
                        </span>
                        <span className="text-sm font-semibold leading-snug text-[var(--text)] sm:text-[15px]">
                          {item.q}
                        </span>
                      </span>

                      <motion.span
                        aria-hidden="true"
                        animate={{ rotate: isOpen ? 180 : 0 }}
                        transition={{ duration: 0.22, ease: SILK_EASE }}
                        className={cn(
                          'inline-flex shrink-0 transition-colors',
                          isOpen ? 'text-[#f9c3d6]' : 'text-[var(--muted)]',
                        )}
                      >
                        <NavArrowDown className="h-4 w-4" />
                      </motion.span>
                    </button>

                    <AnimatePresence initial={false}>
                      {isOpen && (
                        <motion.div
                          role="region"
                          id={panelId}
                          aria-labelledby={triggerId}
                          initial={{ height: 0, opacity: 0 }}
                          animate={{ height: 'auto', opacity: 1 }}
                          exit={{ height: 0, opacity: 0 }}
                          transition={{ duration: 0.24, ease: SILK_EASE }}
                          className="overflow-hidden"
                        >
                          <p className="px-4 pb-4 pl-11 text-sm leading-relaxed text-[var(--muted)]">
                            {item.a}
                          </p>
                        </motion.div>
                      )}
                    </AnimatePresence>
                  </motion.div>
                );
              })}
            </div>
          ))}
        </div>
      </div>
    </section>
  );
}
