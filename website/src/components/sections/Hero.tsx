import { useState } from 'react';
import { Download, Expand } from 'iconoir-react';
import { motion } from 'motion/react';
import { useLocale } from '@/context/LocaleContext';
import { type ViewId, viewHref } from '@/hooks/useActiveView';
import { SPRING_GENTLE, SPRING_TACTILE, useMagnetic } from '@/lib/motion';
import { BrandWordmark } from '@/components/ui/brand-wordmark';
import { FluidPillButton } from '@/components/ui/fluid-pill-button';
import { cn } from '@/lib/utils';

interface HeroProps {
  onNavigate: (view: ViewId) => void;
}

/** A 3.2.1 capture in the same bezel the theme previews use. */
function PhoneCapture({
  src,
  alt,
  priority,
  className,
}: {
  src: string;
  alt: string;
  priority?: boolean;
  className?: string;
}) {
  return (
    <div
      className={cn(
        'rounded-[30px] bg-phone-bezel p-2 shadow-[var(--shadow-phone)] ring-1 ring-white/15',
        className,
      )}
    >
      <img
        src={src}
        alt={alt}
        width={720}
        height={1600}
        fetchPriority={priority ? 'high' : undefined}
        loading={priority ? undefined : 'lazy'}
        decoding="async"
        className="block h-full w-auto rounded-[22px]"
      />
    </div>
  );
}

export function Hero({ onNavigate }: HeroProps) {
  const { t } = useLocale();
  const [secondaryHovered, setSecondaryHovered] = useState(false);
  const secondaryMagnetic = useMagnetic(7, 4);

  return (
    <section
      id="top"
      className="px-4 pt-6 pb-12 sm:px-6 sm:pt-10 sm:pb-16 lg:flex lg:min-h-[calc(100dvh-5rem)] lg:items-center lg:py-8"
    >
      <div className="mx-auto grid w-full max-w-[84rem] items-center gap-10 lg:grid-cols-[minmax(0,1.15fr)_minmax(0,0.85fr)] lg:gap-12">
        <div className="flex min-w-0 flex-col items-center text-center lg:items-start lg:text-left">
          <motion.h1
            initial={{ opacity: 0, y: 14 }}
            animate={{ opacity: 1, y: 0 }}
            transition={SPRING_GENTLE}
            aria-label="Boorusphere"
            className="flex max-w-full justify-center lg:justify-start"
          >
            <BrandWordmark
              size="hero"
              className="lg:text-[clamp(3rem,6.6vw,6.75rem)]"
            />
          </motion.h1>

          <motion.p
            initial={{ opacity: 0, y: 10 }}
            animate={{ opacity: 1, y: 0 }}
            transition={{ ...SPRING_GENTLE, delay: 0.05 }}
            className="mt-4 max-w-xl text-base leading-relaxed text-[var(--text)] sm:mt-6 sm:text-lg"
          >
            {t.hero.subtitle}
          </motion.p>

          <div className="mt-6 flex flex-wrap items-center justify-center gap-3 lg:justify-start">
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

          <ul className="mt-6 flex flex-wrap items-center justify-center gap-x-6 gap-y-2 text-xs text-[var(--muted)] sm:text-sm lg:justify-start">
            <li>{t.hero.facts.android}</li>
            <li>{t.hero.facts.engines}</li>
            <li>{t.hero.facts.license}</li>
            <li>{t.hero.facts.privacy}</li>
          </ul>
        </div>

        {/* The app itself: the grid in front, the viewer behind on wide screens. */}
        <motion.div
          initial={{ opacity: 0, y: 24 }}
          animate={{ opacity: 1, y: 0 }}
          transition={{ ...SPRING_GENTLE, delay: 0.1 }}
          className="relative flex min-w-0 justify-center lg:justify-end"
        >
          <PhoneCapture
            src="/images/screen-3.webp"
            alt=""
            className="absolute top-12 right-[44%] hidden h-[min(56dvh,30rem)] xl:block"
          />
          <PhoneCapture
            src="/images/screen-1.webp"
            alt={t.hero.captureAlt}
            priority
            className="relative h-[min(64dvh,34rem)] sm:h-[min(70dvh,38rem)]"
          />
        </motion.div>
      </div>
    </section>
  );
}
