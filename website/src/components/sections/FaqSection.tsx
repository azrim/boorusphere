import { useState } from 'react';
import { NavArrowDown } from 'iconoir-react';
import { motion } from 'motion/react';
import { useLocale } from '@/context/LocaleContext';
import { SPRING_GENTLE, SPRING_TACTILE } from '@/lib/motion';
import { cn } from '@/lib/utils';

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

  return (
    <section
      id="faq"
      className="pt-6 pb-12 sm:pt-8 sm:pb-16"
    >
      <div className="mx-auto w-full max-w-[84rem] px-4 sm:px-6">
        {/* Header */}
        <div>
          <div className="overflow-hidden">
            <motion.h2
              initial={{ y: '105%', opacity: 0 }}
              animate={{ y: '0%', opacity: 1 }}
              transition={SPRING_GENTLE}
              className="font-display text-[clamp(2rem,3.4vw,3.1rem)] font-extrabold leading-[1.05] tracking-tight text-route-faq will-change-transform"
            >
              {t.faq.heading}
            </motion.h2>
          </div>

          <motion.p
            initial={{ y: 10, opacity: 0 }}
            animate={{ y: 0, opacity: 1 }}
            transition={{ ...SPRING_GENTLE, delay: 0.05 }}
            className="mt-1.5 max-w-xl text-sm leading-relaxed text-[var(--muted)] sm:text-[15px]"
          >
            {t.faq.lead}
          </motion.p>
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
                    whileHover={{ y: -3 }}
                    transition={{
                      ...SPRING_TACTILE,
                      delay: 0.06 + index * 0.025,
                    }}
                    className={cn(
                      'rounded-[20px] transition-colors',
                      isOpen
                        ? 'bg-[var(--surface-high)] ring-1 ring-route-faq/55 [[data-mode=midnight]_&]:bg-midnight-high'
                        : 'bg-[var(--surface-low)] hover:bg-[var(--surface-high)] [[data-mode=midnight]_&]:bg-midnight-low',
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
                      className="flex min-h-11 w-full cursor-pointer items-center justify-between gap-3 rounded-[20px] px-4 py-3.5 text-left focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-route-faq"
                    >
                      <span className="flex min-w-0 items-baseline gap-3">
                        <span className="shrink-0 text-xs font-semibold tabular-nums text-route-faq">
                          {numLabel}
                        </span>
                        <span className="text-sm font-semibold leading-snug text-[var(--text)] sm:text-[15px]">
                          {item.q}
                        </span>
                      </span>

                      <motion.span
                        aria-hidden="true"
                        animate={{ rotate: isOpen ? 180 : 0 }}
                        transition={SPRING_TACTILE}
                        className={cn(
                          'inline-flex shrink-0 transition-colors',
                          isOpen ? 'text-route-faq' : 'text-[var(--muted)]',
                        )}
                      >
                        <NavArrowDown className="h-4 w-4" />
                      </motion.span>
                    </button>

                    <div
                      role="region"
                      id={panelId}
                      aria-labelledby={triggerId}
                      aria-hidden={!isOpen}
                      className={cn(
                        'grid transition-[grid-template-rows,opacity,visibility] duration-300 ease-[cubic-bezier(0.22,1,0.36,1)] motion-reduce:transition-none',
                        isOpen
                          ? 'visible grid-rows-[1fr] opacity-100'
                          : 'invisible pointer-events-none grid-rows-[0fr] opacity-0',
                      )}
                    >
                      <div className="overflow-hidden">
                        <p
                          className={cn(
                            'px-4 pb-4 pl-11 text-sm leading-relaxed text-[var(--muted)] transition-transform duration-300 ease-[cubic-bezier(0.22,1,0.36,1)] motion-reduce:transition-none',
                            isOpen ? 'translate-y-0' : '-translate-y-1',
                          )}
                        >
                          {item.a}
                        </p>
                      </div>
                    </div>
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
